import Foundation

extension Reducer {
  static let plannedBreakGrace: TimeInterval = 300

  mutating func firePlannedBreaks() {
    guard !state.settings.plannedBreaks.isEmpty else { return }
    let weekday = calendar.component(.weekday, from: now)
    for item in state.settings.plannedBreaks where item.weekdays.contains(weekday) {
      guard let due = dueMoment(of: item), now.isAtOrAfter(due), !firedToday(item) else { continue }
      let waitingSince = state.plannedBreaksHeld[item.id].map { $0.clamped(notBefore: due) } ?? due
      guard now.timeIntervalSince(waitingSince) <= Self.plannedBreakGrace, !state.phase.isAway, !state.isPaused else {
        settlePlannedBreak(item)
        continue
      }
      if isHeldByMeeting || (shouldDeferNow && now.timeIntervalSince(due) < deferral.cap) {
        state.plannedBreaksHeld[item.id] = now
        continue
      }
      guard let remaining = focusRemainingForPlannedBreak() else { continue }
      settlePlannedBreak(item)
      startBreak(kind: .long, focusRemaining: remaining, plannedDuration: item.duration)
      return
    }
  }

  mutating func settlePlannedBreak(_ item: PlannedBreak) {
    state.plannedBreaksFired[item.id] = now
    state.plannedBreaksHeld[item.id] = nil
  }

  func dueMoment(of item: PlannedBreak) -> Date? {
    moment(atMinute: item.minuteOfDay, ofDayContaining: now)
  }

  func moment(atMinute minute: Int, ofDayContaining day: Date) -> Date? {
    calendar.date(
      bySettingHour: minute / 60, minute: minute % 60, second: 0, of: day,
      matchingPolicy: .nextTime, repeatedTimePolicy: .first, direction: .forward)
  }

  func firedToday(_ item: PlannedBreak) -> Bool {
    guard let fired = state.plannedBreaksFired[item.id] else { return false }
    return calendar.isDate(fired, inSameDayAs: now)
  }

  func focusRemainingForPlannedBreak() -> TimeInterval? {
    switch state.phase {
    case .focus(let block), .nudge(let block): return block.remaining(at: now)
    case .wellness(let pulse): return pulse.focus.remaining(at: now)
    case .naturalBreak, .onBreak, .paused: return nil
    }
  }

  mutating func markPlannedBreaksAlreadyDue(previous: [PlannedBreak]) {
    let weekday = calendar.component(.weekday, from: now)
    for item in state.settings.plannedBreaks where item.weekdays.contains(weekday) && !previous.contains(item) {
      guard let due = dueMoment(of: item), now.isAtOrAfter(due), !firedToday(item) else { continue }
      state.plannedBreaksFired[item.id] = now
    }
  }
}
