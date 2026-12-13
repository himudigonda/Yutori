import Foundation

public struct WeekFigures: Equatable, Sendable {
  public var focus: TimeInterval
  public var activeDays: Int
  public var breaksTaken: Int
  public var breaksSkipped: Int
  public var breaksPostponed: Int

  public init(
    focus: TimeInterval, activeDays: Int, breaksTaken: Int, breaksSkipped: Int, breaksPostponed: Int = 0
  ) {
    self.focus = focus
    self.activeDays = activeDays
    self.breaksTaken = breaksTaken
    self.breaksSkipped = breaksSkipped
    self.breaksPostponed = breaksPostponed
  }

  public var breaks: Int { breaksTaken + breaksSkipped }
  public var skipRate: Double { breaks > 0 ? Double(breaksSkipped) / Double(breaks) : 0 }
  public var postponeRate: Double {
    let offered = breaks + breaksPostponed
    return offered > 0 ? Double(breaksPostponed) / Double(offered) : 0
  }
  public var focusPerActiveDay: TimeInterval { activeDays > 0 ? focus / Double(activeDays) : 0 }
}

public enum ReviewSuggestion: Equatable, Sendable {
  case plannedBreak(hour: Int, weekdays: Set<Int>, duration: TimeInterval, skipRate: Double)
  case balancedSkipping(skipRate: Double)
  case longerFocus(TimeInterval, skipRate: Double)
  case longerHeadsUp(TimeInterval, postponeRate: Double)
  case longBreaks(every: Int)
  case focusGoal(minutes: Int)
}

public struct ReviewChoices: Equatable, Sendable {
  public var focusGoalMinutes: Int
  public var focusGoals: [Int]
  public var workDurations: [TimeInterval]
  public var headsUps: [TimeInterval]

  public init(
    focusGoalMinutes: Int, focusGoals: [Int], workDurations: [TimeInterval], headsUps: [TimeInterval]
  ) {
    self.focusGoalMinutes = focusGoalMinutes
    self.focusGoals = focusGoals
    self.workDurations = workDurations
    self.headsUps = headsUps
  }
}

public struct WeeklyReview: Equatable, Sendable {
  public static let minimumActiveDays = 3
  public static let minimumBreaks = 10
  public static let historyDays = 14

  public var weekID: String
  public var week: DateInterval
  public var figures: WeekFigures
  public var previous: WeekFigures?
  public var suggestion: ReviewSuggestion?
}

extension InsightsCalculator {
  public func reviewWeeks(at now: Date) -> (week: DateInterval, previous: DateInterval)? {
    guard let current = calendar.dateInterval(of: .weekOfYear, for: now)?.start,
      let start = calendar.date(byAdding: .day, value: -7, to: current),
      let earlier = calendar.date(byAdding: .day, value: -14, to: current)
    else { return nil }
    return (DateInterval(start: start, end: current), DateInterval(start: earlier, end: start))
  }

  public func reviewWeekID(at now: Date) -> String? {
    guard let week = reviewWeeks(at: now)?.week else { return nil }
    let parts = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: week.start)
    return "\(parts.yearForWeekOfYear ?? 0)-W\(parts.weekOfYear ?? 0)"
  }

  public func weeklyReview(
    at now: Date, data recorded: TelemetrySnapshot, settings: Settings, choices: ReviewChoices, historyStart: Date?
  ) -> WeeklyReview? {
    guard let weeks = reviewWeeks(at: now), let weekID = reviewWeekID(at: now) else { return nil }
    if let historyStart, weeks.week.start < historyStart { return nil }
    let figures = weekFigures(in: weeks.week, data: recorded)
    guard figures.activeDays >= WeeklyReview.minimumActiveDays, figures.breaks >= WeeklyReview.minimumBreaks
    else { return nil }
    let earlier = weekFigures(in: weeks.previous, data: recorded)
    let wasPruned = historyStart.map { weeks.previous.start < $0 } ?? false
    let breaks = recorded.breaks.filter { belongs($0, to: weeks.week) }
    return WeeklyReview(
      weekID: weekID, week: weeks.week, figures: figures,
      previous: earlier.activeDays > 0 && !wasPruned ? earlier : nil,
      suggestion: suggestion(for: figures, breaks: breaks, settings: settings, choices: choices))
  }

  func weekFigures(in week: DateInterval, data: TelemetrySnapshot) -> WeekFigures {
    let active = data.activity.filter { $0.kind == .active }
    let inWeek = active.compactMap { interval -> ActivityInterval? in
      guard interval.overlap(with: week) > 0 else { return nil }
      var piece = interval
      piece.start = max(interval.start, week.start)
      piece.end = min(interval.end, week.end)
      return piece
    }
    let breaks = data.breaks.filter { belongs($0, to: week) }
    let offered = breaks.filter { $0.result != .postponed }
    let taken = offered.filter { $0.result.wasTaken }.count
    return WeekFigures(
      focus: total(inWeek, in: week), activeDays: split(inWeek, by: .day).values.filter { $0 > 0 }.count,
      breaksTaken: taken, breaksSkipped: offered.count - taken, breaksPostponed: breaks.count - offered.count)
  }

  private func belongs(_ record: BreakRecord, to week: DateInterval) -> Bool {
    record.end.isAtOrAfter(week.start) && record.end < week.end
  }

  func suggestion(
    for week: WeekFigures, breaks: [BreakRecord], settings: Settings, choices: ReviewChoices
  ) -> ReviewSuggestion? {
    plannedBreakSuggestion(breaks, settings: settings)
      ?? skippingSuggestion(week, settings: settings, choices: choices)
      ?? headsUpSuggestion(week, settings: settings, choices: choices)
      ?? longBreakSuggestion(week, settings: settings)
      ?? focusGoalSuggestion(week, choices: choices)
  }

  private func plannedBreakSuggestion(_ breaks: [BreakRecord], settings: Settings) -> ReviewSuggestion? {
    guard case .plannedBreak(let hour, let rate) = SkipPattern.analyze(breaks, calendar: calendar).advice,
      !settings.plannedBreaks.contains(where: { abs($0.minuteOfDay - (hour * 60 + 30)) <= 60 })
    else { return nil }
    let skipped = breaks.filter {
      $0.result == .skipped && calendar.component(.hour, from: $0.start) == hour
    }
    let weekdays = Set(skipped.map { calendar.component(.weekday, from: $0.start) })
    return .plannedBreak(
      hour: hour, weekdays: weekdays, duration: settings.timer.longBreakDuration, skipRate: rate)
  }

  private func skippingSuggestion(
    _ week: WeekFigures, settings: Settings, choices: ReviewChoices
  ) -> ReviewSuggestion? {
    if week.skipRate >= 0.6, settings.skipPolicy.difficulty == .casual {
      return .balancedSkipping(skipRate: week.skipRate)
    }
    guard week.skipRate >= 0.4, settings.timer.workDuration < 3000,
      let next = choices.workDurations.sorted().first(where: { $0 > settings.timer.workDuration })
    else { return nil }
    return .longerFocus(next, skipRate: week.skipRate)
  }

  private func headsUpSuggestion(
    _ week: WeekFigures, settings: Settings, choices: ReviewChoices
  ) -> ReviewSuggestion? {
    guard week.postponeRate >= 0.3,
      let next = choices.headsUps.sorted().first(where: { $0 > settings.timer.nudgeLeadTime })
    else { return nil }
    return .longerHeadsUp(next, postponeRate: week.postponeRate)
  }

  private func longBreakSuggestion(_ week: WeekFigures, settings: Settings) -> ReviewSuggestion? {
    guard settings.timer.longBreakEvery == 0, settings.timer.shortBreakDuration < 300,
      week.focusPerActiveDay >= 3 * 3600
    else { return nil }
    return .longBreaks(every: TimerSettings().longBreakEvery)
  }

  private func focusGoalSuggestion(_ week: WeekFigures, choices: ReviewChoices) -> ReviewSuggestion? {
    let average = week.focusPerActiveDay / 60
    let goal = Double(choices.focusGoalMinutes)
    guard average >= goal * 1.25 || average <= goal * 0.6,
      let nearest = choices.focusGoals.min(by: { abs(Double($0) - average) < abs(Double($1) - average) }),
      nearest != choices.focusGoalMinutes
    else { return nil }
    return .focusGoal(minutes: nearest)
  }
}
