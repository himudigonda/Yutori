import Foundation

public enum GuideStyle: String, CaseIterable, Codable, Sendable {
  case mixed
  case stretch
  case eyes
  case breathing
}

public struct GuideSettings: Codable, Equatable, Sendable {
  public static let minimumBreak: TimeInterval = 120

  public var enabled = true
  public var style = GuideStyle.mixed
  public var seatedOnly = false

  public init() {}
}

public enum GuidedStep: String, CaseIterable, Codable, Sendable, Identifiable {
  case shoulderRolls
  case reachUp
  case neckTilts
  case sideBend
  case wristStretch
  case calfRaises
  case openChest
  case shortWalk
  case lookFar
  case palming
  case nearFar
  case slowBlinks
  case longExhale
  case boxBreathing

  public var id: String { rawValue }

  public var style: GuideStyle {
    switch self {
    case .shoulderRolls, .reachUp, .neckTilts, .sideBend, .wristStretch, .calfRaises, .openChest, .shortWalk:
      return .stretch
    case .lookFar, .palming, .nearFar, .slowBlinks: return .eyes
    case .longExhale, .boxBreathing: return .breathing
    }
  }

  public var needsStanding: Bool {
    switch self {
    case .reachUp, .sideBend, .calfRaises, .shortWalk: return true
    default: return false
    }
  }

  public var duration: TimeInterval {
    switch self {
    case .shoulderRolls, .calfRaises, .openChest, .slowBlinks: return 30
    case .reachUp, .neckTilts, .sideBend, .wristStretch, .lookFar, .palming, .nearFar: return 40
    case .longExhale, .shortWalk: return 60
    case .boxBreathing: return 64
    }
  }

  public var breath: BreathPattern? {
    switch self {
    case .longExhale: return BreathPattern(inhale: 4, exhale: 6)
    case .boxBreathing: return BreathPattern(inhale: 4, holdIn: 4, exhale: 4, holdOut: 4)
    default: return nil
    }
  }

  public var englishTitle: String {
    switch self {
    case .shoulderRolls: return "Shoulder rolls"
    case .reachUp: return "Reach up"
    case .neckTilts: return "Neck tilts"
    case .sideBend: return "Side bends"
    case .wristStretch: return "Wrist stretch"
    case .calfRaises: return "Heel raises"
    case .openChest: return "Open your chest"
    case .shortWalk: return "Walk around"
    case .lookFar: return "Look far away"
    case .palming: return "Rest your eyes"
    case .nearFar: return "Near and far"
    case .slowBlinks: return "Slow blinks"
    case .longExhale: return "Long exhale"
    case .boxBreathing: return "Box breathing"
    }
  }

  public var englishText: String {
    switch self {
    case .shoulderRolls: return "Roll your shoulders back, slowly and wide."
    case .reachUp: return "Stand, link your fingers and reach for the ceiling."
    case .neckTilts: return "Lower one ear toward your shoulder, hold, then switch."
    case .sideBend: return "Stand, raise one arm and lean to the other side, then switch."
    case .wristStretch: return "Hold one arm out, ease the fingers back, then switch."
    case .calfRaises: return "Stand and lift your heels, then lower them slowly."
    case .openChest: return "Clasp your hands behind you and lift your chest."
    case .shortWalk: return "Take a few steps away from your desk."
    case .lookFar: return "Find the farthest thing you can see and rest your eyes on it."
    case .palming: return "Close your eyes and cover them with your palms. No pressure."
    case .nearFar: return "Look at your thumb, then at something far away. Repeat slowly."
    case .slowBlinks: return "Close your eyes gently for two seconds, open, repeat."
    case .longExhale: return "Breathe in through your nose and out for a little longer."
    case .boxBreathing: return "Breathe in, hold, breathe out, hold. Four seconds each."
    }
  }
}

public enum BreathPhase: String, CaseIterable, Sendable {
  case inhale
  case holdIn
  case exhale
  case holdOut
}

public struct BreathMoment: Equatable, Sendable {
  public var phase: BreathPhase
  public var fullness: Double

  public init(phase: BreathPhase, fullness: Double) {
    self.phase = phase
    self.fullness = fullness
  }
}

public struct BreathPattern: Equatable, Sendable {
  public var inhale: TimeInterval
  public var holdIn: TimeInterval
  public var exhale: TimeInterval
  public var holdOut: TimeInterval

  public init(inhale: TimeInterval, holdIn: TimeInterval = 0, exhale: TimeInterval, holdOut: TimeInterval = 0) {
    self.inhale = inhale
    self.holdIn = holdIn
    self.exhale = exhale
    self.holdOut = holdOut
  }

  public var length: TimeInterval { inhale + holdIn + exhale + holdOut }

  public func moment(at elapsed: TimeInterval) -> BreathMoment {
    guard length > 0, elapsed.isFinite, elapsed > 0 else { return BreathMoment(phase: .inhale, fullness: 0) }
    var position = elapsed.truncatingRemainder(dividingBy: length)
    if position < inhale { return BreathMoment(phase: .inhale, fullness: position / inhale) }
    position -= inhale
    if position < holdIn { return BreathMoment(phase: .holdIn, fullness: 1) }
    position -= holdIn
    if position < exhale { return BreathMoment(phase: .exhale, fullness: 1 - position / exhale) }
    return BreathMoment(phase: .holdOut, fullness: 0)
  }
}
