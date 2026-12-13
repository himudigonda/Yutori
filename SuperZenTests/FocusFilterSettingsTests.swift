import AppIntents
import Foundation
import SuperZenCore
import SwiftUI
import Testing

@testable import SuperZen

@MainActor
@Suite(.serialized)
struct FocusFilterSettingsTests {
  private struct Unavailable: Error {}

  private let defaults = TestDefaults.make("focus-filter")
  private let clock = ManualClock(Date(timeIntervalSince1970: 1_793_620_800))

  init() {
    SettingKey.registerDefaults(in: defaults)
    defaults.set(true, forKey: SettingKey.hasCompletedOnboarding)
  }

  private func makeManager() -> StateManager {
    StateManager(
      defaults: defaults, clock: clock, activity: ScriptedActivity(), context: FakeContext(),
      effects: RecordingEffects(), locker: FakeLocker(), hotkeyRegistrar: FakeHotkeyRegistrar(),
      startsAutomatically: false)
  }

  private func advance(_ manager: StateManager) {
    manager.reloadSettings()
    clock.advance(by: 1)
    manager.tick()
  }

  @Test func everyChoiceInSystemSettingsMapsToAFilter() {
    let filters = [
      FocusFilterBehavior.pause, .eyes2020, .pomodoro, .deepWork, .gentle,
    ].map(\.filter)
    #expect(filters == [.pause] + SettingsPreset.allCases.map(FocusFilter.preset))
    #expect(FocusFilterBehavior.caseDisplayRepresentations.count == filters.count)
  }

  @Test func aPauseFilterPausesAndReleasesTheSession() {
    let manager = makeManager()
    FocusFilterStore.set(.pause, in: defaults)
    advance(manager)
    #expect(manager.menuBar.glyph == .focusFilter)
    #expect(CommandRouter.statusDescription(for: manager) == "Paused by a Focus")
    FocusFilterStore.set(nil, in: defaults)
    advance(manager)
    #expect(manager.menuBar.glyph == .focusing)
  }

  @Test func aPresetFilterLeavesTheSavedSettingsAlone() {
    let manager = makeManager()
    defaults.set(1234.0, forKey: SettingKey.workDuration)
    FocusFilterStore.set(.preset(.deepWork), in: defaults)
    advance(manager)
    #expect(SettingsPreset.deepWork.matches(manager.session.settings))
    #expect(defaults.double(forKey: SettingKey.workDuration) == 1234)
    FocusFilterStore.set(nil, in: defaults)
    advance(manager)
    #expect(manager.session.settings.timer.workDuration == 1234)
  }

  @Test func turningTheToggleOffReleasesAFocusPause() {
    let manager = makeManager()
    FocusFilterStore.set(.pause, in: defaults)
    advance(manager)
    defaults.set(false, forKey: SettingKey.focusFiltersEnabled)
    advance(manager)
    #expect(manager.menuBar.glyph == .focusing)
  }

  @Test func aShortcutCanResumeAFocusPause() {
    let manager = makeManager()
    FocusFilterStore.set(.pause, in: defaults)
    advance(manager)
    #expect(CommandRouter.perform(.resume, on: manager, defaults: defaults))
    advance(manager)
    #expect(manager.menuBar.glyph == .focusing)
  }

  @Test func launchTakesTheFilterFromTheSystem() async {
    await FocusFilterStore.syncWithSystem(in: defaults) { .preset(.gentle) }
    #expect(FocusFilterStore.stored(in: defaults) == .preset(.gentle))
    await FocusFilterStore.syncWithSystem(in: defaults) { throw Unavailable() }
    #expect(FocusFilterStore.stored(in: defaults) == nil)
  }

  @Test func theActiveFilterIsNeitherBackedUpNorReset() throws {
    FocusFilterStore.set(.pause, in: defaults)
    #expect(!SettingsBackup.keys.contains(SettingKey.activeFocusFilter))
    #expect(SettingsBackup.keys.contains(SettingKey.focusFiltersEnabled))
    SettingsSections.reset(.general, in: defaults)
    #expect(FocusFilterStore.stored(in: defaults) == .pause)
  }

  @Test func theSettingsLinkOpensTheFocusPane() {
    #expect(FocusFilterSection.focusSettings.scheme == "x-apple.systempreferences")
    #expect(FocusFilterSection.status(.preset(.deepWork)).contains(SettingsPreset.deepWork.title))
    #expect(FocusFilterSection.status(.pause) != FocusFilterSection.status(.preset(.deepWork)))
  }
}
