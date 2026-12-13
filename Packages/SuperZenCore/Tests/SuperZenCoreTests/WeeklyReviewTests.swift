import Foundation
import Testing

@testable import SuperZenCore

private let calendar: Calendar = {
  var calendar = Calendar.utc
  calendar.firstWeekday = 2
  return calendar
}()

private let calculator = InsightsCalculator(calendar: calendar)
private let wednesday = utcDate(2026, 11, 11, 10)

private let choices = ReviewChoices(
  focusGoalMinutes: 240, focusGoals: [90, 120, 180, 240, 300, 360],
  workDurations: [1200, 1500, 1800, 2700, 3600, 5400], headsUps: [10, 30, 60])

private func focus(_ day: Int, hours: Double = 4) -> ActivityInterval {
  let start = utcDate(2026, 11, day, 9)
  return ActivityInterval(sessionID: UUID(), kind: .active, start: start, end: start.addingTimeInterval(hours * 3600))
}

private func taken(_ day: Int, _ hour: Int, _ minute: Int = 0, _ result: BreakResult = .completed) -> BreakRecord {
  let start = utcDate(2026, 11, day, hour, minute)
  return BreakRecord(kind: .short, result: result, start: start, end: start.addingTimeInterval(20), planned: 20)
}

private func spread(_ count: Int, _ result: BreakResult) -> [BreakRecord] {
  (0..<count).map { taken(2 + $0 % 5, 9 + $0 / 5, result == .skipped ? 30 : 0, result) }
}

private func review(
  days: [Int] = [2, 3, 4], hours: Double = 4, breaks: [BreakRecord] = spread(12, .completed),
  extra: [ActivityInterval] = [], at now: Date = wednesday, historyStart: Date? = nil,
  _ change: (inout Settings) -> Void = { _ in }
) -> WeeklyReview? {
  var settings = Settings()
  change(&settings)
  return calculator.weeklyReview(
    at: now, data: TelemetrySnapshot(activity: days.map { focus($0, hours: hours) } + extra, breaks: breaks),
    settings: settings, choices: choices, historyStart: historyStart)
}

struct WeeklyReviewTests {
  @Test func itCoversTheLastFullWeekAndComparesTheOneBefore() throws {
    let found = try #require(
      review(
        breaks: spread(12, .completed) + [taken(10, 9), taken(1, 23, 0)],
        extra: [
          focus(10),
          ActivityInterval(
            sessionID: UUID(), kind: .active, start: utcDate(2026, 10, 28, 9), end: utcDate(2026, 10, 28, 11)),
        ]))
    #expect(found.week == DateInterval(start: utcDate(2026, 11, 2), end: utcDate(2026, 11, 9)))
    #expect(found.weekID == "2026-W45")
    #expect(found.figures == WeekFigures(focus: 12 * 3600, activeDays: 3, breaksTaken: 12, breaksSkipped: 0))
    #expect(found.previous?.focus == 7200)
    #expect(found.previous?.breaksTaken == 1)
    #expect(found.suggestion == nil)
  }

  @Test func theSameReviewStaysUntilTheNextWeekIsOver() {
    #expect(calculator.reviewWeekID(at: utcDate(2026, 11, 9)) == "2026-W45")
    #expect(calculator.reviewWeekID(at: utcDate(2026, 11, 15, 23, 59)) == "2026-W45")
    #expect(calculator.reviewWeekID(at: utcDate(2026, 11, 16)) == "2026-W46")
    #expect(calculator.reviewWeekID(at: utcDate(2027, 1, 5)) == "2027-W1")
  }

  @Test func aQuietWeekHasNoReview() {
    #expect(review(days: [2, 3]) == nil)
    #expect(review(breaks: spread(9, .completed)) == nil)
    #expect(review(days: [2, 3, 4], breaks: spread(9, .completed) + [taken(4, 15, 0, .postponed)]) == nil)
  }

  @Test func prunedHistoryIsNeverPresentedAsAWeek() throws {
    #expect(review(historyStart: utcDate(2026, 11, 4)) == nil)
    let kept = try #require(
      review(
        extra: [
          ActivityInterval(
            sessionID: UUID(), kind: .active, start: utcDate(2026, 10, 30, 9), end: utcDate(2026, 10, 30, 11))
        ],
        historyStart: utcDate(2026, 10, 28)))
    #expect(kept.previous == nil)
  }

  @Test func focusAcrossTheWeekBoundaryIsSplit() throws {
    let overnight = ActivityInterval(
      sessionID: UUID(), kind: .active, start: utcDate(2026, 11, 8, 23), end: utcDate(2026, 11, 9, 2))
    let found = try #require(review(extra: [overnight]))
    #expect(found.figures.focus == 46_800)
    #expect(found.figures.activeDays == 4)
  }

  @Test func aBadHourSuggestsAPlannedBreakOnThoseDays() {
    let skips = [2, 3, 4, 5].map { taken($0, 15, 0, .skipped) } + [taken(5, 15, 30, .skipped), taken(6, 15)]
    let found = review(breaks: spread(10, .completed) + skips)?.suggestion
    #expect(found == .plannedBreak(hour: 15, weekdays: [2, 3, 4, 5], duration: 300, skipRate: 5.0 / 6))
    let planned = review(breaks: spread(10, .completed) + skips) {
      $0.plannedBreaks = [PlannedBreak(id: "tea", minuteOfDay: 15 * 60, weekdays: [2], duration: 300)]
    }
    #expect(planned?.suggestion == nil)
  }

  @Test func oftenSkippedCasualBreaksSuggestBalanced() {
    let breaks = (0..<4).map { taken(2 + $0, 9 + $0) } + (0..<8).map { taken(2 + $0 % 5, 10 + $0, 0, .skipped) }
    #expect(
      review(breaks: breaks) { $0.skipPolicy.difficulty = .casual }?.suggestion
        == .balancedSkipping(skipRate: 8.0 / 12))
    #expect(review(breaks: breaks)?.suggestion == .longerFocus(1500, skipRate: 8.0 / 12))
    #expect(review(breaks: breaks) { $0.timer.workDuration = 3000 }?.suggestion == nil)
  }

  @Test func oftenPostponedBreaksSuggestMoreWarning() {
    let breaks = spread(12, .completed) + (0..<6).map { taken(2 + $0 % 5, 14 + $0, 0, .postponed) }
    #expect(review(breaks: breaks)?.suggestion == .longerHeadsUp(30, postponeRate: 6.0 / 18))
    #expect(review(breaks: breaks) { $0.timer.nudgeLeadTime = 60 }?.suggestion == nil)
  }

  @Test func longDaysWithoutLongBreaksSuggestThem() {
    #expect(review { $0.timer.longBreakEvery = 0 }?.suggestion == .longBreaks(every: 4))
    let alreadyLong = review {
      $0.timer.longBreakEvery = 0
      $0.timer.shortBreakDuration = 600
    }
    #expect(alreadyLong?.suggestion == nil)
  }

  @Test(arguments: [(5.2, 300), (6.8, 360), (2.1, 120), (4.4, nil), (3.0, nil)] as [(Double, Int?)])
  func theFocusGoalFollowsWhatYouActuallyDo(hours: Double, minutes: Int?) {
    #expect(review(hours: hours)?.suggestion == minutes.map { .focusGoal(minutes: $0) })
  }
}
