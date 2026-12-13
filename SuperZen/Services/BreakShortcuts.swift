import AppKit
import Combine
import SuperZenCore

@MainActor
final class BreakShortcuts: ObservableObject {
  static let shared = BreakShortcuts()

  @Published private(set) var failedName: String?
  @Published private(set) var names: [String]?

  private let defaults: UserDefaults
  private let runner: any ShortcutRunning
  private(set) var running: Task<Void, Never>?
  private var terminationObserver: AnyCancellable?

  init(defaults: UserDefaults = .standard, runner: any ShortcutRunning = SystemShortcuts()) {
    self.defaults = defaults
    self.runner = runner
  }

  func breakBegan(_ kind: BreakKind) {
    guard kind == .long || !defaults.bool(forKey: SettingKey.breakShortcutLongOnly) else { return }
    defaults.set(true, forKey: SettingKey.breakShortcutPending)
    run(name(SettingKey.breakShortcutStart))
  }

  func breakFinished() {
    guard takePending() else { return }
    run(name(SettingKey.breakShortcutEnd))
  }

  func start(duringBreak kind: BreakKind?) {
    if let kind {
      if !defaults.bool(forKey: SettingKey.breakShortcutPending) { breakBegan(kind) }
    } else {
      breakFinished()
    }
    terminationObserver = NotificationCenter.default
      .publisher(for: NSApplication.willTerminateNotification)
      .sink { [weak self] _ in self?.appWillQuit() }
  }

  func appWillQuit() {
    guard takePending() else { return }
    running?.cancel()
    if let name = name(SettingKey.breakShortcutEnd) { runner.launch(name) }
  }

  func run(_ name: String?) {
    running?.cancel()
    guard let name else { return }
    running = Task { [runner] in
      do {
        try await runner.run(name)
        if !Task.isCancelled { failedName = nil }
      } catch {
        if !Task.isCancelled { failedName = name }
      }
    }
  }

  func loadNames() async {
    guard let found = try? await runner.names() else { return }
    names = found
  }

  private func name(_ key: String) -> String? {
    let stored = defaults.string(forKey: key) ?? ""
    return stored.isEmpty ? nil : stored
  }

  private func takePending() -> Bool {
    guard defaults.bool(forKey: SettingKey.breakShortcutPending) else { return false }
    defaults.set(false, forKey: SettingKey.breakShortcutPending)
    return true
  }
}
