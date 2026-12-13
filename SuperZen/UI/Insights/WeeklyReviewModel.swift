import Combine
import Foundation
import SuperZenCore
import SwiftData

@MainActor
final class WeeklyReviewModel: ObservableObject {
  private enum UndoField {
    static let week = "week"
    static let before = "before"
    static let after = "after"
    static let title = "title"
  }

  @Published private(set) var review: WeeklyReview?
  @Published private(set) var isAnswered = false
  @Published private(set) var appliedTitle: String?
  @Published private(set) var isSeen = true

  private let defaults: UserDefaults
  private let calculator: InsightsCalculator
  private let clock: @MainActor () -> Date
  private var context: ModelContext?

  init(
    defaults: UserDefaults = .standard, calendar: Calendar = .current,
    clock: @escaping @MainActor () -> Date = { Date() }
  ) {
    self.defaults = defaults
    self.clock = clock
    calculator = InsightsCalculator(calendar: calendar)
  }

  var canUndo: Bool { appliedTitle != nil }
  var suggestion: ReviewSuggestion? { isAnswered ? nil : review?.suggestion }

  func refreshNotice(in context: ModelContext) {
    if let week = calculator.reviewWeekID(at: clock()), defaults.string(forKey: SettingKey.reviewSeenWeek) == week {
      isSeen = true
    } else {
      refresh(in: context)
    }
  }

  func refresh(in context: ModelContext) {
    self.context = context
    review = defaults.bool(forKey: SettingKey.weeklyReviewEnabled) ? loadReview(in: context) : nil
    refreshAnswer()
  }

  func markSeen() {
    store(SettingKey.reviewSeenWeek)
  }

  func dismiss() {
    store(SettingKey.reviewAnsweredWeek)
  }

  func apply() {
    guard let review, let suggestion else { return }
    let changes = suggestion.changes(in: defaults)
    let before = changes.keys.reduce(into: [String: Any]()) { $0[$1] = defaults.object(forKey: $1) }
    for (key, value) in changes { defaults.set(value, forKey: key) }
    defaults.set(
      [
        UndoField.week: review.weekID, UndoField.title: suggestion.title, UndoField.before: before,
        UndoField.after: changes,
      ],
      forKey: SettingKey.reviewUndo)
    store(SettingKey.reviewAnsweredWeek)
  }

  func undo() {
    guard canUndo, let before = defaults.dictionary(forKey: SettingKey.reviewUndo)?[UndoField.before] as? [String: Any]
    else { return }
    for (key, value) in before where SettingKey.allKeys.contains(key) { defaults.set(value, forKey: key) }
    defaults.removeObject(forKey: SettingKey.reviewUndo)
    defaults.set("", forKey: SettingKey.reviewAnsweredWeek)
    if let context { refresh(in: context) }
  }

  private func loadReview(in context: ModelContext) -> WeeklyReview? {
    let now = clock()
    guard let weeks = calculator.reviewWeeks(at: now),
      let snapshot = try? InsightsViewModel.fetchSnapshot(in: context, from: weeks.previous.start, to: weeks.week.end)
    else { return nil }
    return calculator.weeklyReview(
      at: now, data: snapshot, settings: LegacySettingsMigration.migrate { self.defaults.object(forKey: $0) },
      choices: ReviewChoices(
        focusGoalMinutes: defaults.integer(forKey: SettingKey.dailyFocusGoalMinutes),
        focusGoals: SettingsCatalog.dailyFocusGoalOptions,
        workDurations: SettingsCatalog.workDurationOptions.map(\.1),
        headsUps: SettingsCatalog.reminderLeadTimeOptions.map(\.1)),
      historyStart: InsightsViewModel.historyStart(at: now, in: defaults))
  }

  private func store(_ key: String) {
    guard let review else { return }
    defaults.set(review.weekID, forKey: key)
    refreshAnswer()
  }

  private func refreshAnswer() {
    let week = review?.weekID
    isAnswered = week != nil && defaults.string(forKey: SettingKey.reviewAnsweredWeek) == week
    isSeen = week == nil || defaults.string(forKey: SettingKey.reviewSeenWeek) == week
    appliedTitle = isAnswered ? titleStillApplied(in: week) : nil
  }

  private func titleStillApplied(in week: String?) -> String? {
    guard let record = defaults.dictionary(forKey: SettingKey.reviewUndo), record[UndoField.week] as? String == week,
      let title = record[UndoField.title] as? String, let after = record[UndoField.after] as? [String: Any],
      after.allSatisfy({ key, value in (defaults.object(forKey: key) as? NSObject)?.isEqual(value) ?? false })
    else { return nil }
    return title
  }
}

extension ReviewSuggestion {
  func changes(in defaults: UserDefaults) -> [String: Any] {
    switch self {
    case .plannedBreak(let hour, let weekdays, let duration, _):
      let list = PlannedBreak.list(fromJSON: defaults.string(forKey: SettingKey.plannedBreaks) ?? "")
      let item = PlannedBreak(
        id: UUID().uuidString, minuteOfDay: hour * 60, weekdays: weekdays, duration: duration)
      return [SettingKey.plannedBreaks: PlannedBreak.json(from: PlannedBreakList.adding(item, to: list))]
    case .balancedSkipping: return [SettingKey.difficulty: BreakDifficulty.balanced.rawValue]
    case .longerFocus(let duration, _): return [SettingKey.workDuration: duration]
    case .longerHeadsUp(let lead, _): return [SettingKey.nudgeLeadTime: lead]
    case .longBreaks(let every): return [SettingKey.longBreakEvery: every]
    case .focusGoal(let minutes): return [SettingKey.dailyFocusGoalMinutes: minutes]
    }
  }

  var title: String {
    switch self {
    case .plannedBreak(let hour, _, _, _):
      return String(
        localized: "Plan a break at \(InsightsFormat.hour(hour, on: Date()))",
        comment: "Weekly review suggestion, argument is a clock hour such as 3 PM")
    case .balancedSkipping:
      return String(localized: "Switch skipping to Balanced", comment: "Weekly review suggestion")
    case .longerFocus(let duration, _):
      return String(
        localized: "Take a break every \(DurationFormat.compact(duration))",
        comment: "Weekly review suggestion, argument is a duration such as 25m")
    case .longerHeadsUp(let lead, _):
      return String(
        localized: "Get a heads-up \(DurationFormat.compact(lead)) ahead",
        comment: "Weekly review suggestion, argument is a duration such as 30s")
    case .longBreaks:
      return String(localized: "Turn on long breaks", comment: "Weekly review suggestion")
    case .focusGoal(let minutes):
      return String(
        localized: "Set your focus goal to \(DurationFormat.compact(Double(minutes) * 60))",
        comment: "Weekly review suggestion, argument is a duration such as 5h")
    }
  }

  func reason(for figures: WeekFigures) -> String {
    switch self {
    case .plannedBreak(_, let weekdays, let duration, let rate):
      let days = WeekdayOrder.summary(weekdays, calendar: .current)
      return String(
        localized:
          "You skipped \(Self.percent(rate)) of breaks around then. Adds a \(DurationFormat.compact(duration)) break: \(days).",
        comment: "Weekly review suggestion reason: a percentage, a duration such as 5m, then weekdays such as Mon, Tue")
    case .balancedSkipping(let rate):
      return String(
        localized: "You skipped \(Self.percent(rate)) of your breaks. Balanced asks you to wait a moment first.",
        comment: "Weekly review suggestion reason, argument is a percentage")
    case .longerFocus(_, let rate):
      return String(
        localized: "You skipped \(Self.percent(rate)) of your breaks. Fewer breaks may be easier to take.",
        comment: "Weekly review suggestion reason, argument is a percentage")
    case .longerHeadsUp(_, let rate):
      return String(
        localized: "You put off \(Self.percent(rate)) of your breaks. More warning helps you find a stopping point.",
        comment: "Weekly review suggestion reason, argument is a percentage")
    case .longBreaks, .focusGoal:
      return String(
        localized: "You focused \(InsightsFormat.duration(figures.focusPerActiveDay)) a day on the days you worked.",
        comment: "Weekly review suggestion reason, argument is a duration")
    }
  }

  static func percent(_ rate: Double) -> String {
    rate.formatted(.percent.precision(.fractionLength(0)))
  }
}
