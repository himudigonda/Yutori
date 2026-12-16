import Foundation
import Testing

@testable import SuperZenCore

private func paused(_ settings: Settings) -> Settings { FocusFilter.pause.apply(to: settings) }

struct FocusFilterTests {
  @Test func storedValuesRoundTrip() {
    let filters = [FocusFilter.pause] + SettingsPreset.allCases.map(FocusFilter.preset)
    #expect(filters.map { FocusFilter(rawValue: $0.rawValue) } == filters)
    #expect(FocusFilter(rawValue: "") == nil)
    #expect(FocusFilter(rawValue: "unknown") == nil)
  }

  @Test func aPresetFilterChangesOnlyWhatThePresetOwns() {
    var settings = quietSettings()
    settings.timer.snoozeDuration = 77
    let filtered = FocusFilter.preset(.deepWork).apply(to: settings)
    #expect(SettingsPreset.deepWork.matches(filtered))
    #expect(filtered.timer.snoozeDuration == 77)
    #expect(!filtered.pausedByFocus)
  }

  @Test func aFocusPausesAndTheSameCountdownReturnsWhenItEnds() {
    let settings = quietSettings()
    var harness = Harness(settings: settings)
    harness.run(for: 300)
    let before = harness.remaining
    harness.send(.settingsChanged(paused(settings)))
    harness.run(for: 1)
    #expect(harness.phase.pauseReason == .focusFilter)
    #expect(MenuBarSnapshot(state: harness.state, at: harness.now).glyph == .focusFilter)
    #expect(MenuBarSnapshot(state: harness.state, at: harness.now).isPaused)
    harness.run(for: 900)
    harness.send(.settingsChanged(settings))
    harness.run(for: 1)
    #expect(harness.phase.isFocus)
    #expect(abs(harness.remaining - before) <= 2)
  }

  @Test func aNaturalBreakPausedByAFocusIsRecordedToTheMomentThePauseBegan() {
    let settings = quietSettings()
    var harness = Harness(settings: settings)
    harness.runIdle(for: 200)
    guard case .naturalBreak(let since) = harness.phase else {
      Issue.record("expected a natural break")
      return
    }
    harness.send(.settingsChanged(paused(settings)))
    harness.run(for: 1)
    guard case .paused(let pause) = harness.phase else {
      Issue.record("expected a focus pause")
      return
    }
    harness.run(for: 600)
    harness.send(.settingsChanged(settings))
    harness.run(for: 1)
    #expect(harness.phase.isFocus)
    let outcome = BreakOutcome(
      kind: .short, completed: true, rested: pause.since.timeIntervalSince(since), planned: 20, endedAt: pause.since)
    #expect(harness.telemetry.contains(.naturalBreak(outcome)))
  }

  @Test func aSleepFocusStartsTheNextDayFresh() {
    let settings = quietSettings()
    var harness = Harness(settings: settings, at: utcDate(2026, 11, 2, 22))
    harness.run(for: 600)
    harness.send(.settingsChanged(paused(settings)))
    harness.run(for: 1)
    for _ in 0..<18 { harness.run(for: 1800, step: 60) }
    harness.send(.settingsChanged(settings))
    harness.run(for: 1)
    #expect(harness.phase.isFocus)
    #expect(harness.remaining == settings.timer.workDuration)
  }

  @Test func resumingByHandWinsUntilTheFocusEnds() {
    let settings = quietSettings()
    var harness = Harness(settings: settings)
    harness.send(.settingsChanged(paused(settings)))
    harness.run(for: 1)
    harness.send(.togglePause)
    harness.run(for: 60)
    #expect(harness.phase.isFocus)
    harness.send(.settingsChanged(settings))
    harness.run(for: 1)
    harness.send(.settingsChanged(paused(settings)))
    harness.run(for: 1)
    #expect(harness.phase.pauseReason == .focusFilter)
  }

  @Test func resumingAnEarlierPauseDuringAFocusAlsoWins() {
    let settings = quietSettings()
    var harness = Harness(settings: settings)
    harness.send(.togglePause)
    harness.send(.settingsChanged(paused(settings)))
    harness.run(for: 5)
    #expect(harness.phase.pauseReason == .user)
    harness.send(.togglePause)
    harness.run(for: 5)
    #expect(harness.phase.isFocus)
  }

  @Test func aUserPauseIsLeftAloneWhenAFocusComesAndGoes() {
    let settings = quietSettings()
    var harness = Harness(settings: settings)
    harness.send(.togglePause)
    harness.send(.settingsChanged(paused(settings)))
    harness.run(for: 5)
    harness.send(.settingsChanged(settings))
    harness.run(for: 5)
    #expect(harness.phase.pauseReason == .user)
  }

  @Test func aRunningBreakFinishesBeforeTheFocusPauses() {
    let settings = quietSettings()
    var harness = Harness(settings: settings)
    harness.send(.startBreak)
    harness.send(.settingsChanged(paused(settings)))
    harness.run(for: 5)
    #expect(harness.phase.breakKind == .short)
    harness.run(for: settings.timer.shortBreakDuration)
    #expect(harness.breakOutcomes.map(\.completed) == [true])
    #expect(harness.phase.pauseReason == .focusFilter)
  }

  @Test func aBreakCanStillBeStartedDuringAFocusPause() {
    let settings = quietSettings()
    var harness = Harness(settings: settings)
    harness.send(.settingsChanged(paused(settings)))
    harness.run(for: 5)
    harness.send(.startBreak)
    #expect(harness.phase.breakKind == .short)
  }

  @Test func plannedBreaksDoNotFireWhileAFocusPauses() {
    var settings = quietSettings()
    settings.plannedBreaks = [PlannedBreak(id: "tea", minuteOfDay: 12 * 60 + 5, weekdays: Set(1...7), duration: 600)]
    var harness = Harness(settings: settings)
    harness.send(.settingsChanged(paused(settings)))
    harness.run(for: 900)
    #expect(harness.phase.pauseReason == .focusFilter)
  }

  @Test func theScheduleTakesOverWhenAFocusEndsOutsideWorkingHours() {
    var settings = quietSettings()
    settings.schedule.enabled = true
    settings.schedule.weekdays = Set(1...7)
    settings.schedule.window = TimeWindow(startMinute: 9 * 60, endMinute: 13 * 60)
    var harness = Harness(settings: settings)
    harness.send(.settingsChanged(paused(settings)))
    harness.run(for: 2 * 3600, step: 60)
    #expect(harness.phase.pauseReason == .focusFilter)
    harness.send(.settingsChanged(settings))
    harness.run(for: 2)
    #expect(harness.phase.pauseReason == .schedule)
  }

  @Test func relaunchingDuringAFocusKeepsTheCountdownAndTheManualChoice() throws {
    let settings = quietSettings()
    var harness = Harness(settings: settings)
    harness.run(for: 300)
    let remaining = harness.remaining
    harness.send(.settingsChanged(paused(settings)))
    harness.run(for: 1)
    let snapshot = try #require(
      SessionSnapshot.decode(try SessionSnapshot(of: harness.state, at: harness.now).encoded()))
    let restored = harness.engine.start(settings: settings, restoring: snapshot, at: harness.now.addingTimeInterval(30))
    #expect(abs(restored.state.remaining(at: harness.now.addingTimeInterval(30)) - remaining) <= 1)

    harness.send(.togglePause)
    harness.run(for: 5)
    let resumed = SessionSnapshot(of: harness.state, at: harness.now)
    harness.state = harness.engine.start(settings: paused(settings), restoring: resumed, at: harness.now).state
    harness.run(for: 5)
    #expect(harness.phase.isFocus)
  }
}
