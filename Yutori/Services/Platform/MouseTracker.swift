import AppKit
import Combine
import YutoriCore

class MouseTracker {
  static let shared = MouseTracker()
  private var globalMonitor: Any?
  private var localMonitor: Any?
  private var ticker: AnyCancellable?
  private let pointer: () -> CGPoint
  private var targetPosition: CGPoint
  private var follower: CursorFollower
  private var isTracking = false

  var onMove: ((CGPoint) -> Void)?

  var isAnimating: Bool { ticker != nil }

  init(pointer: @escaping () -> CGPoint = { NSEvent.mouseLocation }) {
    self.pointer = pointer
    targetPosition = pointer()
    follower = CursorFollower(position: targetPosition, reduceMotion: false)
  }

  func startTracking() {
    guard !isTracking else { return }
    isTracking = true

    let events: NSEvent.EventTypeMask = [
      .mouseMoved, .leftMouseDragged, .rightMouseDragged,
      .otherMouseDragged,
    ]

    globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: events) { [weak self] _ in
      guard let self else { return }
      self.follow(self.pointer())
    }

    localMonitor = NSEvent.addLocalMonitorForEvents(matching: events) { [weak self] event in
      guard let self else { return event }
      self.follow(event.window?.convertPoint(toScreen: event.locationInWindow) ?? self.pointer())
      return event
    }

    targetPosition = pointer()
    follower.jump(to: targetPosition)
  }

  func follow(_ position: CGPoint) {
    targetPosition = position
    guard isTracking, ticker == nil else { return }
    ticker = Timer.publish(every: 1.0 / 120.0, on: .main, in: .common)
      .autoconnect()
      .sink { [weak self] _ in
        self?.emitSmoothedPosition()
      }
  }

  func stopTracking() {
    guard isTracking else { return }
    isTracking = false

    if let globalMonitor {
      NSEvent.removeMonitor(globalMonitor)
      self.globalMonitor = nil
    }
    if let localMonitor {
      NSEvent.removeMonitor(localMonitor)
      self.localMonitor = nil
    }
    ticker?.cancel()
    ticker = nil
    onMove = nil
  }

  private func emitSmoothedPosition() {
    follower.reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    guard let position = follower.step(toward: targetPosition) else {
      ticker?.cancel()
      ticker = nil
      return
    }
    onMove?(position)
  }
}
