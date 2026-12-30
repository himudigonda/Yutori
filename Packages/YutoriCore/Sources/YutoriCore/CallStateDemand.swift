import Foundation

extension SessionEngine {
  public static let callProbeHorizon: TimeInterval = 30

  public func needsCallState(
    _ state: SessionState, meetings: [Meeting], activity: ActivitySample, at now: Date
  ) -> Bool {
    switch state.phase {
    case .onBreak, .nudge, .wellness: return true
    case .naturalBreak, .paused: return false
    case .focus(let block):
      let timer = state.settings.timer
      var upcoming = state
      upcoming.context.meetings = meetings
      let untilBreak = min(block.remaining(at: now), upcoming.remaining(at: now))
      let soon = Reducer(state: upcoming, now: now.addingTimeInterval(Self.callProbeHorizon), calendar: calendar)
      return block.contextDeferralStartedAt != nil
        || untilBreak <= timer.nudgeLeadTime + Self.callProbeHorizon
        || activity.secondsSinceInput >= timer.naturalBreakThreshold - Self.callProbeHorizon
        || soon.hasDueReminderOrPlannedBreak
    }
  }
}

extension Reducer {
  var hasDueReminderOrPlannedBreak: Bool {
    let repeating = Array(state.wellnessDue.values) + Array(state.customDue.values)
    if repeating.contains(where: { now.isAtOrAfter($0) }) { return true }
    if state.settings.customReminders.contains(where: { $0.isEnabled && pendingMoment(of: $0) != nil }) { return true }
    let weekday = calendar.component(.weekday, from: now)
    return state.settings.plannedBreaks.contains { item in
      guard item.weekdays.contains(weekday), let due = dueMoment(of: item) else { return false }
      return now.isAtOrAfter(due) && !firedToday(item)
    }
  }
}
