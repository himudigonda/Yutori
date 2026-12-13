import SuperZenCore
import SwiftUI

struct CalendarOffer: View {
  @ObservedObject var calendar: MeetingCalendar
  @AppStorage(SettingKey.calendarOfferDismissed) private var dismissed = false
  @AppStorage(SettingKey.calendarEnabled) private var enabled = CalendarSettings().enabled

  init(calendar: MeetingCalendar = .shared) {
    self.calendar = calendar
  }

  private var isOffered: Bool { calendar.access == .notAsked && enabled && !dismissed }

  var body: some View {
    if isOffered {
      VStack(alignment: .leading, spacing: ZenSpacing.sm) {
        Text("Plan breaks around your meetings? SuperZen needs to see your calendar.")
          .font(ZenFont.bodySmall)
          .foregroundStyle(ZenColor.onSurfaceVariant)
          .fixedSize(horizontal: false, vertical: true)
        HStack(spacing: ZenSpacing.xs) {
          Button(String(localized: "Allow…", comment: "Button that asks macOS for calendar access")) {
            dismissed = true
            Task { await calendar.requestAccess() }
          }
          .buttonStyle(ZenButtonStyle(kind: .tonal, size: .small))
          Button(String(localized: "Not now", comment: "Button that hides an offer")) { dismissed = true }
            .buttonStyle(ZenButtonStyle(kind: .text, size: .small))
        }
      }
      .padding(ZenSpacing.md)
      .frame(maxWidth: .infinity, alignment: .leading)
      .zenSurface(cornerRadius: ZenRadius.md)
    }
  }
}
