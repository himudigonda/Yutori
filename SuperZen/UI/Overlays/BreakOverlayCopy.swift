import Foundation
import SuperZenCore

struct BreakOverlayCopy: Equatable {
  let difficulty: BreakDifficulty
  let canSkip: Bool
  let skipSecondsRemaining: Int
  var canPostpone = false
  var postponesExhausted = false

  static func headline(custom: String) -> String {
    let message = PersonalText.line(custom)
    guard message.isEmpty else { return message }
    return String(localized: "Take a moment to breathe", comment: "Break screen headline")
  }

  var showsLater: Bool { difficulty != .hardcore }

  var skipTitle: String {
    if difficulty == .hardcore && !canSkip {
      return String(localized: "No skips allowed", comment: "Break screen skip button while hardcore blocks skipping")
    }
    if !canSkip {
      return String(
        localized: "Wait \(skipSecondsRemaining)s",
        comment: "Break screen skip button while the skip lock counts down, with seconds remaining")
    }
    return String(localized: "Skip break", comment: "Break screen skip button")
  }

  var skipAccessibilityLabel: String {
    switch difficulty {
    case .hardcore where !canSkip:
      return String(
        localized: "Skipping disabled in hardcore mode",
        comment: "VoiceOver label for the disabled skip button in hardcore mode")
    case .hardcore, .balanced, .casual:
      return canSkip
        ? String(localized: "Skip break", comment: "VoiceOver label for the enabled skip button")
        : String(
          localized: "Skip available in \(skipSecondsRemaining) seconds",
          comment: "VoiceOver label for the skip button while still locked, with seconds remaining")
    }
  }

  var laterAccessibilityLabel: String {
    if canPostpone {
      return String(localized: "Snooze break", comment: "VoiceOver label for the Snooze button on the break screen")
    }
    if postponesExhausted {
      return String(
        localized: "No snoozes left for this break",
        comment: "VoiceOver label for the disabled Snooze button once every snooze has been used")
    }
    return String(
      localized: "Snooze available once skipping unlocks",
      comment: "VoiceOver label for the disabled Snooze button while the skip lock is still active")
  }

  var statusMessage: String {
    if difficulty == .hardcore && canSkip {
      return String(
        localized: "You're on a call or in a meeting. You can skip this break.",
        comment: "Break screen status message in hardcore mode while a call or meeting lets the break be skipped")
    }
    if difficulty == .hardcore {
      return String(
        localized: "Stay focused. No skips allowed.",
        comment: "Break screen status message shown in hardcore mode")
    }
    if difficulty == .balanced && !canSkip {
      return String(
        localized: "Almost there. Just wait a few seconds.",
        comment: "Break screen status message while balanced-mode skip lock is active")
    }
    return String(
      localized: "Enjoy a quick break to relax and recharge!",
      comment: "Default break screen status message")
  }
}

extension StateManager {
  var breakOverlayCopy: BreakOverlayCopy {
    BreakOverlayCopy(
      difficulty: difficulty, canSkip: canSkip, skipSecondsRemaining: skipSecondsRemaining,
      canPostpone: menuBar.actions.canPostpone,
      postponesExhausted: session.postponesUsed >= session.settings.timer.maxPostpones)
  }
}
