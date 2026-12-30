import Foundation

public enum LegacyKey: String, CaseIterable, Sendable {
  case workDuration
  case breakDuration
  case longBreakDuration
  case longBreakEvery
  case typingDeferralCap
  case difficulty
  case nudgeLeadTime
  case dontShowWhileTyping
  case postureEnabled
  case postureFrequency
  case blinkEnabled
  case blinkFrequency
  case waterEnabled
  case waterFrequency
  case affirmationEnabled
  case affirmationFrequency
  case focusIdleThreshold
  case naturalBreakMinimum
  case focusScheduleEnabled
  case focusScheduleStartMinute
  case focusScheduleEndMinute
  case focusScheduleWeekdays
  case focusScheduleAutoResume
  case quietHoursEnabled
  case quietHoursStartMinute
  case quietHoursEndMinute
  case forceResetFocusAfterBreak
  case balancedSkipLockRatio
  case wellnessDurationMultiplier
  case maxPostpones
  case snoozeDuration
  case deferralApps
  case deferralCap
  case deferralDuringCalls
  case deferralDuringFullscreen
  case plannedBreaks
  case customReminders
  case guidedBreaksEnabled
  case guidedBreakStyle
  case guidedBreaksSeatedOnly
  case guidedExercisesOff
  case guidedExerciseOrder
  case guidedCustomExercises
  case calendarEnabled
  case calendarHoldBreaks
  case calendarBreakBefore
  case calendarEveryBusyEvent
  case calendarExcluded
  case workloadLongBreaks
  case workloadLimit
}

public enum LegacySettingsMigration {
  public static func migrate(_ lookup: @escaping (String) -> Any?) -> Settings {
    read(lookup).validated()
  }

  public static func read(_ lookup: @escaping (String) -> Any?) -> Settings {
    let reader = Reader(lookup: lookup)
    var settings = Settings()

    reader.double(.workDuration).map { settings.timer.workDuration = $0 }
    reader.double(.breakDuration).map { settings.timer.shortBreakDuration = $0 }
    reader.double(.longBreakDuration).map { settings.timer.longBreakDuration = $0 }
    reader.int(.longBreakEvery).map { settings.timer.longBreakEvery = $0 }
    reader.double(.typingDeferralCap).map { settings.timer.typingDeferralCap = $0 }
    reader.double(.nudgeLeadTime).map { settings.timer.nudgeLeadTime = $0 }
    reader.bool(.dontShowWhileTyping).map { settings.timer.deferWhileTyping = $0 }
    reader.double(.focusIdleThreshold).map { settings.timer.idleThreshold = $0 }
    reader.double(.naturalBreakMinimum).map { settings.timer.naturalBreakMinimum = $0 }
    reader.bool(.forceResetFocusAfterBreak).map { settings.timer.resetFocusAfterBreak = $0 }
    reader.int(.maxPostpones).map { settings.timer.maxPostpones = $0 }
    reader.double(.snoozeDuration).map { settings.timer.snoozeDuration = $0 }
    reader.string(.deferralApps).map { settings.deferral.apps = DeferralSettings.apps(fromCSV: $0) }
    reader.double(.deferralCap).map { settings.deferral.cap = $0 }
    reader.bool(.deferralDuringCalls).map { settings.deferral.duringCalls = $0 }
    reader.bool(.deferralDuringFullscreen).map { settings.deferral.duringFullscreen = $0 }
    reader.string(.plannedBreaks).map { settings.plannedBreaks = PlannedBreak.list(fromJSON: $0) }
    reader.string(.customReminders).map { settings.customReminders = CustomReminder.list(fromJSON: $0) }
    reader.bool(.guidedBreaksEnabled).map { settings.guide.enabled = $0 }
    reader.string(.guidedBreakStyle).flatMap(GuideStyle.init(rawValue:)).map { settings.guide.style = $0 }
    reader.bool(.guidedBreaksSeatedOnly).map { settings.guide.seatedOnly = $0 }
    reader.string(.guidedExercisesOff).map { settings.guide.off = Set(GuideSettings.ids(fromCSV: $0)) }
    reader.string(.guidedExerciseOrder).map { settings.guide.order = GuideSettings.ids(fromCSV: $0) }
    reader.string(.guidedCustomExercises).map { settings.guide.custom = CustomExercise.list(fromJSON: $0) }
    reader.bool(.calendarEnabled).map { settings.calendar.enabled = $0 }
    reader.bool(.calendarHoldBreaks).map { settings.calendar.holdDuring = $0 }
    reader.bool(.calendarBreakBefore).map { settings.calendar.breakBefore = $0 }
    reader.bool(.calendarEveryBusyEvent).map { settings.calendar.everyBusyEvent = $0 }
    reader.bool(.workloadLongBreaks).map { settings.workload.enabled = $0 }
    reader.int(.workloadLimit).map { settings.workload.limit = $0 }
    reader.string(.calendarExcluded).map {
      settings.calendar.excludedCalendars = CalendarSettings.identifiers(fromCSV: $0)
    }

    reader.string(.difficulty).flatMap(BreakDifficulty.init(rawValue:)).map {
      settings.skipPolicy.difficulty = $0
    }
    reader.double(.balancedSkipLockRatio).map { settings.skipPolicy.balancedLockRatio = $0 }

    let reminderKeys: [(WellnessKind, LegacyKey, LegacyKey)] = [
      (.posture, .postureEnabled, .postureFrequency),
      (.blink, .blinkEnabled, .blinkFrequency),
      (.water, .waterEnabled, .waterFrequency),
      (.affirmation, .affirmationEnabled, .affirmationFrequency),
    ]
    for (kind, enabledKey, intervalKey) in reminderKeys {
      reader.bool(enabledKey).map { settings.wellness[kind].enabled = $0 }
      reader.double(intervalKey).map { settings.wellness[kind].interval = $0 }
    }
    reader.double(.wellnessDurationMultiplier).map { settings.wellness.durationMultiplier = $0 }

    reader.bool(.focusScheduleEnabled).map { settings.schedule.enabled = $0 }
    settings.schedule.window = TimeWindow(
      startMinute: reader.int(.focusScheduleStartMinute) ?? settings.schedule.window.startMinute,
      endMinute: reader.int(.focusScheduleEndMinute) ?? settings.schedule.window.endMinute)
    reader.string(.focusScheduleWeekdays).map { settings.schedule.weekdays = SchedulePolicy.weekdaySet(from: $0) }
    reader.bool(.focusScheduleAutoResume).map { settings.schedule.autoResume = $0 }

    reader.bool(.quietHoursEnabled).map { settings.quietHours.enabled = $0 }
    settings.quietHours.window = TimeWindow(
      startMinute: reader.int(.quietHoursStartMinute) ?? settings.quietHours.window.startMinute,
      endMinute: reader.int(.quietHoursEndMinute) ?? settings.quietHours.window.endMinute)

    return settings
  }

  private struct Reader {
    let lookup: (String) -> Any?

    func double(_ key: LegacyKey) -> Double? {
      switch lookup(key.rawValue) {
      case let value as Double: return value
      case let value as Int: return Double(value)
      case let value as String: return Double(value)
      default: return nil
      }
    }

    func int(_ key: LegacyKey) -> Int? {
      switch lookup(key.rawValue) {
      case let value as Int: return value
      case let value as Double: return Int(exactly: value.rounded(.towardZero))
      case let value as String: return Int(value)
      default: return nil
      }
    }

    func bool(_ key: LegacyKey) -> Bool? {
      switch lookup(key.rawValue) {
      case let value as Bool: return value
      case let value as Int: return value != 0
      case let value as String: return Bool(value)
      default: return nil
      }
    }

    func string(_ key: LegacyKey) -> String? {
      lookup(key.rawValue) as? String
    }
  }
}
