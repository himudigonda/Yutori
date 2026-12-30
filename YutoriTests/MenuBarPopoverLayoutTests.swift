import AppKit
import SwiftUI
import Synchronization
import Testing
import YutoriCore

@testable import Yutori

@MainActor
@Suite(.serialized)
struct MenuBarPopoverLayoutTests {
  private let suiteName = TestDefaults.suiteName("popover")
  private let defaults: UserDefaults

  init() {
    defaults = UserDefaults(suiteName: suiteName)!
  }

  private func makeManager(
    onboarded: Bool = true, clock: ManualClock = ManualClock(Date(timeIntervalSince1970: 1_793_620_800))
  ) -> StateManager {
    defaults.set(onboarded, forKey: SettingKey.hasCompletedOnboarding)
    return StateManager(
      defaults: defaults, clock: clock, calendar: .current,
      activity: ScriptedActivity(), effects: RecordingEffects(), locker: FakeLocker(),
      hotkeyRegistrar: FakeHotkeyRegistrar(), startsAutomatically: false)
  }

  private func height(of manager: StateManager) -> CGFloat {
    NSHostingView(rootView: MenuBarPopover(stateManager: manager)).fittingSize.height
  }

  @Test func thePopoverOffersOnlySetupUntilOnboardingFinishes() {
    defer { defaults.removePersistentDomain(forName: suiteName) }
    let unfinished = makeManager(onboarded: false)
    #expect(unfinished.needsSetup)
    let finished = makeManager()
    #expect(!finished.needsSetup)
    #expect(height(of: unfinished) < height(of: finished))
  }

  @Test func pauseMenuOptionPausesUntilTheRequestedTime() throws {
    defer { defaults.removePersistentDomain(forName: suiteName) }
    let manager = makeManager()
    let items = PopoverActions.pauseItems(for: manager)
    #expect(items.map(\.id) == PausePreset.allCases.map(\.rawValue))
    let oneHour = try #require(items.first { $0.id == PausePreset.oneHour.rawValue })
    oneHour.action()
    #expect(manager.menuBar.isPaused)
    let until = try #require(manager.menuBar.pausedUntil)
    #expect(abs(until.timeIntervalSince(manager.currentTime) - 3600) < 1)
  }

  @Test func aClosedPopoverIgnoresTheTimerUntilItIsShownAgain() {
    defer { defaults.removePersistentDomain(forName: suiteName) }
    let clock = ManualClock(Date(timeIntervalSince1970: 1_793_620_800))
    defaults.set(true, forKey: SettingKey.dayProgressEnabled)
    let manager = makeManager(clock: clock)
    let feed = PopoverFeed()
    let shown = feed.moment(isOnScreen: true, from: manager)
    let changes = Mutex(0)
    let closed = withObservationTracking {
      feed.moment(isOnScreen: false, from: manager)
    } onChange: {
      changes.withLock { $0 += 1 }
    }
    clock.advance(by: 90)
    manager.tick()
    #expect(changes.withLock { $0 } == 0)
    #expect(closed.menu.remaining == shown.menu.remaining)
    #expect(feed.moment(isOnScreen: true, from: manager).menu.remaining == manager.timeRemaining)
    #expect(manager.timeRemaining < shown.menu.remaining)
  }

  @Test func theFirstMomentIsLiveEvenBeforeTheWindowIsOnScreen() {
    defer { defaults.removePersistentDomain(forName: suiteName) }
    let manager = makeManager()
    #expect(PopoverFeed().moment(isOnScreen: false, from: manager).menu.remaining == manager.timeRemaining)
  }

  @Test(arguments: [false, true])
  func heightStaysPutAcrossEveryState(dayProgressEnabled: Bool) {
    defer { defaults.removePersistentDomain(forName: suiteName) }
    defaults.set(dayProgressEnabled, forKey: SettingKey.dayProgressEnabled)
    let manager = makeManager()
    let focusing = height(of: manager)
    manager.togglePause()
    #expect(manager.menuBar.isPaused)
    #expect(height(of: manager) == focusing)
    manager.togglePause()
    manager.startBreak()
    #expect(manager.menuBar.isOnBreak)
    #expect(height(of: manager) == focusing)
  }
}
