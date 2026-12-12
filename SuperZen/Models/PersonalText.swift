import Foundation

nonisolated enum PersonalText {
  static let lineLimit = 120
  static let listLimit = 20

  static func line(_ raw: String) -> String {
    let words = raw.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }
    return String(words.joined(separator: " ").prefix(lineLimit))
  }

  static func list(fromJSON text: String) -> [String] {
    let stored = (try? JSONDecoder().decode([String].self, from: Data(text.utf8))) ?? []
    return stored.reduce(into: []) { $0 = adding($1, to: $0) }
  }

  static func json(from list: [String]) -> String {
    (try? JSONEncoder().encode(list)).flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
  }

  static func adding(_ raw: String, to list: [String]) -> [String] {
    let text = line(raw)
    guard !text.isEmpty, list.count < listLimit, !list.contains(text) else { return list }
    return list + [text]
  }
}
