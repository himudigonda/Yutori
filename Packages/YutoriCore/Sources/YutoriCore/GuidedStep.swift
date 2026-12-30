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
  public var off: Set<String> = []
  public var order: [String] = []
  public var custom: [CustomExercise] = []

  public init() {}

  public init(from decoder: any Decoder) throws {
    let values = try decoder.container(keyedBy: CodingKeys.self)
    enabled = try values.decodeIfPresent(Bool.self, forKey: .enabled) ?? enabled
    style = try values.decodeIfPresent(GuideStyle.self, forKey: .style) ?? style
    seatedOnly = try values.decodeIfPresent(Bool.self, forKey: .seatedOnly) ?? seatedOnly
    off = try values.decodeIfPresent(Set<String>.self, forKey: .off) ?? off
    order = try values.decodeIfPresent([String].self, forKey: .order) ?? order
    custom = try values.decodeIfPresent([CustomExercise].self, forKey: .custom) ?? custom
  }

  public var exercises: [GuidedStep] {
    let all = GuidedStep.allCases + custom.map(GuidedStep.custom)
    let ranks = Dictionary(order.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
    return all.enumerated()
      .sorted { ranks[$0.element.id] ?? order.count + $0.offset < ranks[$1.element.id] ?? order.count + $1.offset }
      .map(\.element)
  }

  public func order(moving id: String, by distance: Int) -> [String] {
    var ids = exercises.map(\.id)
    guard let index = ids.firstIndex(of: id), ids.indices.contains(index + distance) else { return order }
    ids.swapAt(index, index + distance)
    return ids
  }

  public static func ids(fromCSV text: String) -> [String] {
    text.split(separator: ",").map(String.init)
  }

  public static func csv(from ids: some Sequence<String>) -> String {
    ids.joined(separator: ",")
  }

  func validated() -> GuideSettings {
    var copy = self
    copy.custom = CustomExercise.sanitized(custom)
    return copy
  }
}

public struct CustomExercise: Codable, Hashable, Sendable, Identifiable {
  public static let titleLimit = 60
  public static let textLimit = 120
  public static let listLimit = 20
  public static let durations: [TimeInterval] = [20, 30, 40, 60, 90, 120]
  static let durationRange: ClosedRange<TimeInterval> = 20...300
  private static let idPrefix = "custom-"

  public var id: String
  public var title: String
  public var text: String
  public var duration: TimeInterval

  public init(id: String? = nil, title: String, text: String, duration: TimeInterval = 30) {
    self.id = id ?? Self.idPrefix + UUID().uuidString
    self.title = title
    self.text = text
    self.duration = duration
  }

  public var isComplete: Bool { !Self.cleaned(title, limit: Self.titleLimit).isEmpty }

  var validated: CustomExercise {
    var copy = self
    copy.title = Self.cleaned(title, limit: Self.titleLimit)
    copy.text = Self.cleaned(text, limit: Self.textLimit)
    let range = Self.durationRange
    copy.duration = duration.isFinite ? min(range.upperBound, max(range.lowerBound, duration)) : range.lowerBound
    return copy
  }

  private static func cleaned(_ raw: String, limit: Int) -> String {
    let words = raw.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }
    return String(words.joined(separator: " ").prefix(limit))
  }

  static func sanitized(_ list: [CustomExercise]) -> [CustomExercise] {
    var seen: Set<String> = []
    let usable = list.map(\.validated).filter {
      !$0.title.isEmpty && $0.id.hasPrefix(idPrefix) && !$0.id.contains(",") && seen.insert($0.id).inserted
    }
    return Array(usable.prefix(listLimit))
  }

  public static func list(fromJSON text: String) -> [CustomExercise] {
    sanitized((try? JSONDecoder().decode([CustomExercise].self, from: Data(text.utf8))) ?? [])
  }

  public static func json(from list: [CustomExercise]) -> String {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    guard let data = try? encoder.encode(sanitized(list)) else { return "[]" }
    return String(bytes: data, encoding: .utf8) ?? "[]"
  }

  public static func saving(_ exercise: CustomExercise, in list: [CustomExercise]) -> [CustomExercise] {
    guard let index = list.firstIndex(where: { $0.id == exercise.id }) else { return list + [exercise] }
    var copy = list
    copy[index] = exercise
    return copy
  }
}

public enum GuidedStep: CaseIterable, Codable, Hashable, Sendable, Identifiable {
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
  case custom(CustomExercise)

  public static let allCases: [GuidedStep] = [
    .shoulderRolls, .reachUp, .neckTilts, .sideBend, .wristStretch, .calfRaises, .openChest, .shortWalk, .lookFar,
    .palming, .nearFar, .slowBlinks, .longExhale, .boxBreathing,
  ]

  public var id: String {
    if case .custom(let exercise) = self { return exercise.id }
    return String(describing: self)
  }

  public var style: GuideStyle {
    switch self {
    case .shoulderRolls, .reachUp, .neckTilts, .sideBend, .wristStretch, .calfRaises, .openChest, .shortWalk:
      return .stretch
    case .lookFar, .palming, .nearFar, .slowBlinks: return .eyes
    case .longExhale, .boxBreathing: return .breathing
    case .custom: return .mixed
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
    case .custom(let exercise): return exercise.duration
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
    case .custom(let exercise): return exercise.title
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
    case .custom(let exercise): return exercise.text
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
