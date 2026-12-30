import Foundation
import Testing
import YutoriCore

@testable import Yutori

@MainActor
@Suite(.serialized)
struct AutomationIntentTests {
  private let defaults = TestDefaults.make("automation")
  private let clock = ManualClock(Date(timeIntervalSince1970: 1_793_620_800))

  private func makeManager(onboarded: Bool = true) -> StateManager {
    defaults.set(onboarded, forKey: SettingKey.hasCompletedOnboarding)
    return StateManager(
      defaults: defaults, clock: clock, activity: ScriptedActivity(), context: nil,
      effects: RecordingEffects(), locker: FakeLocker(), hotkeyRegistrar: FakeHotkeyRegistrar(),
      startsAutomatically: false)
  }

  private func route(_ text: String, on manager: StateManager) -> Bool {
    guard let url = URL(string: text) else { return false }
    return CommandRouter.handle(url, on: manager, defaults: defaults)
  }

  @Test func startBreakEntersABreak() {
    let manager = makeManager()
    #expect(route("yutori://start-break", on: manager))
    #expect(manager.status == .onBreak)
  }

  @Test func skipEndsTheBreak() {
    let manager = makeManager()
    manager.startBreak()
    for _ in 0..<12 {
      clock.advance(by: 1)
      manager.tick()
    }
    #expect(manager.status == .onBreak)
    #expect(route("yutori://skip", on: manager))
    #expect(manager.status == .active)
  }

  @Test func pauseWithMinutesPausesUntilThatDeadline() {
    let manager = makeManager()
    #expect(route("yutori://pause?minutes=15", on: manager))
    guard case .paused(let pause) = manager.session.phase else {
      Issue.record("expected paused")
      return
    }
    #expect(pause.until == clock.now.addingTimeInterval(15 * 60))
  }

  @Test func pauseWithoutMinutesPausesIndefinitely() {
    let manager = makeManager()
    #expect(route("yutori://pause", on: manager))
    guard case .paused(let pause) = manager.session.phase else {
      Issue.record("expected paused")
      return
    }
    #expect(pause.until == nil)
  }

  @Test func resumeEndsAUserPause() {
    let manager = makeManager()
    manager.pause(for: nil)
    #expect(route("yutori://resume", on: manager))
    #expect(manager.status == .active)
  }

  @Test func resumeWhenNotPausedDoesNothing() {
    let manager = makeManager()
    #expect(!route("yutori://resume", on: manager))
    #expect(manager.status == .active)
  }

  @Test func postponeIsRefusedWhenNoBreakIsDue() {
    let manager = makeManager()
    #expect(!route("yutori://postpone", on: manager))
    #expect(manager.status == .active)
  }

  @Test(arguments: [
    "yutori://", "yutori://unknown", "yutori://pause?minutes=0", "yutori://pause?minutes=999",
    "yutori://pause?minutes=-5", "yutori://pause?minutes=abc", "yutori://skip?x=1",
    "https://example.com/start-break", "yutori:start-break", "YUTORI://skip",
    "yutori://start-break/../skip", "yutori://pause?minutes=5&minutes=6",
  ])
  func invalidURLsChangeNothing(text: String) {
    let manager = makeManager()
    let before = manager.session
    #expect(!route(text, on: manager))
    #expect(manager.session == before)
  }

  @Test func aLinkCannotPauseAwayALockedBreak() {
    let manager = makeManager()
    manager.startBreak()
    #expect(!manager.canSkip)
    #expect(!route("yutori://pause", on: manager))
    #expect(manager.menuBar.isOnBreak)
  }

  @Test func aShortcutPauseOfZeroMinutesReportsFailure() {
    let manager = makeManager()
    #expect(!CommandRouter.perform(.pause(minutes: 0), on: manager, defaults: defaults))
    #expect(!manager.menuBar.isPaused)
  }

  @Test func everyCommandIsRefusedBeforeOnboarding() {
    let manager = makeManager(onboarded: false)
    let before = manager.session
    for text in [
      "yutori://start-break", "yutori://skip", "yutori://pause", "yutori://pause?minutes=5",
      "yutori://resume", "yutori://postpone",
    ] {
      #expect(!route(text, on: manager))
    }
    #expect(manager.session == before)
    #expect(manager.status == .active)
  }

  @Test func statusDescriptionFollowsTheState() {
    let manager = makeManager()
    #expect(CommandRouter.statusDescription(for: manager) == "Focusing")
    manager.pause(for: nil)
    #expect(CommandRouter.statusDescription(for: manager) == "Paused")
  }
}
