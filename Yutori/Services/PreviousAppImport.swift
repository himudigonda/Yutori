import Foundation
import OSLog
import SQLite3

enum PreviousAppImport {
  static let bundleIdentifier = "com.himudigonda.SuperZen"
  static let folderName = "SuperZen"
  static let doneKey = "importedFromSuperZen"

  private static let logger = Logger(subsystem: "com.himudigonda.Yutori", category: "PreviousAppImport")
  private static let renamedKeys = [
    "superzen.preferences.selection": "yutori.preferences.selection",
    "superzen.preferences.drawerCollapsed": "yutori.preferences.drawerCollapsed",
    "NSWindow Frame SuperZenMainWindow": "NSWindow Frame YutoriMainWindow",
  ]

  static func run(
    into defaults: UserDefaults = .standard, domain: String = Bundle.main.bundleIdentifier ?? "",
    previousDomain: String = bundleIdentifier, in directory: URL = .applicationSupportDirectory
  ) {
    copyFiles(
      from: directory.appendingPathComponent(folderName, isDirectory: true),
      to: directory.appendingPathComponent("Yutori", isDirectory: true))
    guard !defaults.bool(forKey: doneKey) else { return }
    let stored = defaults.persistentDomain(forName: domain) ?? [:]
    for (key, value) in defaults.persistentDomain(forName: previousDomain) ?? [:] {
      let current = renamedKeys[key] ?? key
      if stored[current] == nil { defaults.set(value, forKey: current) }
    }
    defaults.set(true, forKey: doneKey)
  }

  private static func copyFiles(from previous: URL, to current: URL) {
    let files = FileManager.default
    let history = "telemetry.store"
    guard files.fileExists(atPath: previous.path),
      !files.fileExists(atPath: current.appendingPathComponent(history).path)
    else { return }
    do {
      try files.createDirectory(at: current, withIntermediateDirectories: true)
      try copy("session.json", from: previous, to: current) { try files.copyItem(at: $0, to: $1) }
      try copy(history, from: previous, to: current, using: snapshotDatabase)
    } catch {
      logger.error("Could not import SuperZen data: \(error.localizedDescription, privacy: .public)")
    }
  }

  private static func copy(
    _ name: String, from previous: URL, to current: URL, using transfer: (URL, URL) throws -> Void
  ) throws {
    let files = FileManager.default
    let source = previous.appendingPathComponent(name)
    let target = current.appendingPathComponent(name)
    guard files.fileExists(atPath: source.path), !files.fileExists(atPath: target.path) else { return }
    let partial = current.appendingPathComponent(name + ".importing")
    try? files.removeItem(at: partial)
    defer { try? files.removeItem(at: partial) }
    try transfer(source, partial)
    try files.moveItem(at: partial, to: target)
  }

  private static func snapshotDatabase(from source: URL, to target: URL) throws {
    var database: OpaquePointer?
    defer { sqlite3_close(database) }
    var status = sqlite3_open_v2(source.path, &database, SQLITE_OPEN_READONLY, nil)
    if status == SQLITE_OK {
      sqlite3_busy_timeout(database, 3000)
      let path = target.path.replacingOccurrences(of: "'", with: "''")
      status = sqlite3_exec(database, "VACUUM INTO '\(path)'", nil, nil, nil)
    }
    guard status == SQLITE_OK else {
      let message = database.map { String(cString: sqlite3_errmsg($0)) } ?? "unknown SQLite error"
      throw CocoaError(.fileReadCorruptFile, userInfo: [NSLocalizedDescriptionKey: message])
    }
  }
}
