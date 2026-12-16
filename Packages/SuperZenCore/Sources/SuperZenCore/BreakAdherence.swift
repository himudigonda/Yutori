import Foundation

public struct AdherenceCell: Equatable, Sendable {
  public var weekday: Int
  public var hour: Int
  public var taken: Int
  public var total: Int

  public init(weekday: Int, hour: Int, taken: Int, total: Int) {
    self.weekday = weekday
    self.hour = hour
    self.taken = taken
    self.total = total
  }

  public var rate: Double? { total > 0 ? Double(taken) / Double(total) : nil }
}

public struct BreakAdherence: Equatable, Sendable {
  public static let defaultDays = 28

  public var weekdays: [Int]
  public var cells: [AdherenceCell]

  public init(weekdays: [Int], cells: [AdherenceCell]) {
    self.weekdays = weekdays
    self.cells = cells
  }

  public var taken: Int { cells.reduce(0) { $0 + $1.taken } }
  public var total: Int { cells.reduce(0) { $0 + $1.total } }
  public var isEmpty: Bool { total == 0 }

  public var weakest: AdherenceCell? {
    cells.filter { $0.taken < $0.total }.max {
      ($0.total - $0.taken, -($0.rate ?? 1)) < ($1.total - $1.taken, -($1.rate ?? 1))
    }
  }

  public static func analyze(
    _ breaks: [BreakRecord],
    at now: Date,
    days: Int = BreakAdherence.defaultDays,
    calendar: Calendar = .current
  ) -> BreakAdherence {
    let today = calendar.startOfDay(for: now)
    let first = calendar.date(byAdding: .day, value: -(max(1, days) - 1), to: today) ?? today
    var tallies: [Int: (taken: Int, total: Int)] = [:]
    for record in breaks
    where record.result != .postponed && record.end.isAtOrAfter(first) && record.end.isAtOrBefore(now) {
      let weekday = calendar.component(.weekday, from: record.start)
      let hour = calendar.component(.hour, from: record.start)
      var tally = tallies[weekday * InsightsCalculator.hoursPerDay + hour] ?? (0, 0)
      tally.total += 1
      if record.result.wasTaken { tally.taken += 1 }
      tallies[weekday * InsightsCalculator.hoursPerDay + hour] = tally
    }
    let weekdays = (0..<7).map { (calendar.firstWeekday - 1 + $0) % 7 + 1 }
    let cells = weekdays.flatMap { weekday in
      (0..<InsightsCalculator.hoursPerDay).map { hour in
        let tally = tallies[weekday * InsightsCalculator.hoursPerDay + hour]
        return AdherenceCell(weekday: weekday, hour: hour, taken: tally?.taken ?? 0, total: tally?.total ?? 0)
      }
    }
    return BreakAdherence(weekdays: weekdays, cells: cells)
  }
}
