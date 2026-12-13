import Foundation
import SuperZenCore
import Testing

@testable import SuperZen

@MainActor
private final class MemoryStore: SessionStoring {
  var saved: SessionSnapshot?
  private(set) var saves = 0

  func load() -> SessionSnapshot? { saved }

  func save(_ snapshot: SessionSnapshot) {
    saved = snapshot
    saves += 1
  }
}

@MainActor
private final class ScriptedPresence: PresenceProbing {
  var isSessionUsable = false
}

@MainActor
@Suite(.serialized)
struct SessionRecoveryTests {
  private let defaults = TestDefaults.make("recovery")
  private let clock = ManualClock(Date(timeIntervalSince1970: 1_793_620_800))
  private let store = MemoryStore()
  private let presence = ScriptedPresence()
  private let activity = ScriptedActivity()

  init() {
    defaults.set(true, forKey: SettingKey.hasCompletedOnboarding)
    for key in [
      SettingKey.postureEnabled, SettingKey.blinkEnabled, SettingKey.waterEnabled, SettingKey.affirmationEnabled,
    ] {
      defaults.set(false, forKey: key)
    }
  }

  private func launch(effects: RecordingEffects = RecordingEffects(), running: Bool = false) -> StateManager {
    StateManager(
      defaults: defaults, clock: clock, activity: activity, effects: effects, locker: FakeLocker(),
      presence: presence, store: store, hotkeyRegistrar: FakeHotkeyRegistrar(), startsAutomatically: running)
  }

  private func advance(_ manager: StateManager, by seconds: Int) {
    for _ in 0..<seconds {
      clock.advance(by: 1)
      manager.tick()
    }
  }

  @Test func aCrashLosesAtMostTheTimeTheAppWasClosed() {
    let first = launch()
    advance(first, by: 600)
    clock.advance(by: 20)
    #expect(launch().timeRemaining == 580)
  }

  @Test func aSkipLinkThatLaunchesTheAppLeavesNoBreakOnScreen() async throws {
    defaults.set(BreakDifficulty.casual.rawValue, forKey: SettingKey.difficulty)
    launch().startBreak()
    let effects = RecordingEffects()
    let relaunched = launch(effects: effects, running: true)
    relaunched.skipBreak()
    try await Task.sleep(for: .milliseconds(50))
    let shown = try #require(effects.performed.firstIndex(of: .showBreak(.short)))
    let hidden = try #require(effects.performed.lastIndex(of: .hideOverlays))
    #expect(shown < hidden)
    #expect(effects.performed.filter { $0 == .showBreak(.short) }.count == 1)
  }

  @Test func savingIsThrottledButAPhaseChangeIsWrittenAtOnce() {
    let manager = launch()
    advance(manager, by: 90)
    #expect(store.saves <= 4)
    let before = store.saves
    manager.pause(for: 3600)
    #expect(store.saves == before + 1)
    clock.advance(by: 1800)
    #expect(launch().session.isPaused)
  }

  @Test func holdingABreakForTypingDoesNotSaveEverySecond() {
    defaults.set(60, forKey: SettingKey.workDuration)
    defaults.set(300, forKey: SettingKey.typingDeferralCap)
    let manager = launch()
    advance(manager, by: 55)
    #expect(manager.status == .nudge)
    activity.current = .typing
    let before = store.saves
    advance(manager, by: 60)
    #expect(manager.status == .nudge)
    #expect(store.saves - before <= 3)
  }

  @Test func nothingIsSavedOrRestoredBeforeSetupIsDone() {
    defaults.set(false, forKey: SettingKey.hasCompletedOnboarding)
    let manager = launch()
    advance(manager, by: 60)
    #expect(store.saved == nil)
  }

  @Test func aMissedUnlockNotificationDoesNotStopBreaksForGood() {
    let manager = launch()
    advance(manager, by: 60)
    manager.send(.suspend(.screenLock))
    advance(manager, by: 30)
    #expect(manager.session.isPaused)
    presence.isSessionUsable = true
    advance(manager, by: StaleSuspensionWatch.requiredTicks)
    #expect(manager.session.isPaused)
    advance(manager, by: 1)
    #expect(!manager.session.isPaused)
    #expect(manager.session.suspensions.isEmpty)
  }

  @Test func aDarkWakeWithNobodyThereStaysSuspended() {
    let manager = launch()
    manager.send(.suspend(.sleep))
    presence.isSessionUsable = true
    activity.current = .away(for: 60)
    advance(manager, by: 30)
    #expect(manager.session.isPaused)
  }

  @Test func theFileStoreRoundTripsAndSurvivesDamage() throws {
    let folder = URL.temporaryDirectory.appending(path: "SuperZenTests-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: folder) }
    let url = folder.appending(path: "nested/session.json")
    let file = SessionFileStore(url: url)
    #expect(file.load() == nil)
    let snapshot = SessionSnapshot(of: launch().session, at: clock.now)
    file.save(snapshot)
    #expect(file.load() == snapshot)
    try Data("not json".utf8).write(to: url)
    #expect(file.load() == nil)
  }
}
