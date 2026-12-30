import Foundation

enum SettingsSections {
  static let exemptKeys: Set<String> = [
    SettingKey.hasCompletedOnboarding,
    SettingKey.launchAtLogin,
    SettingKey.wellnessCadenceVersion,
    SettingKey.automaticUpdateChecks,
    SettingKey.onboardingStep,
    SettingKey.calendarOfferDismissed,
    SettingKey.activeFocusFilter,
    SettingKey.breakShortcutPending,
    SettingKey.reviewSeenWeek, SettingKey.reviewAnsweredWeek, SettingKey.reviewUndo,
    SettingKey.dailyWrapUpDeliveredDay,
  ]

  static func keys(for section: PreferencesSection) -> [String] {
    switch section {
    case .general:
      return [
        SettingKey.menuBarDisplay, SettingKey.timerStyle,
        SettingKey.focusScheduleEnabled, SettingKey.focusScheduleStartMinute,
        SettingKey.focusScheduleEndMinute, SettingKey.focusScheduleWeekdays,
        SettingKey.focusScheduleAutoResume, SettingKey.focusFiltersEnabled,
        SettingKey.dayProgressEnabled, SettingKey.dayProgressStartMinute,
        SettingKey.dayProgressEndMinute, SettingKey.dayProgressBarStyle,
        SettingKey.dayProgressMetric, SettingKey.dayProgressFills,
        SettingKey.dailyFocusGoalMinutes, SettingKey.dailyBreakGoalCount,
        SettingKey.weeklyReviewEnabled, SettingKey.dailyWrapUpEnabled, SettingKey.dailyWrapUpMinute,
      ]
    case .breakSchedule:
      return [
        SettingKey.workDuration, SettingKey.breakDuration, SettingKey.nudgeLeadTime,
        SettingKey.longBreakDuration, SettingKey.longBreakEvery, SettingKey.difficulty,
        SettingKey.workloadLongBreaks, SettingKey.workloadLimit,
        SettingKey.dontShowWhileTyping, SettingKey.typingDeferralCap,
        SettingKey.naturalBreakMinimum, SettingKey.forceResetFocusAfterBreak, SettingKey.plannedBreaks,
        SettingKey.maxPostpones,
        SettingKey.snoozeDuration,
        SettingKey.deferralApps, SettingKey.deferralCap, SettingKey.deferralDuringCalls,
        SettingKey.deferralDuringFullscreen,
        SettingKey.guidedBreaksEnabled, SettingKey.guidedBreakStyle, SettingKey.guidedBreaksSeatedOnly,
        SettingKey.guidedExercisesOff, SettingKey.guidedExerciseOrder, SettingKey.guidedCustomExercises,
        SettingKey.calendarEnabled, SettingKey.calendarHoldBreaks, SettingKey.calendarBreakBefore,
        SettingKey.calendarEveryBusyEvent, SettingKey.calendarExcluded,
        SettingKey.breakShortcutStart, SettingKey.breakShortcutEnd, SettingKey.breakShortcutLongOnly,
      ]
    case .wellnessReminders:
      return [
        SettingKey.postureEnabled, SettingKey.postureFrequency,
        SettingKey.blinkEnabled, SettingKey.blinkFrequency,
        SettingKey.waterEnabled, SettingKey.waterFrequency,
        SettingKey.affirmationEnabled, SettingKey.affirmationFrequency,
        SettingKey.dimScreenWellness, SettingKey.focusIdleThreshold,
        SettingKey.wellnessDurationMultiplier,
        SettingKey.quietHoursEnabled, SettingKey.quietHoursStartMinute,
        SettingKey.quietHoursEndMinute, SettingKey.customAffirmations, SettingKey.customReminders,
      ]
    case .appearance:
      return [
        SettingKey.breakBackground, SettingKey.blurBackground, SettingKey.customImagePath,
        SettingKey.alertPosition, SettingKey.reminderEnabled, SettingKey.reminderDuration,
        SettingKey.uiAccentPalette, SettingKey.uiContrastProfile, SettingKey.breakTipsEnabled,
        SettingKey.breakPresentation, SettingKey.breakMessage,
      ]
    case .soundEffects:
      return [
        SettingKey.soundVolume, SettingKey.soundBreakStart, SettingKey.soundBreakEnd,
        SettingKey.soundNudge, SettingKey.soundGuideStep,
      ]
    case .keyboardShortcuts:
      return [SettingKey.shortcutStartBreak, SettingKey.shortcutTogglePause, SettingKey.shortcutSkipBreak]
    case .advanced:
      return [
        SettingKey.balancedSkipLockRatio, SettingKey.dataRetentionEnabled,
        SettingKey.dataRetentionDays, SettingKey.appUsageTrackingEnabled,
      ]
    case .about, .insights:
      return []
    }
  }

  static func reset(_ section: PreferencesSection, in defaults: UserDefaults = .standard) {
    for key in keys(for: section) where !exemptKeys.contains(key) {
      defaults.removeObject(forKey: key)
    }
  }
}

extension PreferencesSection {
  var settingKeys: [String] { SettingsSections.keys(for: self) }
}
