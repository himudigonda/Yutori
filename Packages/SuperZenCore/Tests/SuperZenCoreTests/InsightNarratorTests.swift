import Foundation
import Testing

@testable import SuperZenCore

private let noon = utcDate(2026, 11, 2, 12)
private let calculator = InsightsCalculator(calendar: .utc)
private let goals = InsightsGoals(focusMinutes: 60, breaks: 4, wellness: 4)

private func focus(hour: Int, seconds: TimeInterval) -> ActivityInterval {
  let start = utcDate(2026, 11, 2, hour)
  return ActivityInterval(sessionID: UUID(), kind: .active, start: start, end: start.addingTimeInterval(seconds))
}

private func rest(_ result: BreakResult, at end: Date) -> BreakRecord {
  BreakRecord(kind: .short, result: result, start: end.addingTimeInterval(-20), end: end, planned: 20)
}

private func insights(_ data: TelemetrySnapshot, profile: ScoringProfile = .balanced) -> Insights {
  calculator.compute(
    .today, at: noon, data: data, configuration: InsightsConfiguration(goals: goals, profile: profile))
}

@Suite struct QualityFactorTests {
  @Test(arguments: ScoringProfile.allCases)
  func pointsAlwaysAddUpToTheScore(_ profile: ScoringProfile) {
    for (seconds, skips) in [(600.0, 0), (1234.0, 1), (3599.0, 2), (3600.0, 5)] {
      let result = insights(
        TelemetrySnapshot(
          activity: [focus(hour: 9, seconds: seconds)],
          breaks: [rest(.completed, at: utcDate(2026, 11, 2, 10))]
            + (0..<skips).map { rest(.skipped, at: utcDate(2026, 11, 2, 11, $0 + 1)) }),
        profile: profile)
      #expect(result.qualityFactors.map(\.points).reduce(0, +) == result.qualityScore)
    }
  }

  @Test func missingDataIsReportedAsHalfOfItsWeight() {
    let factors = insights(TelemetrySnapshot(activity: [focus(hour: 9, seconds: 600)])).qualityFactors
    #expect(factors.map(\.kind) == QualityFactorKind.allCases)
    #expect(factors.map(\.value) == [1, nil, nil, 1])
    #expect(factors.map(\.points) == [40, 10, 10, 20])
    #expect(factors.map(\.maximum) == [40, 20, 20, 20])
  }
}

@Suite struct InsightNarratorTests {
  @Test func headlineFollowsTheGoal() {
    #expect(InsightNarrator.headline(for: insights(TelemetrySnapshot()), goals: goals) == .nothingRecorded)
    let short = insights(TelemetrySnapshot(activity: [focus(hour: 9, seconds: 3599)]))
    #expect(InsightNarrator.headline(for: short, goals: goals) == .progress(focus: 3599, goal: 3600, percent: 99))
    let met = insights(TelemetrySnapshot(activity: [focus(hour: 9, seconds: 3600)]))
    #expect(InsightNarrator.headline(for: met, goals: goals) == .goalReached(focus: 3600, goal: 3600))
  }

  @Test func bestWindowStartsAtTheBusiestHourAndNeedsEnoughFocus() {
    let thin = calculator.hourlyHeatmap(days: 7, at: noon, active: [focus(hour: 9, seconds: 600)])
    #expect(InsightNarrator.bestFocusWindow(in: thin) == nil)
    let busy = calculator.hourlyHeatmap(days: 7, at: noon, active: [focus(hour: 9, seconds: 3000)])
    #expect(InsightNarrator.bestFocusWindow(in: busy) == .bestFocusHours(start: 9, end: 11))
  }

  @Test func onlyNotableTrendsAreMentioned() {
    var result = insights(TelemetrySnapshot())
    let empty = HourlyHeatmap(days: [], cells: [])
    result.trend = 0.05
    #expect(InsightNarrator.notes(for: result, heatmap: empty).isEmpty)
    result.trend = -0.5
    #expect(InsightNarrator.notes(for: result, heatmap: empty) == [.focusDown(0.5)])
  }
}

@Suite struct BreakAdherenceTests {
  @Test func countsTakenAndSkippedByWeekdayAndHour() {
    let result = BreakAdherence.analyze(
      [
        rest(.completed, at: utcDate(2026, 11, 2, 9, 30)),
        rest(.skipped, at: utcDate(2026, 11, 2, 9, 45)),
        rest(.postponed, at: utcDate(2026, 11, 2, 9, 50)),
        rest(.skipped, at: utcDate(2026, 9, 1, 9)),
        rest(.skipped, at: utcDate(2026, 11, 2, 15)),
      ], at: noon, calendar: .utc)
    #expect(result.cells.count == 7 * 24)
    #expect(result.total == 2)
    #expect(result.taken == 1)
    #expect(result.weakest == AdherenceCell(weekday: 2, hour: 9, taken: 1, total: 2))
  }

  @Test func noBreaksMeansNoPattern() {
    let result = BreakAdherence.analyze([], at: noon, calendar: .utc)
    #expect(result.isEmpty)
    #expect(result.weakest == nil)
  }
}
