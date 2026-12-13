import Foundation
import SuperZenCore
import Testing

@testable import SuperZen

@MainActor
@Suite(.serialized)
struct WorkloadSettingsTests {
  private let defaults = TestDefaults.make("workload")

  @Test func theMenuSaysWhyABreakIsLong() {
    var menu = MenuBarSnapshot.initial
    menu.nextBreakKind = .long
    #expect(MenuBarPopover.breakDetail(for: menu, lasting: 300) == "Long break, 5m")
    menu.isLongForWorkload = true
    #expect(MenuBarPopover.breakDetail(for: menu, lasting: 300) == "Long break, 5m, after a lot of typing and clicking")
  }

  @Test func heavyInputReachesTheSessionThroughTheActivityMonitor() {
    SettingKey.registerDefaults(in: defaults)
    defaults.set(5000, forKey: SettingKey.workloadLimit)
    let clock = ManualClock(Date(timeIntervalSince1970: 1_793_620_800))
    let activity = ScriptedActivity(
      ActivitySample(secondsSinceInput: 0, secondsSinceKeyboard: .infinity, newInputs: 500))
    let manager = StateManager(
      defaults: defaults, clock: clock, activity: activity, context: FakeContext(), effects: RecordingEffects(),
      locker: FakeLocker(), hotkeyRegistrar: FakeHotkeyRegistrar(), startsAutomatically: false)
    for _ in 0..<9 {
      clock.advance(by: 1)
      manager.tick()
    }
    #expect(manager.menuBar.nextBreakKind == .short)
    clock.advance(by: 1)
    manager.tick()
    #expect(manager.menuBar.nextBreakKind == .long)
    #expect(manager.menuBar.isLongForWorkload)
  }

  @Test func theFirstReadingOfTheSystemCountersIsNotCounted() {
    #expect(SystemActivityMonitor().sample().newInputs == 0)
  }

  @Test func aBackupCannotSetAnImpossibleLimit() {
    #expect(SettingLimits.allow(8000, for: SettingKey.workloadLimit))
    #expect(!SettingLimits.allow(1, for: SettingKey.workloadLimit))
    #expect(!SettingLimits.allow(1_000_000, for: SettingKey.workloadLimit))
  }
}
