import CoreGraphics
import Testing

@testable import Yutori

@MainActor
@Suite(.serialized)
struct MouseTrackerTests {
  @Test func animatesOnlyWhileTheCursorIsMoving() async throws {
    var cursor = CGPoint(x: 100, y: 100)
    let tracker = MouseTracker(pointer: { cursor })
    var moves: [CGPoint] = []
    tracker.startTracking()
    defer { tracker.stopTracking() }
    tracker.onMove = { moves.append($0) }
    #expect(!tracker.isAnimating)

    cursor = CGPoint(x: 160, y: 40)
    tracker.follow(cursor)
    #expect(tracker.isAnimating)
    for _ in 0..<200 where tracker.isAnimating { try await Task.sleep(for: .milliseconds(20)) }
    #expect(!tracker.isAnimating)
    #expect(moves.last == cursor)

    tracker.follow(CGPoint(x: 10, y: 10))
    #expect(tracker.isAnimating)
    tracker.stopTracking()
    #expect(!tracker.isAnimating)
  }
}
