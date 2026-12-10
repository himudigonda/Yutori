import SwiftUI

nonisolated struct EmergencyExitCountdown: Equatable {
  static let length = 10

  private(set) var remaining: Int?

  var isRunning: Bool { remaining != nil }

  mutating func toggle() {
    remaining = isRunning ? nil : Self.length
  }

  mutating func tick() -> Bool {
    guard let current = remaining else { return false }
    remaining = current > 1 ? current - 1 : nil
    return current <= 1
  }
}

struct EmergencyExitButton: View {
  let remaining: Int?
  let toggle: () -> Void

  var body: some View {
    Button(action: toggle) {
      Text(title).contentTransition(.numericText(countsDown: true))
    }
    .buttonStyle(ZenButtonStyle(kind: .text, size: .small))
    .accessibilityLabel(title)
    .accessibilityHint(
      String(
        localized: "Ends this break after a 10 second wait. Press again to stay.",
        comment: "VoiceOver hint for the hardcore break screen emergency exit button"))
  }

  private var title: String {
    if let remaining {
      return String(
        localized: "Leaving in \(remaining)s. Press to stay",
        comment: "Hardcore break screen emergency exit button while counting down, with seconds remaining")
    }
    return String(localized: "Emergency exit", comment: "Hardcore break screen button that ends the break after a wait")
  }
}
