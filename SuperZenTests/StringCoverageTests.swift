import Foundation
import Testing

private enum SourceStrings {
  static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()

  static let markers = [
    #"localized:\s*""#, #"\b(?:CardSection|PageSection)\(\s*""#,
    #"(?:LocalizedStringResource|IntentDescription\?|TypeDisplayRepresentation)\s*=\s*""#,
    #"@Parameter\(title:\s*""#,
  ]

  static func files() throws -> [URL] {
    let app = root.appendingPathComponent("SuperZen")
    let found = FileManager.default.enumerator(at: app, includingPropertiesForKeys: nil)?.allObjects as? [URL]
    return try #require(found).filter { $0.pathExtension == "swift" }
  }

  static func keys(in text: String) throws -> [String] {
    try markers.flatMap { marker -> [String] in
      let regex = try NSRegularExpression(pattern: marker)
      return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { match in
        Range(match.range, in: text).map { literal(in: text, from: $0.upperBound) }
      }
    }
  }

  static func literal(in text: String, from start: String.Index) -> String {
    var key = ""
    var index = start
    while index < text.endIndex, text[index] != "\"" {
      guard text[index] == "\\" else {
        key.append(text[index])
        index = text.index(after: index)
        continue
      }
      index = text.index(after: index)
      if text[index] == "(" {
        index = endOfParentheses(in: text, from: index)
        key += "%@"
      } else {
        key.append(text[index] == "n" ? "\n" : text[index])
        index = text.index(after: index)
      }
    }
    return key
  }

  private static func endOfParentheses(in text: String, from start: String.Index) -> String.Index {
    var depth = 0
    var index = start
    repeat {
      if text[index] == "(" { depth += 1 }
      if text[index] == ")" { depth -= 1 }
      index = text.index(after: index)
    } while depth > 0 && index < text.endIndex
    return index
  }

  static func normalized(_ key: String) -> String {
    key.replacing(#/%(?:\d\$)?(?:lld|@|lf)/#, with: "%@").replacing("%%", with: "%")
  }
}

struct StringCoverageTests {
  @Test func literalsAreReadWithTheirPlaceholders() throws {
    let source = #"String(localized: "Skip in \(menu.value(for: 1))s") + String(localized: "Say \"hi\"")"#
    #expect(try SourceStrings.keys(in: source) == ["Skip in %@s", "Say \"hi\""])
  }

  @Test func everyStringInTheAppIsInTheCatalog() throws {
    let url = SourceStrings.root.appendingPathComponent("SuperZen/Localizable.xcstrings")
    let root = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    let strings = try #require(root["strings"] as? [String: Any])
    let known = Set(strings.keys.map(SourceStrings.normalized))
    var missing: [String] = []
    for file in try SourceStrings.files() {
      let text = try String(contentsOf: file, encoding: .utf8)
      missing += try SourceStrings.keys(in: text).filter { !known.contains(SourceStrings.normalized($0)) }
        .map { "\(file.lastPathComponent): \($0)" }
    }
    #expect(missing.isEmpty, "Not in the catalog: \(missing)")
  }
}
