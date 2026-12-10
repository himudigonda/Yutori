import SwiftUI

private struct ZenOverlayHost: ViewModifier {
  @State private var isModal = false

  func body(content: Content) -> some View {
    content
      .disabled(isModal)
      .overlayPreferenceValue(ZenDialogPreferenceKey.self) { presentation in
        ZStack {
          if let presentation {
            ZenDialogLayer(presentation: presentation)
              .onAppear { isModal = true }
              .onDisappear { isModal = false }
          }
        }
        .zenAnimation(.standard, value: presentation != nil)
      }
      .overlayPreferenceValue(ZenMenuPreferenceKey.self) { presentation in
        ZStack {
          if let presentation {
            ZenMenuLayer(presentation: presentation)
          }
        }
        .zenAnimation(.quick, value: presentation != nil)
      }
      .overlayPreferenceValue(ZenTooltipPreferenceKey.self) { presentation in
        if let presentation {
          ZenTooltipLayer(presentation: presentation)
        }
      }
  }
}

extension View {
  func zenOverlayHost() -> some View {
    modifier(ZenOverlayHost())
  }
}
