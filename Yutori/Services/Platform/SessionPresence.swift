import CoreGraphics
import Foundation

@MainActor
protocol PresenceProbing {
  var isSessionUsable: Bool { get }
}

@MainActor
struct SystemPresence: PresenceProbing {
  var isSessionUsable: Bool {
    guard let session = CGSessionCopyCurrentDictionary() as? [String: Any] else { return false }
    let isLocked = session["CGSSessionScreenIsLocked"] as? Bool ?? false
    let isOnConsole = session[kCGSessionOnConsoleKey as String] as? Bool ?? false
    return isOnConsole && !isLocked
  }
}

struct StaleSuspensionWatch {
  static let requiredTicks = 5
  private(set) var usableTicks = 0

  mutating func shouldRelease(isSuspended: Bool, isSessionUsable: @autoclosure () -> Bool, idle: TimeInterval) -> Bool {
    guard isSuspended, isSessionUsable() else {
      usableTicks = 0
      return false
    }
    usableTicks += 1
    guard usableTicks > Self.requiredTicks, idle < Double(Self.requiredTicks) else { return false }
    usableTicks = 0
    return true
  }
}
