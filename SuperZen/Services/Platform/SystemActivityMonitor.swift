import CoreGraphics
import SuperZenCore

@MainActor
final class SystemActivityMonitor: ActivityMonitoring {
  private static let inputEvents: [CGEventType] = [
    .mouseMoved, .leftMouseDown, .rightMouseDown, .otherMouseDown, .keyDown, .flagsChanged, .scrollWheel,
    .leftMouseDragged, .rightMouseDragged, .otherMouseDragged,
  ]

  private static let countedEvents: [CGEventType] = [.keyUp, .leftMouseDown, .rightMouseDown, .otherMouseDown]

  private var meter = InputMeter()

  func sample() -> ActivitySample {
    ActivitySample(
      secondsSinceInput: Self.inputEvents.map(Self.secondsSince).min() ?? 0,
      secondsSinceKeyboard: Self.secondsSince(.keyDown),
      newInputs: meter.advance(
        to: Self.countedEvents.map {
          CGEventSource.counterForEventType(.combinedSessionState, eventType: $0)
        }))
  }

  private static func secondsSince(_ type: CGEventType) -> Double {
    CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: type)
  }
}
