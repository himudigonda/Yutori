import Foundation
import SuperZenCore
import Testing

@testable import SuperZen

private final class NotifierSpy: WrapUpNotifying {
  var posted: [String] = []

  func requestPermission() async -> Bool { true }
  func post(title: String, body: String) async throws { posted.append(body) }
}

@MainActor
struct DailyWrapUpTests {
  private func summary() -> TodaySummary {
    let calendar = Calendar(identifier: .gregorian)
    let now = Date(timeIntervalSinceReferenceDate: 100_000)
    let active = ActivityInterval(sessionID: UUID(), kind: .active, start: now.addingTimeInterval(-600), end: now)
    var data = TelemetrySnapshot()
    data.activity = [active]
    let goals = InsightsGoals(focusMinutes: 60, breaks: 4)
    let insights = InsightsCalculator(calendar: calendar).compute(
      .today, at: now, data: data, configuration: InsightsConfiguration(goals: goals))
    return TodaySummary(insights: insights, goals: goals)
  }

  @Test func deliversOncePerDayAfterTheChosenTimeAndOnlyWhenOptedIn() async throws {
    let defaults = TestDefaults.make()
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
    var now = Date(timeIntervalSinceReferenceDate: 17 * 3600)
    let spy = NotifierSpy()
    let today = summary()
    let wrapUp = DailyWrapUp(
      defaults: defaults, calendar: calendar, clock: { now }, notifier: spy, summary: { today })
    defaults.set(18 * 60, forKey: SettingKey.dailyWrapUpMinute)

    now.addTimeInterval(3600)
    await wrapUp.deliverIfDue()
    #expect(spy.posted.isEmpty)

    defaults.set(true, forKey: SettingKey.dailyWrapUpEnabled)
    now.addTimeInterval(-60)
    await wrapUp.deliverIfDue()
    #expect(spy.posted.isEmpty)

    now.addTimeInterval(60)
    await wrapUp.deliverIfDue()
    await wrapUp.deliverIfDue()
    #expect(spy.posted == [DailyWrapUp.body(for: today)])

    now.addTimeInterval(24 * 3600)
    await wrapUp.deliverIfDue()
    #expect(spy.posted.count == 2)
  }
}
