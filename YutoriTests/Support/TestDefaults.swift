import Foundation

enum TestDefaults {
  static func suiteName(_ label: String = "suite") -> String {
    NSTemporaryDirectory() + "YutoriTests/\(label)-\(UUID().uuidString)"
  }

  static func make(_ label: String = "suite") -> UserDefaults {
    UserDefaults(suiteName: suiteName(label))!
  }
}
