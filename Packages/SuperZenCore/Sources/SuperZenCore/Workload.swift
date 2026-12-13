import Foundation

public struct WorkloadSettings: Codable, Equatable, Sendable {
  public static let limits = [5_000, 8_000, 12_000]

  public var enabled = true
  public var limit = 8_000

  public init() {}

  public func validated() -> WorkloadSettings {
    var copy = self
    copy.limit = min(max(limit, Self.limits.min() ?? limit), Self.limits.max() ?? limit)
    return copy
  }
}

public struct InputMeter: Equatable, Sendable {
  private var last: [UInt32]?

  public init() {}

  public mutating func advance(to counters: [UInt32]) -> Int {
    defer { last = counters }
    guard let last, last.count == counters.count else { return 0 }
    return zip(counters, last).reduce(0) { $0 + Int($1.0 &- $1.1) }
  }
}

extension SessionState {
  var hasHeavyWorkload: Bool {
    settings.workload.enabled && settings.timer.longBreakEvery > 0 && inputsSinceLongBreak >= settings.workload.limit
  }

  public var isLongBreakForWorkload: Bool {
    owedBreak == nil && hasHeavyWorkload && !isLongBreakDueByCycle
  }
}

extension Reducer {
  mutating func countInputs(_ count: Int) {
    state.inputsSinceLongBreak = min(state.inputsSinceLongBreak + count, Int(Int32.max))
  }

  @discardableResult
  mutating func clearInputs() -> Int {
    defer { state.inputsSinceLongBreak = 0 }
    return state.inputsSinceLongBreak
  }

  mutating func restoreInputs(from session: BreakSession) {
    if let count = session.inputsBeforeBreak { state.inputsSinceLongBreak = count }
  }
}
