import Foundation

public enum QualityFactorKind: String, CaseIterable, Sendable {
  case focus
  case breaks
  case wellness
  case interruptions
}

public struct QualityFactor: Equatable, Sendable {
  public var kind: QualityFactorKind
  public var value: Double?
  public var share: Double
  public var points: Int
  public var maximum: Int

  public init(kind: QualityFactorKind, value: Double?, share: Double, points: Int, maximum: Int) {
    self.kind = kind
    self.value = value
    self.share = share
    self.points = points
    self.maximum = maximum
  }
}

extension QualityWeights {
  func weight(of kind: QualityFactorKind) -> Double {
    switch kind {
    case .focus: return focus
    case .breaks: return breaks
    case .wellness: return wellness
    case .interruptions: return interruptions
    }
  }
}

extension InsightsCalculator {
  func qualityScore(_ components: [QualityFactorKind: Double], weights: QualityWeights) -> Int {
    let total = QualityFactorKind.allCases.reduce(0) { $0 + weights.weight(of: $1) }
    guard total > 0 else { return 50 }
    let weighted = QualityFactorKind.allCases.reduce(0.0) {
      $0 + (components[$1] ?? Self.neutralComponent) * weights.weight(of: $1)
    }
    return Int.saturating((max(0, min(1, weighted / total)) * 100).rounded())
  }

  func qualityFactors(_ components: [QualityFactorKind: Double], weights: QualityWeights) -> [QualityFactor] {
    let total = QualityFactorKind.allCases.reduce(0) { $0 + weights.weight(of: $1) }
    guard total > 0 else { return [] }
    let exact = QualityFactorKind.allCases.map { kind in
      max(0, min(1, components[kind] ?? Self.neutralComponent)) * weights.weight(of: kind) / total * 100
    }
    var points = exact.map { Int.saturating($0.rounded(.down)) }
    let missing = max(0, qualityScore(components, weights: weights) - points.reduce(0, +))
    let byRemainder = exact.indices.sorted {
      (exact[$0] - Double(points[$0]), -$0) > (exact[$1] - Double(points[$1]), -$1)
    }
    for index in byRemainder.prefix(missing) { points[index] += 1 }
    return QualityFactorKind.allCases.enumerated().map { index, kind in
      let share = weights.weight(of: kind) / total
      return QualityFactor(
        kind: kind, value: components[kind], share: share, points: points[index],
        maximum: Int.saturating((share * 100).rounded()))
    }
  }
}
