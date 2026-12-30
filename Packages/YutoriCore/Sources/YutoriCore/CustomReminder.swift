import Foundation

public struct CustomReminder: Codable, Equatable, Sendable, Identifiable {
  public enum Timing: Codable, Equatable, Sendable {
    case every(seconds: TimeInterval)
    case at(minuteOfDay: Int, weekdays: Set<Int>)
  }

  public static let textLimit = 120
  public static let listLimit = 20
  public static let shortestInterval: TimeInterval = 60
  public static let symbols = [
    "bell.fill", "figure.stand", "figure.walk", "pills.fill", "fork.knife", "cup.and.saucer.fill", "leaf.fill",
    "sun.max.fill", "moon.fill", "heart.fill", "lungs.fill", "dumbbell.fill", "phone.fill", "book.fill",
    "pawprint.fill", "star.fill",
  ]
  static let readingRange: ClosedRange<TimeInterval> = 3...8
  static let charactersPerSecond = 20.0

  public var id: String
  public var text: String
  public var symbol: String
  public var isEnabled: Bool
  public var timing: Timing

  public init(
    id: String = UUID().uuidString, text: String, symbol: String = CustomReminder.symbols[0], isEnabled: Bool = true,
    timing: Timing
  ) {
    self.id = id
    self.text = text
    self.symbol = symbol
    self.isEnabled = isEnabled
    self.timing = timing
  }

  public var isComplete: Bool {
    guard !Self.cleaned(text).isEmpty else { return false }
    if case .at(_, let weekdays) = timing { return !weekdays.isEmpty }
    return true
  }

  var interval: TimeInterval? {
    if case .every(let seconds) = timing { return seconds }
    return nil
  }

  public var readingTime: TimeInterval {
    let seconds = Self.readingRange.lowerBound + Double(text.count) / Self.charactersPerSecond
    return min(Self.readingRange.upperBound, seconds)
  }

  var validated: CustomReminder {
    var copy = self
    copy.text = Self.cleaned(text)
    copy.symbol = Self.symbols.contains(symbol) ? symbol : Self.symbols[0]
    switch timing {
    case .every(let seconds):
      let isUsable = seconds.isFinite && seconds >= Self.shortestInterval
      copy.timing = .every(seconds: isUsable ? min(seconds, Settings.maximumDuration) : 3600)
    case .at(let minute, let weekdays):
      copy.timing = .at(minuteOfDay: TimeWindow.clamp(minute), weekdays: weekdays.filter { (1...7).contains($0) })
    }
    return copy
  }

  static func cleaned(_ raw: String) -> String {
    let words = raw.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }
    return String(words.joined(separator: " ").prefix(textLimit))
  }

  public static func list(fromJSON text: String) -> [CustomReminder] {
    sanitized((try? JSONDecoder().decode([CustomReminder].self, from: Data(text.utf8))) ?? [])
  }

  static func sanitized(_ list: [CustomReminder]) -> [CustomReminder] {
    var seen: Set<String> = []
    let usable = list.map(\.validated).filter { !$0.text.isEmpty && seen.insert($0.id).inserted }
    return Array(usable.prefix(listLimit))
  }

  public static func json(from list: [CustomReminder]) -> String {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    guard let data = try? encoder.encode(sanitized(list)) else { return "[]" }
    return String(bytes: data, encoding: .utf8) ?? "[]"
  }

  public static func saving(_ reminder: CustomReminder, in list: [CustomReminder]) -> [CustomReminder] {
    guard let index = list.firstIndex(where: { $0.id == reminder.id }) else { return list + [reminder] }
    var copy = list
    copy[index] = reminder
    return copy
  }
}
