import AppKit
import SuperZenCore
import SwiftUI

struct GeneralSettingsView: View {
  @AppStorage(SettingKey.launchAtLogin) private var launchAtLogin = false
  @AppStorage(SettingKey.menuBarDisplay) private var menuBarDisplay: String = SettingsCatalog.menuBarDisplayDefault
  @AppStorage(SettingKey.timerStyle) private var timerStyle: String = SettingsCatalog.timerStyleDefault
  @AppStorage(SettingKey.focusScheduleEnabled) private var focusScheduleEnabled = false
  @AppStorage(SettingKey.focusScheduleStartMinute) private var focusScheduleStartMinute = SettingsCatalog
    .defaultWorkdayStartMinute
  @AppStorage(SettingKey.focusScheduleEndMinute) private var focusScheduleEndMinute = SettingsCatalog
    .defaultWorkdayEndMinute
  @AppStorage(SettingKey.focusScheduleWeekdays) private var focusScheduleWeekdays: String = SettingsCatalog
    .defaultWeekdaysCSV
  @AppStorage(SettingKey.focusScheduleAutoResume) private var focusScheduleAutoResume = true
  @AppStorage(SettingKey.dayProgressEnabled) private var dayProgressEnabled = false
  @AppStorage(SettingKey.dayProgressStartMinute) private var dayProgressStartMinute = SettingsCatalog
    .defaultWorkdayStartMinute
  @AppStorage(SettingKey.dayProgressEndMinute) private var dayProgressEndMinute = SettingsCatalog
    .defaultWorkdayEndMinute
  @AppStorage(SettingKey.dayProgressBarStyle) private var dayProgressBarStyle: String = SettingsCatalog
    .dayProgressBarStyleDefault
  @AppStorage(SettingKey.dayProgressMetric) private var dayProgressMetric: String = SettingsCatalog
    .dayProgressMetricDefault
  @AppStorage(SettingKey.dayProgressFills) private var dayProgressFills = true
  @AppStorage(SettingKey.dailyFocusGoalMinutes) private var dailyFocusGoalMinutes = SettingsCatalog
    .dailyFocusGoalDefault
  @AppStorage(SettingKey.dailyBreakGoalCount) private var dailyBreakGoalCount = SettingsCatalog.dailyBreakGoalDefault

  @AppStorage(SettingKey.weeklyReviewEnabled) private var weeklyReviewEnabled = true
  @AppStorage(SettingKey.dataRetentionEnabled) private var dataRetentionEnabled = true
  @AppStorage(SettingKey.dataRetentionDays) private var dataRetentionDays = SettingsCatalog.dataRetentionDaysDefault

  private var keepsEnoughHistory: Bool { !dataRetentionEnabled || dataRetentionDays >= WeeklyReview.historyDays }

  private var scheduleIssues: [SettingsIssue] {
    SettingsValidation.issues(in: .standard).filter { $0.section == .general }
  }

  var body: some View {
    SettingsPage {
      CardSection("Startup") {
        LabeledToggle(
          String(localized: "Launch at login", comment: "General settings row title"),
          isOn: $launchAtLogin
        )
        .disabled(LaunchManager.shared.unavailableReason != nil)
        if let reason = LaunchManager.shared.unavailableReason ?? LaunchManager.shared.failureNote
          ?? LaunchManager.shared.approvalNote
        {
          ValidationNote(reason)
        }
      }
      .onAppear { launchAtLogin = LaunchManager.shared.isEnabled }
      .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
        launchAtLogin = LaunchManager.shared.isEnabled
      }
      .onChange(of: launchAtLogin) { _, enabled in
        let actual = LaunchManager.shared.setLaunchAtLogin(enabled)
        if actual != enabled { launchAtLogin = actual }
      }

      CardSection("Menu Bar") {
        SettingRow(
          String(localized: "Display status in menu bar", comment: "General settings row title")
        ) {
          MenuPicker(
            String(localized: "Display status in menu bar", comment: "General settings row title"),
            selection: $menuBarDisplay,
            options: SettingsCatalog.menuBarDisplayOptions,
            label: { SettingsCatalog.menuBarDisplayName($0) })
        }
        CardDivider()
        SettingRow(String(localized: "Timer style", comment: "General settings row title")) {
          MenuPicker(
            String(localized: "Timer style", comment: "General settings row title"),
            selection: $timerStyle,
            options: SettingsCatalog.timerStyleOptions,
            label: { $0 })
        }
      }

      CardSection("Automation") {
        LabeledToggle(
          String(localized: "Enable focus schedule", comment: "General settings row title"),
          isOn: $focusScheduleEnabled)
        CardDivider()
        Group {
          SettingRow(String(localized: "Active weekdays", comment: "General settings row title")) {
            WeekdayPicker(csv: $focusScheduleWeekdays)
          }
          CardDivider()
          SettingRow(
            String(localized: "Active hours", comment: "General settings row title"),
            subtitle: focusScheduleEndMinute < focusScheduleStartMinute
              ? String(
                localized: "Overnight hours belong to the day they start",
                comment: "General settings row subtitle for an overnight schedule")
              : nil
          ) {
            TimeRangePicker(
              start: $focusScheduleStartMinute, end: $focusScheduleEndMinute,
              rule: .allowsOvernight)
          }
          CardDivider()
          LabeledToggle(
            String(
              localized: "Auto resume in scheduled hours", comment: "General settings row title"),
            isOn: $focusScheduleAutoResume)
        }
        .disabled(!focusScheduleEnabled)
        ForEach(scheduleIssues, id: \.self) { issue in
          CardDivider()
          ValidationNote(issue.message)
        }
      }

      FocusFilterSection()

      CardSection("Day Progress") {
        LabeledToggle(
          String(localized: "Show day progress", comment: "General settings row title"),
          isOn: $dayProgressEnabled)
        if dayProgressEnabled {
          CardDivider()
          SettingRow(String(localized: "Day window", comment: "General settings row title")) {
            TimeRangePicker(
              start: $dayProgressStartMinute, end: $dayProgressEndMinute, rule: .allowsOvernight)
          }
          CardDivider()
          SettingRow(
            String(localized: "Style", comment: "General settings row title: day progress style")
          ) {
            MenuPicker(
              String(localized: "Style", comment: "General settings row title: day progress style"),
              selection: $dayProgressBarStyle,
              catalog: SettingsCatalog.dayProgressBarStyles)
          }
          CardDivider()
          SettingRow(
            String(localized: "Metric", comment: "General settings row title: day progress metric")
          ) {
            MenuPicker(
              String(
                localized: "Metric", comment: "General settings row title: day progress metric"),
              selection: $dayProgressMetric,
              catalog: SettingsCatalog.dayProgressMetrics)
          }
          CardDivider()
          SettingRow(
            String(
              localized: "Direction", comment: "General settings row title: day progress direction")
          ) {
            MenuPicker(
              String(
                localized: "Direction",
                comment: "General settings row title: day progress direction"),
              selection: $dayProgressFills,
              catalog: SettingsCatalog.dayProgressFillsOptions)
          }
        }
      }

      CardSection("Goals & Analytics") {
        SettingRow(String(localized: "Daily focus goal", comment: "Goals settings row title")) {
          MenuPicker(
            String(localized: "Daily focus goal", comment: "Goals settings row title"),
            selection: $dailyFocusGoalMinutes,
            options: SettingsCatalog.dailyFocusGoalOptions,
            label: { DurationFormat.compact(Double($0 * 60)) })
        }
        CardDivider()
        SettingRow(String(localized: "Daily break goal", comment: "Goals settings row title")) {
          MenuPicker(
            String(localized: "Daily break goal", comment: "Goals settings row title"),
            selection: $dailyBreakGoalCount,
            options: SettingsCatalog.dailyBreakGoalOptions,
            label: {
              String(localized: "\($0) breaks", comment: "Daily break goal option, plural count")
            })
        }
        CardDivider()
        LabeledToggle(
          String(localized: "Weekly review", comment: "Goals settings row title"),
          subtitle: keepsEnoughHistory
            ? String(
              localized: "Last week's figures and one suggestion, in Insights and the menu",
              comment: "Goals settings row subtitle for the weekly review")
            : String(
              localized: "Comparing weeks needs at least 21 days of history. Change it in Advanced.",
              comment: "Goals settings row subtitle when history is kept too briefly for the weekly review"),
          isOn: $weeklyReviewEnabled)
        CardDivider()
        DailyWrapUpRows()
      }
    }
  }
}
