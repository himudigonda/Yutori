import Foundation
import SuperZenCore

enum SettingLimits {
  static func allow(_ value: Any, for key: String) -> Bool {
    if let range = ranges[key] { return (value as? NSNumber).map { range.contains($0.doubleValue) } ?? false }
    if let choices = choices[key] { return (value as? String).map(choices.contains) ?? false }
    return true
  }

  static let ranges: [String: ClosedRange<Double>] = {
    let duration = Settings.minimumDuration...Settings.maximumDuration
    let optionalDuration = 0...Settings.maximumDuration
    let minuteOfDay = 0...Double(TimeWindow.minutesPerDay - 1)
    return [
      SettingKey.workDuration: duration,
      SettingKey.breakDuration: duration,
      SettingKey.longBreakDuration: duration,
      SettingKey.snoozeDuration: duration,
      SettingKey.focusIdleThreshold: duration,
      SettingKey.reminderDuration: duration,
      SettingKey.postureFrequency: duration,
      SettingKey.blinkFrequency: duration,
      SettingKey.waterFrequency: duration,
      SettingKey.affirmationFrequency: duration,
      SettingKey.nudgeLeadTime: optionalDuration,
      SettingKey.typingDeferralCap: optionalDuration,
      SettingKey.naturalBreakMinimum: optionalDuration,
      SettingKey.deferralCap: optionalDuration,
      SettingKey.longBreakEvery: span(SettingsCatalog.longBreakEveryOptions),
      SettingKey.workloadLimit: span(WorkloadSettings.limits),
      SettingKey.maxPostpones: span(SettingsCatalog.maxPostponesOptions),
      SettingKey.dailyFocusGoalMinutes: 1...Double(TimeWindow.minutesPerDay),
      SettingKey.dailyBreakGoalCount: 1...100,
      SettingKey.dataRetentionDays: 1...3650,
      SettingKey.soundVolume: 0...1,
      SettingKey.balancedSkipLockRatio: SettingsCatalog.balancedSkipLockRatioClamp,
      SettingKey.wellnessDurationMultiplier: SettingsCatalog.wellnessDurationMultiplierClamp,
      SettingKey.focusScheduleStartMinute: minuteOfDay,
      SettingKey.focusScheduleEndMinute: minuteOfDay,
      SettingKey.dayProgressStartMinute: minuteOfDay,
      SettingKey.dayProgressEndMinute: minuteOfDay,
      SettingKey.quietHoursStartMinute: minuteOfDay,
      SettingKey.quietHoursEndMinute: minuteOfDay,
      SettingKey.dailyWrapUpMinute: minuteOfDay,
    ]
  }()

  static let choices: [String: [String]] = [
    SettingKey.difficulty: BreakDifficulty.allCases.map(\.rawValue),
    SettingKey.menuBarDisplay: SettingsCatalog.menuBarDisplayOptions,
    SettingKey.timerStyle: SettingsCatalog.timerStyleOptions,
    SettingKey.breakBackground: SettingsCatalog.breakBackgroundOptions,
    SettingKey.breakPresentation: SettingsCatalog.breakPresentationOptions,
    SettingKey.alertPosition: SettingsCatalog.alertPositionOptions,
    SettingKey.uiAccentPalette: SettingsCatalog.accentPalettes,
    SettingKey.uiContrastProfile: SettingsCatalog.contrastProfiles,
    SettingKey.dayProgressBarStyle: SettingsCatalog.dayProgressBarStyles.map(\.1),
    SettingKey.dayProgressMetric: SettingsCatalog.dayProgressMetrics.map(\.1),
    SettingKey.soundBreakStart: SoundManager.availableSounds,
    SettingKey.soundBreakEnd: SoundManager.availableSounds,
    SettingKey.soundNudge: SoundManager.availableSounds,
    SettingKey.soundGuideStep: SoundManager.availableSounds,
    SettingKey.guidedBreakStyle: GuideStyle.allCases.map(\.rawValue),
  ]

  private static func span(_ options: [Int]) -> ClosedRange<Double> {
    Double(options.min() ?? 0)...Double(options.max() ?? 0)
  }
}
