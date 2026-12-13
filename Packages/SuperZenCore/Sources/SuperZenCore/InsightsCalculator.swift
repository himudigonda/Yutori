import Foundation

public struct InsightsCalculator: Sendable {
  public static let minimumPaceSample: TimeInterval = 900
  public static let goalTolerance: TimeInterval = 0.5
  public static let neutralComponent = 0.5

  public let calendar: Calendar

  public init(calendar: Calendar = .current) {
    self.calendar = calendar
  }

  public func interval(for range: InsightsRange, at now: Date) -> DateInterval {
    let today = calendar.startOfDay(for: now)
    let start = calendar.date(byAdding: .day, value: -(range.dayCount - 1), to: today) ?? today
    return DateInterval(start: start, end: max(start, now))
  }

  public func comparisonInterval(for range: InsightsRange, at now: Date) -> DateInterval {
    let current = interval(for: range, at: now)
    let start = calendar.date(byAdding: .day, value: -range.dayCount, to: current.start) ?? current.start
    let end = calendar.date(byAdding: .day, value: -range.dayCount, to: current.end) ?? start
    return DateInterval(start: start, end: max(start, end))
  }

  public func fetchStart(for range: InsightsRange, at now: Date, streakLookbackDays: Int) -> Date {
    let today = calendar.startOfDay(for: now)
    let streakStart = calendar.date(byAdding: .day, value: -max(0, streakLookbackDays), to: today) ?? today
    return min(comparisonInterval(for: range, at: now).start, streakStart)
  }

  public func compute(
    _ range: InsightsRange,
    at now: Date,
    data recorded: TelemetrySnapshot,
    configuration: InsightsConfiguration
  ) -> Insights {
    let data = recorded.creditingNaturalBreaks()
    let window = interval(for: range, at: now)
    let goals = configuration.goals
    let days = Double(range.dayCount)
    let active = data.activity.filter { $0.kind == .active }
    let focus = total(active, in: window)
    let idle = total(data.activity.filter { $0.kind == .idle }, in: window)
    let sessionLengths = sessionFocus(active, in: window)
    let interruptions = countInterruptions(data.activity, in: window, threshold: configuration.interruptionThreshold)

    let windowBreaks = data.breaks.filter { window.contains($0.end) }
    let breaks = windowBreaks.filter { $0.result != .postponed }
    let taken = breaks.filter { $0.result.wasTaken }.count
    let skipped = breaks.count - taken
    let wellness = data.wellness.filter { window.contains($0.at) }
    let wellnessDone = wellness.filter(\.completed).count

    let focusRate = ratio(focus, focus + idle)
    let breakRate = ratio(Double(taken), Double(breaks.count))
    let wellnessRate = ratio(Double(wellnessDone), Double(wellness.count))
    let interruptionScore = focus > 0 ? 1 / (1 + Double(interruptions) / (focus / 3600)) : nil

    let buckets = buckets(for: range, window: window, active: active, now: now)
    let previous = comparisonInterval(for: range, at: now)
    let comparison = total(active, in: previous)
    let comparisonWasPruned = configuration.historyStart.map { previous.start < $0 } ?? false

    return Insights(
      range: range,
      interval: window,
      focus: focus,
      idle: idle,
      focusRate: focusRate,
      sessions: sessionLengths.count,
      averageSession: sessionLengths.isEmpty ? 0 : sessionLengths.reduce(0, +) / Double(sessionLengths.count),
      longestSession: sessionLengths.max() ?? 0,
      interruptions: interruptions,
      breaksTaken: taken,
      breaksSkipped: skipped,
      breakRate: breakRate,
      skipRate: ratio(Double(skipped), Double(breaks.count)),
      wellnessCompleted: wellnessDone,
      wellnessTotal: wellness.count,
      wellnessRate: wellnessRate,
      wellnessByKind: WellnessKind.allCases.compactMap { kind in
        let scoped = wellness.filter { $0.kind == kind }
        guard kind != .custom || !scoped.isEmpty else { return nil }
        return WellnessTally(kind: kind, completed: scoped.filter(\.completed).count, total: scoped.count)
      },
      focusGoalProgress: min(1, focus / (goals.focusSeconds * days)),
      breakGoalProgress: min(1, Double(taken) / (Double(goals.breaks) * days)),
      wellnessGoalProgress: min(1, Double(wellnessDone) / (Double(goals.wellness) * days)),
      qualityScore: qualityScore(
        [focusRate, breakRate, wellnessRate, interruptionScore], weights: configuration.profile.weights),
      hasData: focus + idle > 0 || !windowBreaks.isEmpty || !wellness.isEmpty,
      streakDays: streak(active: active, goal: goals.focusSeconds, at: now),
      activeDays: range == .today
        ? (focus > 0 ? 1 : 0)
        : buckets.filter { $0.focus > 0 }.count,
      buckets: buckets,
      bestBucket: buckets.filter { $0.focus > 0 }.max { $0.focus < $1.focus },
      trend: comparison > 0 && !comparisonWasPruned ? (focus - comparison) / comparison : nil,
      forecast: forecast(range, at: now, focus: focus, active: active, configuration: configuration)
    )
  }

  public func streak(active: [ActivityInterval], goal: TimeInterval, at now: Date) -> Int {
    let elapsed = active.map {
      ActivityInterval(sessionID: $0.sessionID, kind: $0.kind, start: $0.start, end: $0.end.clamped(notAfter: now))
    }
    let daily = split(elapsed, by: .day)
    let target = goal - Self.goalTolerance
    var day = calendar.startOfDay(for: now)
    var count = (daily[day] ?? 0) >= target ? 1 : 0
    while let previous = calendar.date(byAdding: .day, value: -1, to: day).map(calendar.startOfDay),
      (daily[previous] ?? 0) >= target
    {
      count += 1
      day = previous
    }
    return count
  }

  func total(_ intervals: [ActivityInterval], in window: DateInterval) -> TimeInterval {
    intervals.reduce(0) { $0 + $1.overlap(with: window) }
  }

  func sessionFocus(_ active: [ActivityInterval], in window: DateInterval) -> [TimeInterval] {
    var bySession: [UUID: TimeInterval] = [:]
    for interval in active {
      let seconds = interval.overlap(with: window)
      if seconds > 0 { bySession[interval.sessionID, default: 0] += seconds }
    }
    return Array(bySession.values)
  }

  func runs(_ activity: [ActivityInterval]) -> [ActivityInterval] {
    var merged: [ActivityInterval] = []
    for interval in activity.sorted(by: { $0.start < $1.start }) {
      if var last = merged.last, last.kind == interval.kind, last.sessionID == interval.sessionID,
        interval.start.timeIntervalSince(last.end) <= TelemetryRecorder.mergeTolerance
      {
        last.end = max(last.end, interval.end)
        merged[merged.count - 1] = last
      } else {
        merged.append(interval)
      }
    }
    return merged
  }

  func countInterruptions(_ activity: [ActivityInterval], in window: DateInterval, threshold: TimeInterval) -> Int {
    runs(activity).filter { run in
      run.kind == .idle && run.duration >= threshold && window.contains(run.start.addingTimeInterval(threshold))
    }.count
  }

  func split(_ intervals: [ActivityInterval], by component: Calendar.Component) -> [Date: TimeInterval] {
    var totals: [Date: TimeInterval] = [:]
    for interval in intervals {
      var cursor = interval.start
      while cursor < interval.end, let unit = calendar.dateInterval(of: component, for: cursor) {
        let pieceEnd = min(interval.end, unit.end)
        totals[unit.start, default: 0] += pieceEnd.timeIntervalSince(cursor)
        cursor = pieceEnd
      }
    }
    return totals
  }

  func buckets(
    for range: InsightsRange, window: DateInterval, active: [ActivityInterval], now: Date
  ) -> [InsightsBucket] {
    let component: Calendar.Component = range == .today ? .hour : .day
    let totals = split(active, by: component)
    guard let lastDay = calendar.dateInterval(of: .day, for: now) else { return [] }
    var result: [InsightsBucket] = []
    var cursor = window.start
    while cursor < lastDay.end, let unit = calendar.dateInterval(of: component, for: cursor) {
      result.append(InsightsBucket(interval: unit, focus: totals[unit.start] ?? 0))
      cursor = unit.end
    }
    return result
  }

  func qualityScore(_ components: [Double?], weights: QualityWeights) -> Int {
    let weightList = [weights.focus, weights.breaks, weights.wellness, weights.interruptions]
    let totalWeight = weightList.reduce(0, +)
    guard totalWeight > 0 else { return 50 }
    let weighted = zip(components, weightList).reduce(0.0) { sum, pair in
      sum + (pair.0 ?? Self.neutralComponent) * pair.1
    }
    return Int.saturating((max(0, min(1, weighted / totalWeight)) * 100).rounded())
  }

  func forecast(
    _ range: InsightsRange,
    at now: Date,
    focus: TimeInterval,
    active: [ActivityInterval],
    configuration: InsightsConfiguration
  ) -> Forecast {
    let goal = configuration.goals.focusSeconds
    guard range == .today else {
      let expectedDays = Double(range.dayCount - 1) + todayFraction(at: now, window: configuration.workWindow)
      let expected = expectedDays / Double(range.dayCount)
      let actual = focus / (goal * Double(range.dayCount))
      return .pace(delta: actual - expected)
    }

    let remaining = goal - focus
    if remaining <= Self.goalTolerance { return .goalMet }
    let work = workToday(at: now, window: configuration.workWindow)
    let elapsed = work.worked.reduce(0) { $0 + $1.duration }
    let left = work.left.reduce(0) { $0 + $1.duration }
    if left <= 0 { return .workdayOver(shortBy: remaining) }
    if elapsed <= 0 { return .beforeWorkday(needed: remaining) }

    let focusAtWork = work.worked.reduce(0) { $0 + total(active, in: $1) }
    guard elapsed >= Self.minimumPaceSample, focusAtWork > 0 else { return .gatheringPace(needed: remaining) }

    let pace = focusAtWork / elapsed
    if let eta = moment(after: remaining / pace, in: work.left) { return .onTrack(eta: eta) }
    return .shortfall(projected: focus + pace * left, goal: goal)
  }

  func workToday(at now: Date, window: TimeWindow?) -> (worked: [DateInterval], left: [DateInterval]) {
    let today = calendar.startOfDay(for: now)
    let wholeDay = calendar.dateInterval(of: .day, for: now) ?? DateInterval(start: today, duration: 86_400)
    var segments = [wholeDay]
    if let window, window.startMinute != window.endMinute {
      let yesterday = calendar.date(byAdding: .day, value: -1, to: today)
      let shifts = [yesterday, today].compactMap { $0 }.compactMap {
        DayProgress.shift(of: window, on: $0, calendar: calendar)?.intersection(with: wholeDay)
      }
      if !shifts.isEmpty { segments = shifts.filter { $0.duration > 0 } }
    }
    return (
      segments.filter { $0.start < now }.map { DateInterval(start: $0.start, end: min($0.end, now)) },
      segments.filter { now < $0.end }.map { DateInterval(start: max($0.start, now), end: $0.end) }
    )
  }

  func moment(after seconds: TimeInterval, in segments: [DateInterval]) -> Date? {
    var pending = seconds
    for segment in segments {
      if pending <= segment.duration { return segment.start.addingTimeInterval(pending) }
      pending -= segment.duration
    }
    return nil
  }

  func todayFraction(at now: Date, window: TimeWindow?) -> Double {
    let work = workToday(at: now, window: window)
    let elapsed = work.worked.reduce(0) { $0 + $1.duration }
    let length = elapsed + work.left.reduce(0) { $0 + $1.duration }
    return length > 0 ? elapsed / length : 0
  }

  private func ratio(_ part: Double, _ whole: Double) -> Double? {
    whole > 0 ? part / whole : nil
  }
}
