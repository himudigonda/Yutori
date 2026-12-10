import AppKit
import SuperZenCore

@MainActor
final class SystemActivityObserver: NSObject {
  static let screenLocked = Notification.Name("com.apple.screenIsLocked")
  static let screenUnlocked = Notification.Name("com.apple.screenIsUnlocked")

  private let onEvent: @MainActor (SessionEvent) -> Void
  private var tokens: [NSObjectProtocol] = []

  init(onEvent: @escaping @MainActor (SessionEvent) -> Void) {
    self.onEvent = onEvent
    super.init()
    let workspace = NSWorkspace.shared.notificationCenter
    tokens = [
      observe(workspace, NSWorkspace.willSleepNotification, .suspend(.sleep)),
      observe(workspace, NSWorkspace.didWakeNotification, .resume(.sleep)),
      observe(workspace, NSWorkspace.sessionDidResignActiveNotification, .suspend(.sessionSwitch)),
      observe(workspace, NSWorkspace.sessionDidBecomeActiveNotification, .resume(.sessionSwitch)),
    ]
    // AppKit holds distributed notifications while the app is inactive, which a menu bar app nearly always is.
    let distributed = DistributedNotificationCenter.default()
    distributed.addObserver(
      self, selector: #selector(screenDidLock), name: Self.screenLocked, object: nil,
      suspensionBehavior: .deliverImmediately)
    distributed.addObserver(
      self, selector: #selector(screenDidUnlock), name: Self.screenUnlocked, object: nil,
      suspensionBehavior: .deliverImmediately)
  }

  @objc private func screenDidLock() { onEvent(.suspend(.screenLock)) }

  @objc private func screenDidUnlock() { onEvent(.resume(.screenLock)) }

  private func observe(
    _ center: NotificationCenter, _ name: Notification.Name, _ event: SessionEvent
  ) -> NSObjectProtocol {
    center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
      MainActor.assumeIsolated { self?.onEvent(event) }
    }
  }
}
