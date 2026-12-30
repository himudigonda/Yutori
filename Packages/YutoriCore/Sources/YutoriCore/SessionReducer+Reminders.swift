import Foundation

extension Reducer {
  static let timedReminderGrace: TimeInterval = 4 * 3600

  mutating func fireTimedReminderIfDue(_ block: FocusBlock, _ activity: ActivitySample) -> Bool {
    for reminder in state.settings.customReminders where reminder.isEnabled {
      guard let due = pendingMoment(of: reminder), canInterrupt(for: due, activity) else { continue }
      state.customFired[reminder.id] = now
      show(reminder, over: block)
      return true
    }
    return false
  }

  mutating func fireRepeatingReminderIfDue(_ block: FocusBlock, _ activity: ActivitySample, quiet: Bool) {
    for reminder in state.settings.customReminders where reminder.isEnabled {
      guard let interval = reminder.interval, let due = state.customDue[reminder.id] else { continue }
      if quiet {
        state.customDue[reminder.id] = due.clamped(notBefore: now.addingTimeInterval(interval))
        continue
      }
      guard now.isAtOrAfter(due), canInterrupt(for: due, activity) else { continue }
      state.customDue[reminder.id] = nextMoment(after: due, every: interval)
      show(reminder, over: block)
      return
    }
  }

  func canInterrupt(for due: Date, _ activity: ActivitySample) -> Bool {
    guard activity.secondsSinceInput < timer.idleThreshold else { return false }
    return !state.isTyping || now.timeIntervalSince(due) >= timer.typingDeferralCap
  }

  func nextMoment(after due: Date, every interval: TimeInterval) -> Date {
    let missed = (now.timeIntervalSince(due) / interval).rounded(.down) + 1
    return due.addingTimeInterval(missed * interval)
  }

  private mutating func show(_ reminder: CustomReminder, over block: FocusBlock) {
    let duration = state.settings.wellness.displayDuration(of: reminder)
    state.phase = .wellness(
      WellnessPulse(kind: .custom, endsAt: now.addingTimeInterval(duration), focus: block, custom: reminder))
    emit(.showReminder(reminder, duration: duration))
    playSound(.nudge)
  }

  func pendingMoment(of reminder: CustomReminder) -> Date? {
    guard case .at(let minute, let weekdays) = reminder.timing else { return nil }
    let yesterday = calendar.date(byAdding: .day, value: -1, to: now)
    let latest = [now, yesterday].compactMap { $0 }
      .compactMap { moment(atMinute: minute, ofDayContaining: $0) }
      .first { $0.isAtOrBefore(now) }
    guard let due = latest, weekdays.contains(calendar.component(.weekday, from: due)),
      now.timeIntervalSince(due) < Self.timedReminderGrace
    else { return nil }
    if let fired = state.customFired[reminder.id], fired.isAtOrAfter(due) { return nil }
    return due
  }

  mutating func syncCustomReminders(previous: [CustomReminder]?) {
    let reminders = state.settings.customReminders
    let ids = Set(reminders.map(\.id))
    state.customDue = state.customDue.filter { ids.contains($0.key) }
    state.customFired = state.customFired.filter { ids.contains($0.key) }
    for reminder in reminders {
      let before = previous?.first { $0.id == reminder.id }
      let isSameSchedule = before?.timing == reminder.timing && before?.isEnabled == reminder.isEnabled
      guard reminder.isEnabled, let interval = reminder.interval else {
        state.customDue[reminder.id] = nil
        if reminder.isEnabled, previous != nil, !isSameSchedule, pendingMoment(of: reminder) != nil {
          state.customFired[reminder.id] = now
        }
        continue
      }
      if !isSameSchedule || state.customDue[reminder.id] == nil {
        state.customDue[reminder.id] = now.addingTimeInterval(interval)
      }
    }
  }

  mutating func restoreCustomReminders(_ snapshot: SessionSnapshot, isContinuous: Bool) {
    for reminder in state.settings.customReminders {
      state.customFired[reminder.id] = snapshot.customFired?[reminder.id]
      guard isContinuous, let interval = reminder.interval, state.customDue[reminder.id] != nil,
        let due = snapshot.customDue?[reminder.id]
      else { continue }
      state.customDue[reminder.id] = due.clamped(notAfter: now.addingTimeInterval(interval))
    }
  }
}
