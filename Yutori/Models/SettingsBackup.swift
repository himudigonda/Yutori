import Foundation

enum SettingsBackup {
  enum Failure: Error, Equatable {
    case notABackup
    case newerVersion
  }

  static let currentVersion = 1
  static let maximumBytes = 1_000_000
  private static let appName = "Yutori"
  private static let acceptedAppNames = [appName, PreviousAppImport.folderName]
  private static let machineKeys = [
    SettingKey.customImagePath, SettingKey.breakShortcutStart, SettingKey.breakShortcutEnd,
  ]

  static var keys: [String] {
    let excluded = SettingsSections.exemptKeys.union(machineKeys)
    return SettingKey.allKeys.filter { !excluded.contains($0) }.sorted()
  }

  static func export(from defaults: UserDefaults) throws -> Data {
    let settings = keys.reduce(into: [String: Any]()) { $0[$1] = defaults.object(forKey: $1) }
    let root: [String: Any] = ["app": appName, "version": currentVersion, "settings": settings]
    return try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys])
  }

  @discardableResult
  static func restore(_ data: Data, into defaults: UserDefaults) throws -> Int {
    guard data.count <= maximumBytes,
      let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
      let app = root["app"] as? String, acceptedAppNames.contains(app), let version = root["version"] as? Int,
      let settings = root["settings"] as? [String: Any]
    else { throw Failure.notABackup }
    guard version <= currentVersion else { throw Failure.newerVersion }

    let accepted = keys.compactMap { key -> (String, Any)? in
      guard let value = settings[key], hasSameType(value, as: defaults.object(forKey: key)),
        SettingLimits.allow(value, for: key)
      else { return nil }
      return (key, value)
    }
    guard !accepted.isEmpty else { throw Failure.notABackup }
    for (key, value) in accepted { defaults.set(value, forKey: key) }
    return accepted.count
  }

  private static func hasSameType(_ value: Any, as current: Any?) -> Bool {
    switch current {
    case is String: return value is String
    case let number as NSNumber:
      guard let candidate = value as? NSNumber else { return false }
      return isBoolean(candidate) == isBoolean(number)
    default: return false
    }
  }

  private static func isBoolean(_ number: NSNumber) -> Bool {
    CFGetTypeID(number) == CFBooleanGetTypeID()
  }
}
