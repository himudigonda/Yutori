import SwiftUI

struct DailyWrapUpRows: View {
  @AppStorage(SettingKey.dailyWrapUpEnabled) private var enabled = false
  @AppStorage(SettingKey.dailyWrapUpMinute) private var minute = SettingsCatalog.defaultWorkdayEndMinute
  @State private var denied = false

  var body: some View {
    LabeledToggle(
      String(localized: "Daily wrap-up", comment: "Goals settings row title: end of day notification"),
      subtitle: denied
        ? String(
          localized: "Allow notifications for SuperZen in System Settings, then turn this on.",
          comment: "Goals settings row subtitle when notification permission is refused")
        : String(
          localized: "A notification with the day's focus time and breaks",
          comment: "Goals settings row subtitle for the daily wrap-up"),
      isOn: $enabled
    )
    .onChange(of: enabled) { _, isOn in
      guard isOn else { return }
      Task {
        denied = !(await DailyWrapUp.shared.requestPermission())
        if denied { enabled = false }
      }
    }
    if enabled {
      CardDivider()
      SettingRow(String(localized: "Wrap-up time", comment: "Goals settings row title")) {
        MenuPicker(
          String(localized: "Wrap-up time", comment: "Goals settings row title"),
          selection: $minute,
          options: ZenTimeFormat.options(stepMinutes: 30, including: [minute]),
          label: { ZenTimeFormat.string(minuteOfDay: $0) })
      }
    }
  }
}
