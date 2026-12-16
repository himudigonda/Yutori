import AppKit
import SwiftUI

struct WindowVisibilityReader: NSViewRepresentable {
  let onChange: @MainActor (Bool) -> Void

  func makeNSView(context: Context) -> WindowVisibilityView { WindowVisibilityView(onChange: onChange) }
  func updateNSView(_ nsView: WindowVisibilityView, context: Context) { nsView.onChange = onChange }
}

final class WindowVisibilityView: NSView {
  var onChange: @MainActor (Bool) -> Void

  init(onChange: @escaping @MainActor (Bool) -> Void) {
    self.onChange = onChange
    super.init(frame: .zero)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("init(coder:) is not supported")
  }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    let name = NSWindow.didChangeOcclusionStateNotification
    NotificationCenter.default.removeObserver(self, name: name, object: nil)
    if let window {
      NotificationCenter.default.addObserver(self, selector: #selector(report), name: name, object: window)
    }
    report()
  }

  @objc private func report() {
    onChange(window?.occlusionState.contains(.visible) == true)
  }
}
