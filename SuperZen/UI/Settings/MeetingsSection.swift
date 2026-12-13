import SuperZenCore
import SwiftUI

struct MeetingsSection: View {
  @ObservedObject var calendar: MeetingCalendar
  @AppStorage(SettingKey.calendarEnabled) private var enabled = CalendarSettings().enabled
  @AppStorage(SettingKey.calendarHoldBreaks) private var holdDuring = CalendarSettings().holdDuring
  @AppStorage(SettingKey.calendarBreakBefore) private var breakBefore = CalendarSettings().breakBefore
  @AppStorage(SettingKey.calendarEveryBusyEvent) private var everyBusyEvent = CalendarSettings().everyBusyEvent
  @AppStorage(SettingKey.calendarExcluded) private var excludedCSV = ""

  init(calendar: MeetingCalendar = .shared) {
    self.calendar = calendar
  }

  var body: some View {
    CardSection(
      String(localized: "Meetings", comment: "Break schedule section title"),
      subtitle: String(
        localized: "Reads event times from Calendar on this Mac. Nothing is stored or sent.",
        comment: "Break schedule meetings subtitle")
    ) {
      if calendar.access != .granted {
        CalendarAccessRow(calendar: calendar)
        CardDivider()
      }
      Group {
        LabeledToggle(
          String(localized: "Plan breaks around meetings", comment: "Meetings row title"), isOn: $enabled)
        Group {
          CardDivider()
          LabeledToggle(
            String(localized: "Hold breaks during meetings", comment: "Meetings row title"),
            subtitle: String(
              localized: "The break starts when the meeting ends", comment: "Meetings row subtitle"),
            isOn: $holdDuring)
          CardDivider()
          LabeledToggle(
            String(localized: "Take the break before a meeting", comment: "Meetings row title"),
            subtitle: String(
              localized: "Moves a break that would land in a meeting to just before it",
              comment: "Meetings row subtitle"),
            isOn: $breakBefore)
          CardDivider()
          LabeledToggle(
            String(localized: "Count every busy event", comment: "Meetings row title"),
            subtitle: String(
              localized: "Otherwise only events with other people or a video link count",
              comment: "Meetings row subtitle"),
            isOn: $everyBusyEvent)
          ForEach(calendar.calendars) { choice in
            CardDivider()
            LabeledToggle(
              choice.title, subtitle: choice.account.isEmpty ? nil : choice.account, isOn: includes(choice.id))
          }
        }
        .disabled(!enabled)
      }
      .disabled(calendar.access != .granted)
    }
    .task { await calendar.refresh(at: Date()) }
  }

  private func includes(_ id: String) -> Binding<Bool> {
    Binding(
      get: { !CalendarSettings.identifiers(fromCSV: excludedCSV).contains(id) },
      set: { included in
        let others = CalendarSettings.identifiers(fromCSV: excludedCSV).filter { $0 != id }
        excludedCSV = CalendarSettings.csv(from: included ? others : others + [id])
      })
  }
}

struct CalendarAccessRow: View {
  @ObservedObject var calendar: MeetingCalendar

  var body: some View {
    switch calendar.access {
    case .notAsked:
      SettingRow(
        String(localized: "Calendar access", comment: "Calendar permission row title"),
        subtitle: String(
          localized: "Keeps breaks clear of your meetings",
          comment: "Calendar permission row subtitle before asking")
      ) {
        PillButton(String(localized: "Allow…", comment: "Button that asks macOS for calendar access")) {
          Task { await calendar.requestAccess() }
        }
      }
    case .denied:
      SettingRow(
        String(localized: "Calendar access is off", comment: "Calendar permission row title when denied"),
        subtitle: String(
          localized: "Turn on full access for SuperZen in System Settings.",
          comment: "Calendar permission row subtitle when denied")
      ) {
        PillButton(String(localized: "Open Settings", comment: "Button that opens macOS privacy settings")) {
          calendar.openPrivacySettings()
        }
      }
    case .granted:
      EmptyView()
    }
  }
}
