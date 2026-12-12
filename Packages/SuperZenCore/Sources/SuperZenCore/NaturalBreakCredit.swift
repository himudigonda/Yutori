import Foundation

extension ActivityInterval {
  func removing(_ interval: DateInterval) -> [ActivityInterval] {
    guard overlap(with: interval) > 0 else { return [self] }
    return [
      ActivityInterval(sessionID: sessionID, kind: kind, start: start, end: max(start, interval.start)),
      ActivityInterval(sessionID: sessionID, kind: kind, start: min(end, interval.end), end: end),
    ].filter { $0.duration > 0 }
  }
}

extension TelemetrySnapshot {
  func creditingNaturalBreaks() -> TelemetrySnapshot {
    let rests = breaks.filter { $0.result == .natural && $0.rested > 0 }
      .map { DateInterval(start: $0.start, end: $0.end) }
      .sorted { $0.start < $1.start }
    guard !rests.isEmpty else { return self }
    var credited = self
    credited.activity = activity.flatMap { interval -> [ActivityInterval] in
      guard interval.kind == .idle else { return [interval] }
      return rests.filter { interval.overlap(with: $0) > 0 }
        .reduce([interval]) { pieces, rest in pieces.flatMap { $0.removing(rest) } }
    }
    return credited
  }
}
