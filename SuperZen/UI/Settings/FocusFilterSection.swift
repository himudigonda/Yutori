import AppKit
import SuperZenCore
import SwiftUI

struct FocusFilterSection: View {
  @AppStorage(SettingKey.focusFiltersEnabled) private var enabled = true
  @AppStorage(SettingKey.activeFocusFilter) private var activeRaw = ""
  var openSettings: () -> Void = { NSWorkspace.shared.open(Self.focusSettings) }

  static let focusSettings = URL(string: "x-apple.systempreferences:com.apple.Focus-Settings.extension")!

  private var active: FocusFilter? { enabled ? FocusFilter(rawValue: activeRaw) : nil }

  var body: some View {
    CardSection(
      String(localized: "Focus modes", comment: "General settings section title"),
      subtitle: String(
        localized: "Pause breaks or switch presets while a macOS Focus is on.",
        comment: "General settings section subtitle for Focus filters")
    ) {
      LabeledToggle(
        String(localized: "Follow Focus filters", comment: "General settings row title"),
        subtitle: active.map(Self.status), isOn: $enabled)
      CardDivider()
      SettingRow(
        String(localized: "Choose what each Focus does", comment: "General settings row title"),
        subtitle: String(
          localized: "Open a Focus, scroll to Focus Filters, then add SuperZen.",
          comment: "General settings row subtitle: steps to add a Focus filter")
      ) {
        PillButton(
          String(localized: "Open Settings", comment: "Button that opens macOS privacy settings"), action: openSettings)
      }
      .disabled(!enabled)
    }
  }

  static func status(_ filter: FocusFilter) -> String {
    switch filter {
    case .pause:
      return String(localized: "A Focus has paused SuperZen right now", comment: "Focus filter status")
    case .preset(let preset):
      return String(
        localized: "A Focus is using \(preset.title) right now", comment: "Focus filter status, argument is a preset")
    }
  }
}
