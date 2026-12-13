import AppKit
import Foundation
import SuperZenCore
import SwiftData
import SwiftUI
import Testing

@testable import SuperZen

@MainActor
@Suite(.serialized)
struct WeeklyReviewModelTests {
  private let defaults = TestDefaults.make("weekly-review")
  private let container: ModelContainer
  private let calendar = Calendar.current

  init() throws {
    container = try TelemetryStore.makeInMemoryContainer()
    SettingKey.registerDefaults(in: defaults)
  }

  private var context: ModelContext { container.mainContext }
  private var now: Date { calendar.date(from: DateComponents(year: 2026, month: 11, day: 18, hour: 10))! }
  private var thisWeek: Date { calendar.dateInterval(of: .weekOfYear, for: now)!.start }

  private func makeModel(at date: Date? = nil) -> WeeklyReviewModel {
    let fixed = date ?? now
    return WeeklyReviewModel(defaults: defaults, calendar: calendar, clock: { fixed })
  }

  private func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
    calendar.date(
      byAdding: DateComponents(day: day, hour: hour, minute: minute), to: thisWeek)!
  }

  private func storeWeek(
    _ weeksAgo: Int = 1, days: Int = 5, focusHours: Double = 2, results: [BreakResult],
    hours: [Int] = [9, 11, 13, 15]
  ) throws {
    for day in 0..<days {
      let offset = day - 7 * weeksAgo
      let start = at(offset, 8)
      context.insertRecord(
        .activity(
          ActivityInterval(
            sessionID: UUID(), kind: .active, start: start, end: start.addingTimeInterval(focusHours * 3600))))
      for (index, hour) in hours.enumerated() {
        let start = at(offset, hour)
        context.insertRecord(
          .breakTaken(
            BreakRecord(
              kind: .short, result: results[index % results.count], start: start,
              end: start.addingTimeInterval(20), planned: 20)))
      }
    }
    try context.save()
  }

  private func refreshed(at date: Date? = nil) -> WeeklyReviewModel {
    let model = makeModel(at: date)
    model.refresh(in: context)
    return model
  }

  private func stored(_ key: String) -> NSObject? { defaults.object(forKey: key) as? NSObject }

  @Test func showsLastWeekAgainstTheOneBefore() throws {
    try storeWeek(2, focusHours: 1, results: [.completed])
    try storeWeek(1, results: [.completed, .completed, .completed, .skipped])
    let review = try #require(refreshed().review)
    let values = WeeklyReviewSection.figures(of: review)
    #expect(values.map(\.value) == ["10h", "15", ReviewSuggestion.percent(0.25), "5"])
    #expect(values.map(\.caption?.isEmpty) == [false, false, false, false])
    #expect(values[0].caption?.contains("5h") == true)
  }

  @Test func staysHiddenWithoutEnoughHistoryOrWhenTurnedOff() throws {
    #expect(refreshed().review == nil)
    #expect(refreshed().isSeen)
    try storeWeek(results: [.completed])
    #expect(refreshed().review != nil)
    defaults.set(false, forKey: SettingKey.weeklyReviewEnabled)
    #expect(refreshed().review == nil)
  }

  @Test func shortRetentionHidesTheReview() throws {
    try storeWeek(results: [.completed])
    defaults.set(true, forKey: SettingKey.dataRetentionEnabled)
    defaults.set(7, forKey: SettingKey.dataRetentionDays)
    #expect(refreshed().review == nil)
    defaults.set(14, forKey: SettingKey.dataRetentionDays)
    #expect(refreshed().review != nil)
  }

  @Test func applyingChangesTheSettingAndUndoPutsItBack() throws {
    defaults.set(BreakDifficulty.casual.rawValue, forKey: SettingKey.difficulty)
    let before = stored(SettingKey.difficulty)
    try storeWeek(results: [.skipped, .skipped, .skipped, .completed], hours: [9, 10, 11, 12])
    defaults.set(
      PlannedBreak.json(
        from: [10, 12].map { PlannedBreak(id: "\($0)", minuteOfDay: $0 * 60, weekdays: [2], duration: 600) }),
      forKey: SettingKey.plannedBreaks)
    let model = refreshed()
    #expect(model.suggestion == .balancedSkipping(skipRate: 0.75))
    model.apply()
    #expect(defaults.string(forKey: SettingKey.difficulty) == BreakDifficulty.balanced.rawValue)
    #expect(model.suggestion == nil)
    model.refresh(in: context)
    #expect(model.appliedTitle == ReviewSuggestion.balancedSkipping(skipRate: 0.75).title)
    model.undo()
    #expect(stored(SettingKey.difficulty) == before)
    #expect(model.suggestion == .balancedSkipping(skipRate: 0.75))
    #expect(!model.canUndo && !model.isAnswered)
  }

  @Test func undoIsWithdrawnOnceTheSettingChangesAgain() throws {
    defaults.set(BreakDifficulty.casual.rawValue, forKey: SettingKey.difficulty)
    try storeWeek(results: [.skipped])
    let model = refreshed()
    try #require(model.suggestion != nil)
    model.apply()
    #expect(refreshed().canUndo)
    defaults.set(PlannedBreak.json(from: []), forKey: SettingKey.plannedBreaks)
    defaults.set(BreakDifficulty.hardcore.rawValue, forKey: SettingKey.difficulty)
    #expect(!refreshed().canUndo)
  }

  @Test func everySuggestionWritesAValueTheAppAccepts() {
    let existing = PlannedBreak(id: "lunch", minuteOfDay: 720, weekdays: [2], duration: 600)
    defaults.set(PlannedBreak.json(from: [existing]), forKey: SettingKey.plannedBreaks)
    let suggestions: [ReviewSuggestion] = [
      .plannedBreak(hour: 15, weekdays: [2, 3], duration: 300, skipRate: 0.7),
      .balancedSkipping(skipRate: 0.7), .longerFocus(1800, skipRate: 0.5), .longerHeadsUp(60, postponeRate: 0.4),
      .longBreaks(every: 4), .focusGoal(minutes: 300),
    ]
    for suggestion in suggestions {
      for (key, value) in suggestion.changes(in: defaults) { defaults.set(value, forKey: key) }
      #expect(!suggestion.title.isEmpty)
      #expect(
        !suggestion.reason(for: WeekFigures(focus: 36_000, activeDays: 5, breaksTaken: 5, breaksSkipped: 5)).isEmpty)
    }
    let settings = LegacySettingsMigration.migrate { self.defaults.object(forKey: $0) }
    #expect(settings.plannedBreaks.map(\.minuteOfDay) == [720, 900])
    #expect(settings.plannedBreaks.last?.weekdays == [2, 3])
    #expect(settings.skipPolicy.difficulty == .balanced)
    #expect(settings.timer.workDuration == 1800)
    #expect(settings.timer.nudgeLeadTime == 60)
    #expect(settings.timer.longBreakEvery == 4)
    #expect(defaults.integer(forKey: SettingKey.dailyFocusGoalMinutes) == 300)
  }

  @Test func notNowHidesTheSuggestionUntilNextWeek() throws {
    try storeWeek(results: [.skipped])
    try storeWeek(0, results: [.skipped])
    let model = refreshed()
    model.dismiss()
    #expect(model.suggestion == nil && model.isAnswered && !model.canUndo)
    #expect(refreshed().isAnswered)
    let next = refreshed(at: calendar.date(byAdding: .day, value: 7, to: now))
    #expect(next.review != nil && !next.isAnswered && !next.isSeen)
  }

  @Test func theNoticeShowsOncePerWeek() throws {
    try storeWeek(results: [.completed])
    let model = makeModel()
    model.refreshNotice(in: context)
    #expect(!model.isSeen)
    model.markSeen()
    let later = makeModel()
    later.refreshNotice(in: context)
    #expect(later.isSeen && later.review == nil)
    let next = makeModel(at: calendar.date(byAdding: .day, value: 7, to: now))
    try storeWeek(0, results: [.completed])
    next.refreshNotice(in: context)
    #expect(!next.isSeen)
  }

  @Test func deletedHistoryTakesTheReviewAway() throws {
    try storeWeek(results: [.completed])
    let model = refreshed()
    try #require(model.review != nil)
    try context.delete(model: ActivityRecordModel.self)
    try context.save()
    model.refresh(in: context)
    #expect(model.review == nil && model.suggestion == nil)
  }

  @Test func reviewStateStaysOutOfBackupsAndReset() {
    for key in [SettingKey.reviewSeenWeek, SettingKey.reviewAnsweredWeek, SettingKey.reviewUndo] {
      #expect(SettingsSections.exemptKeys.contains(key))
    }
    #expect(!SettingsSections.exemptKeys.contains(SettingKey.weeklyReviewEnabled))
  }

  @Test(arguments: ["en", "es", "fr", "de"]) func theNoticeCountsBreaksInEveryLanguage(language: String) throws {
    let path = try #require(Bundle.main.path(forResource: language, ofType: "lproj"))
    let bundle = try #require(Bundle(path: path))
    let texts = [1, 12].map { count in
      String(
        localized: "Last week: \("9h") of focus, \(count) breaks taken.", bundle: bundle,
        locale: Locale(identifier: language))
    }
    #expect(texts[0].contains("9h") && texts[0].contains("1 ") && texts[1].contains("12 "))
    #expect(texts[0].replacingOccurrences(of: "1 ", with: "12 ") != texts[1])
  }

  @Test func appearingInInsightsMarksTheWeekSeen() throws {
    defaults.set(BreakDifficulty.casual.rawValue, forKey: SettingKey.difficulty)
    try storeWeek(results: [.completed])
    let model = refreshed()
    #expect(!model.isSeen)
    let window = NSWindow(
      contentRect: CGRect(x: -6000, y: -6000, width: 800, height: 500), styleMask: [.borderless], backing: .buffered,
      defer: false)
    window.isReleasedWhenClosed = false
    window.contentView = NSHostingView(rootView: WeeklyReviewSection(model: model).zenThemed())
    window.orderFrontRegardless()
    RunLoop.main.run(until: Date().addingTimeInterval(0.5))
    #expect(model.isSeen)
    window.close()
  }
}
