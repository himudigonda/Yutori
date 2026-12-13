import SuperZenCore
import SwiftUI

struct GuidedBreaksSection: View {
  @AppStorage(SettingKey.guidedBreaksEnabled) private var enabled = GuideSettings().enabled
  @AppStorage(SettingKey.guidedBreakStyle) private var styleRaw = GuideSettings().style.rawValue
  @AppStorage(SettingKey.guidedBreaksSeatedOnly) private var seatedOnly = GuideSettings().seatedOnly

  var body: some View {
    CardSection(
      String(localized: "Guided breaks", comment: "Break schedule section title"),
      subtitle: String(
        localized: "Breaks of 2 minutes or more walk you through short steps.",
        comment: "Break schedule guided breaks subtitle")
    ) {
      LabeledToggle(
        String(localized: "Guide me through breaks", comment: "Guided breaks row title"), isOn: $enabled)
      CardDivider()
      Group {
        SettingRow(String(localized: "Steps", comment: "Guided breaks row title for the kind of steps")) {
          MenuPicker(
            String(localized: "Steps", comment: "Guided breaks row title for the kind of steps"),
            selection: $styleRaw, options: GuideStyle.allCases.map(\.rawValue),
            label: { (GuideStyle(rawValue: $0) ?? .mixed).title })
        }
        CardDivider()
        LabeledToggle(
          String(localized: "Seated steps only", comment: "Guided breaks row title"),
          subtitle: String(
            localized: "Leaves out anything that needs you to stand up", comment: "Guided breaks row subtitle"),
          isOn: $seatedOnly)
      }
      .disabled(!enabled)
    }
  }
}
