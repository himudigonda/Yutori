import Foundation

public enum InsightHeadline: Equatable, Sendable {
  case nothingRecorded
  case goalReached(focus: TimeInterval, goal: TimeInterval)
  case progress(focus: TimeInterval, goal: TimeInterval, percent: Int)
}

public enum InsightNote: Equatable, Sendable {
  case bestFocusHours(start: Int, end: Int)
  case focusUp(Double)
  case focusDown(Double)
}

public enum InsightNarrator {
  public static let focusWindowHours = 2
  public static let minimumWindowFocus: TimeInterval = 1800
  public static let notableTrend = 0.1

  public static func headline(for insights: Insights, goals: InsightsGoals) -> InsightHeadline {
    guard insights.hasData else { return .nothingRecorded }
    let goal = goals.focusSeconds * Double(insights.range.dayCount)
    if insights.focus >= goal - InsightsCalculator.goalTolerance {
      return .goalReached(focus: insights.focus, goal: goal)
    }
    let percent = Int.saturating((insights.focus / goal * 100).rounded(.down))
    return .progress(focus: insights.focus, goal: goal, percent: min(99, max(0, percent)))
  }

  public static func notes(for insights: Insights, heatmap: HourlyHeatmap) -> [InsightNote] {
    var notes: [InsightNote] = []
    if let best = bestFocusWindow(in: heatmap) { notes.append(best) }
    if let trend = insights.trend, abs(trend) >= notableTrend {
      notes.append(trend > 0 ? .focusUp(trend) : .focusDown(-trend))
    }
    return notes
  }

  static func bestFocusWindow(in heatmap: HourlyHeatmap) -> InsightNote? {
    let hours = InsightsCalculator.hoursPerDay
    var totals = [TimeInterval](repeating: 0, count: hours)
    for cell in heatmap.cells where totals.indices.contains(cell.hour) {
      totals[cell.hour] += cell.focus
    }
    let windows = (0...(hours - focusWindowHours)).map { start in
      (start: start, focus: totals[start..<(start + focusWindowHours)].reduce(0, +))
    }
    let best = windows.max { ($0.focus, totals[$0.start]) < ($1.focus, totals[$1.start]) }
    guard let best, best.focus >= minimumWindowFocus else { return nil }
    return .bestFocusHours(start: best.start, end: (best.start + focusWindowHours) % hours)
  }
}
