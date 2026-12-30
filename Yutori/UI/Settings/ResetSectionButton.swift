import SwiftUI

struct ResetSectionButton: View {
  let section: PreferencesSection
  @State private var confirming = false

  private var extraNote: String? {
    switch section {
    case .general:
      return String(
        localized: "Open at login is not changed.",
        comment: "Settings reset confirmation message, extra line for the General page")
    case .breakSchedule:
      return String(
        localized: "Your planned breaks and app list are removed too.",
        comment: "Settings reset confirmation message, extra line for the Break Schedule page")
    case .wellnessReminders:
      return String(
        localized: "Your affirmations are removed too.",
        comment: "Settings reset confirmation message, extra line for the Wellness page")
    default:
      return nil
    }
  }

  var body: some View {
    if !section.settingKeys.isEmpty {
      HStack {
        Spacer(minLength: 0)
        Button(String(localized: "Reset this page to defaults", comment: "Settings reset button")) {
          confirming = true
        }
        .buttonStyle(ZenButtonStyle(kind: .text, size: .small))
      }
      .zenDialog(isPresented: $confirming) {
        ZenDialogSurface(
          title: String(
            localized: "Reset \(section.localizedTitle) settings?",
            comment: "Settings reset confirmation title with the page name"),
          message: String(
            localized: "Every option on this page returns to its default. Other pages are not changed.",
            comment: "Settings reset confirmation message")
            + (extraNote.map { " " + $0 } ?? "")
        ) {
          EmptyView()
        } actions: {
          Button(String(localized: "Cancel", comment: "Cancel button")) {
            confirming = false
          }
          .buttonStyle(.zenText)
          Button(String(localized: "Reset", comment: "Settings reset confirm button")) {
            confirming = false
            SettingsSections.reset(section)
          }
          .buttonStyle(.zenDestructive)
        }
      }
    }
  }
}
