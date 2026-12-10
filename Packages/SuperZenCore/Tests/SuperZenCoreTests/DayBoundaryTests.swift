import Foundation
import Testing

@testable import SuperZenCore

private func workday() -> Settings {
  var settings = quietSettings()
  settings.schedule.enabled = true
  settings.schedule.autoResume = true
  settings.schedule.weekdays = [1, 2, 3, 4, 5, 6, 7]
  settings.schedule.window = TimeWindow(startMinute: 9 * 60, endMinute: 18 * 60)
  return settings
}

private func lunching() -> Harness {
  var settings = quietSettings()
  settings.timer.workDuration = 3600
  settings.plannedBreaks = [PlannedBreak(id: "lunch", minuteOfDay: 12 * 60 + 1, weekdays: [2], duration: 1800)]
  var harness = Harness(settings: settings)
  harness.run(for: 90)
  return harness
}

@Suite struct OwedBreakTests {
  @Test func postponingAPlannedBreakBringsTheSameBreakBack() {
    var harness = lunching()
    #expect(harness.state.currentBreak?.planned == 1800)
    harness.send(.postpone(300))
    #expect(harness.state.nextBreakKind == .long)
    #expect(harness.state.nextBreakDuration == 1800)
    harness.run(for: 300)
    #expect(harness.state.currentBreak?.planned == 1800)
    #expect(harness.state.currentBreak?.kind == .long)
  }

  @Test func theOwedBreakSurvivesAPauseAndIsSettledOnce() {
    var harness = lunching()
    harness.send(.postpone(300))
    harness.send(.togglePause)
    harness.send(.togglePause)
    harness.send(.startBreak)
    #expect(harness.state.currentBreak?.planned == 1800)
    harness.run(for: 1800)
    #expect(harness.state.nextBreakDuration == harness.state.settings.timer.shortBreakDuration)
  }

  @Test func resizingTheLongBreakLeavesARunningPlannedBreakAlone() {
    var harness = lunching()
    var changed = harness.state.settings
    changed.timer.longBreakDuration = 600
    harness.send(.settingsChanged(changed))
    #expect(harness.state.currentBreak?.planned == 1800)
  }
}

@Suite struct RunningBreakResizeTests {
  private func resize(_ harness: inout Harness, to seconds: TimeInterval) {
    var changed = harness.state.settings
    changed.timer.shortBreakDuration = seconds
    harness.send(.settingsChanged(changed))
  }

  @Test func everyResizeAppliesAndSnoozingBringsBackTheNewLength() {
    var harness = Harness(settings: quietSettings())
    harness.send(.startBreak)
    resize(&harness, to: 60)
    resize(&harness, to: 30)
    #expect(harness.state.currentBreak?.planned == 30)
    harness.send(.postpone(300))
    #expect(harness.state.nextBreakDuration == 30)
  }
}

@Suite struct DayBoundaryTests {
  @Test func aScheduledMorningStartsWithoutYesterdaysFocus() {
    var harness = Harness(settings: workday())
    harness.run(for: 600)
    harness.jump(by: 7 * 3600)
    harness.tick()
    #expect(harness.state.isScheduleSleeping)
    harness.jump(by: 15 * 3600)
    harness.tick()
    #expect(harness.phase.isFocus)
    #expect(harness.state.continuousActive <= 1)
  }

  @Test func aPauseHeldOvernightStartsAFreshBlock() {
    var harness = Harness(settings: quietSettings())
    harness.run(for: 1190)
    harness.send(.pause(for: 18 * 3600))
    harness.jump(by: 18 * 3600)
    harness.tick()
    #expect(harness.phase.isFocus)
    #expect(harness.remaining == harness.state.settings.timer.workDuration)
    #expect(harness.state.continuousActive == 0)
  }

  @Test func aShortPauseKeepsTheRemainingTime() {
    var harness = Harness(settings: quietSettings())
    harness.run(for: 600)
    harness.send(.pause(for: 900))
    harness.jump(by: 900)
    harness.tick()
    #expect(harness.remaining == harness.state.settings.timer.workDuration - 600)
  }

  @Test func aWeekendLongPauseIsNotCutToOneDay() {
    var harness = Harness(settings: quietSettings())
    harness.send(.pause(for: 71 * 3600))
    harness.jump(by: 25 * 3600)
    harness.tick()
    #expect(harness.phase.pauseReason == .user)
  }

  @Test func theEngineFollowsTheCurrentTimeZoneByDefault() {
    #expect(SessionEngine().calendar == Calendar.autoupdatingCurrent)
  }
}
