import Foundation

public enum WellnessKind: String, CaseIterable, Codable, Sendable {
  case posture, blink, water, affirmation, custom

  public static let builtIn: [WellnessKind] = [.posture, .blink, .water, .affirmation]

  public var displayDuration: TimeInterval {
    switch self {
    case .posture, .blink, .water: return 2
    case .affirmation: return 3.5
    case .custom: return 3
    }
  }
}

public struct Reminder: Codable, Equatable, Sendable {
  public var enabled: Bool
  public var interval: TimeInterval

  public init(enabled: Bool, interval: TimeInterval) {
    self.enabled = enabled
    self.interval = interval
  }
}

public struct WellnessSettings: Codable, Equatable, Sendable {
  public static let multiplierRange: ClosedRange<Double> = 0.1...2.0

  public var posture = Reminder(enabled: true, interval: 1800)
  public var blink = Reminder(enabled: true, interval: 600)
  public var water = Reminder(enabled: true, interval: 3600)
  public var affirmation = Reminder(enabled: true, interval: 3600)
  public var durationMultiplier: Double = 1.0

  public init() {}

  public subscript(kind: WellnessKind) -> Reminder {
    get {
      switch kind {
      case .posture: return posture
      case .blink: return blink
      case .water: return water
      case .affirmation: return affirmation
      case .custom: return Reminder(enabled: false, interval: 3600)
      }
    }
    set {
      switch kind {
      case .posture: posture = newValue
      case .blink: blink = newValue
      case .water: water = newValue
      case .affirmation: affirmation = newValue
      case .custom: break
      }
    }
  }

  public func displayDuration(of kind: WellnessKind) -> TimeInterval {
    kind.displayDuration * multiplier
  }

  public func displayDuration(of reminder: CustomReminder) -> TimeInterval {
    reminder.readingTime * multiplier
  }

  private var multiplier: Double {
    min(Self.multiplierRange.upperBound, max(Self.multiplierRange.lowerBound, durationMultiplier))
  }
}
