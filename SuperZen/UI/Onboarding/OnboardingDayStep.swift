import SuperZenCore
import SwiftUI

struct OnboardingDayStep: View {
  @AppStorage(SettingKey.focusScheduleEnabled) private var scheduleEnabled = false
  @AppStorage(SettingKey.focusScheduleStartMinute) private var startMinute = SettingsCatalog.defaultWorkdayStartMinute
  @AppStorage(SettingKey.focusScheduleEndMinute) private var endMinute = SettingsCatalog.defaultWorkdayEndMinute
  @AppStorage(SettingKey.focusScheduleWeekdays) private var weekdays = SettingsCatalog.defaultWeekdaysCSV
  @AppStorage(SettingKey.deferralDuringCalls) private var waitsDuringCalls = DeferralSettings().duringCalls
  @AppStorage(SettingKey.deferralDuringFullscreen) private var waitsInFullscreen = DeferralSettings().duringFullscreen
  @AppStorage(SettingKey.postureEnabled) private var postureEnabled = true
  @AppStorage(SettingKey.blinkEnabled) private var blinkEnabled = true
  @AppStorage(SettingKey.waterEnabled) private var waterEnabled = true
  @AppStorage(SettingKey.affirmationEnabled) private var affirmationEnabled = true

  @ObservedObject private var calendar = MeetingCalendar.shared
  @AppStorage(SettingKey.calendarEnabled) private var plansAroundMeetings = CalendarSettings().enabled

  var body: some View {
    VStack(alignment: .leading, spacing: ZenSpacing.md) {
      VStack(alignment: .leading, spacing: 0) {
        LabeledToggle(
          String(localized: "Only during working hours", comment: "Onboarding working hours toggle"),
          subtitle: String(
            localized: "Outside them SuperZen sleeps.", comment: "Onboarding working hours toggle subtitle"),
          isOn: $scheduleEnabled)
        if scheduleEnabled {
          VStack(alignment: .leading, spacing: ZenSpacing.sm) {
            TimeRangePicker(start: $startMinute, end: $endMinute, rule: .allowsOvernight)
            WeekdayPicker(csv: $weekdays)
          }
          .padding(.horizontal, ZenSpacing.md)
          .padding(.bottom, ZenSpacing.sm)
        }
      }
      .zenSurface(cornerRadius: ZenRadius.md)

      VStack(alignment: .leading, spacing: 0) {
        LabeledToggle(
          String(localized: "Wait while I'm on a call", comment: "Onboarding call deferral toggle"),
          isOn: $waitsDuringCalls)
        CardDivider()
        LabeledToggle(
          String(localized: "Wait while an app is fullscreen", comment: "Onboarding fullscreen deferral toggle"),
          isOn: $waitsInFullscreen)
        CardDivider()
        if calendar.access == .granted {
          LabeledToggle(
            String(localized: "Plan breaks around meetings", comment: "Meetings row title"), isOn: $plansAroundMeetings)
        } else {
          CalendarAccessRow(calendar: calendar)
        }
      }
      .zenSurface(cornerRadius: ZenRadius.md)

      VStack(alignment: .leading, spacing: ZenSpacing.xs) {
        Text("Reminders between breaks")
          .font(ZenFont.labelLarge)
          .foregroundStyle(ZenColor.onSurface)
        ViewThatFits(in: .horizontal) {
          HStack(spacing: ZenSpacing.xs) {
            bodyChips
            mindChips
          }
          VStack(alignment: .leading, spacing: ZenSpacing.xs) {
            HStack(spacing: ZenSpacing.xs) { bodyChips }
            HStack(spacing: ZenSpacing.xs) { mindChips }
          }
        }
      }
    }
    .task { await calendar.refresh(at: Date()) }
  }

  @ViewBuilder private var bodyChips: some View {
    chip(String(localized: "Posture", comment: "Wellness reminder card title: posture"), $postureEnabled)
    chip(String(localized: "Blink", comment: "Wellness reminder card title: blink"), $blinkEnabled)
  }

  @ViewBuilder private var mindChips: some View {
    chip(String(localized: "Water", comment: "Onboarding reminder chip: hydration"), $waterEnabled)
    chip(
      String(localized: "Affirmations", comment: "Wellness reminder card title: affirmations"),
      $affirmationEnabled)
  }

  private func chip(_ title: String, _ isOn: Binding<Bool>) -> some View {
    ZenFilterChip(title: title, isSelected: isOn.wrappedValue) { isOn.wrappedValue.toggle() }
  }
}
