import Foundation

enum TestDefaults {
  static func suiteName(_ label: String = "suite") -> String {
    NSTemporaryDirectory() + "SuperZenTests/\(label)-\(UUID().uuidString)"
  }

  static func make(_ label: String = "suite") -> UserDefaults {
    UserDefaults(suiteName: suiteName(label))!
  }
}
