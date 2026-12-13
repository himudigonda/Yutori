import SuperZenCore
import SwiftUI

struct WorkloadRows: View {
  @AppStorage(SettingKey.workloadLongBreaks) private var enabled = WorkloadSettings().enabled
  @AppStorage(SettingKey.workloadLimit) private var limit = WorkloadSettings().limit

  var body: some View {
    LabeledToggle(
      String(localized: "Sooner after heavy typing", comment: "Long breaks row title"),
      subtitle: String(
        localized: "Counts key presses and clicks, never which keys", comment: "Long breaks row subtitle"),
      isOn: $enabled)
    CardDivider()
    SettingRow(
      String(localized: "Heavy means", comment: "Long breaks row title for the typing limit"),
      subtitle: String(
        localized: "Keys and clicks since your last long break", comment: "Long breaks row subtitle")
    ) {
      MenuPicker(
        String(localized: "Heavy means", comment: "Long breaks row title for the typing limit"), selection: $limit,
        options: WorkloadSettings.limits, label: { $0.formatted() })
    }
    .disabled(!enabled)
  }
}
