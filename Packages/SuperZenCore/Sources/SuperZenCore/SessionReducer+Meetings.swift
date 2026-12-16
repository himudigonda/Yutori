import Foundation

extension SessionState {
  static let meetingBuffer: TimeInterval = 60
  static let shortestFocusBeforeMeeting: TimeInterval = 300
  static let idleLimitInMeetingCall: TimeInterval = 4 * 3600

  public func meetingInProgress(at now: Date) -> Meeting? {
    guard settings.calendar.enabled, settings.calendar.holdDuring else { return nil }
    return context.meetings.first { $0.contains(now) }
  }

  public func meetingHoldingBreaks(at now: Date) -> Meeting? {
    guard settings.calendar.enabled, settings.calendar.holdDuring else { return nil }
    let breakEnd = now.addingTimeInterval(nextBreakDuration)
    return context.meetings.first { $0.start < breakEnd && now < $0.end }
  }

  func meetingBringingBreakForward(_ block: FocusBlock, at now: Date) -> (meeting: Meeting, breakAt: Date)? {
    guard settings.calendar.enabled, settings.calendar.breakBefore, postponesUsed == 0,
      block.contextDeferralStartedAt == nil, let startedAt = block.startedAt,
      !context.meetings.contains(where: { $0.contains(now) }),
      let meeting = context.meetings.first(where: { now < $0.start }), block.deadline < meeting.end
    else { return nil }
    let latest = meeting.start.addingTimeInterval(-nextBreakDuration)
    let breakAt = latest.addingTimeInterval(-Self.meetingBuffer)
      .clamped(notBefore: now.addingTimeInterval(settings.timer.nudgeLeadTime))
    guard breakAt < block.deadline, breakAt.isAtOrBefore(latest),
      breakAt.timeIntervalSince(startedAt) >= Self.shortestFocusBeforeMeeting
    else { return nil }
    return (meeting, breakAt)
  }

  func breakDeadline(of block: FocusBlock, at now: Date) -> Date {
    if let meeting = meetingHoldingBreaks(at: now) { return block.deadline.clamped(notBefore: meeting.end) }
    return meetingBringingBreakForward(block, at: now)?.breakAt ?? block.deadline
  }

  private func meetingRightAfter(_ block: FocusBlock, at now: Date) -> Meeting? {
    guard settings.calendar.enabled, settings.calendar.breakBefore else { return nil }
    let breakEnd = block.deadline.addingTimeInterval(nextBreakDuration)
    return context.meetings.first { now < $0.start && abs($0.start.timeIntervalSince(breakEnd)) <= Self.meetingBuffer }
  }

  func breakTimingReason(at now: Date) -> BreakTimingReason? {
    let block: FocusBlock
    switch phase {
    case .focus(let current), .nudge(let current): block = current
    case .wellness(let pulse): block = pulse.focus
    case .naturalBreak, .onBreak, .paused: return nil
    }
    if let meeting = meetingHoldingBreaks(at: now) {
      return block.deadline < meeting.end ? .afterMeeting(at: meeting.end) : nil
    }
    if case .nudge = phase { return meetingRightAfter(block, at: now).map { .beforeMeeting(at: $0.start) } }
    return meetingBringingBreakForward(block, at: now).map { .beforeMeeting(at: $0.meeting.start) }
  }
}

extension Reducer {
  var isHeldByMeeting: Bool { state.meetingHoldingBreaks(at: now) != nil }
  var isInMeeting: Bool { state.meetingInProgress(at: now) != nil }

  func broughtForward(_ block: FocusBlock) -> FocusBlock {
    guard case .focus = state.phase, let moved = state.meetingBringingBreakForward(block, at: now) else { return block }
    var earlier = block
    earlier.deadline = moved.breakAt
    earlier.deadlineBeforeMeeting = block.deadlineBeforeMeeting ?? block.deadline
    return earlier
  }

  func focusLeftBeforeMeetingBreak(_ block: FocusBlock) -> TimeInterval? {
    guard let original = block.deadlineBeforeMeeting else { return nil }
    return max(0, original.timeIntervalSince(now))
  }
}
