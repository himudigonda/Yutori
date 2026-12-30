import Foundation

extension Reducer {
  mutating func startBreak(kind: BreakKind, focusRemaining: TimeInterval?, plannedDuration: TimeInterval? = nil) {
    switch state.phase {
    case .nudge:
      emit(.hideOverlays)
    case .wellness(let pulse):
      emit(.hideOverlays)
      emit(.telemetry(.wellnessEnded(pulse.kind, completed: false)))
    default:
      break
    }
    if state.hasOpenFocusSession { emit(.telemetry(.focusEnded)) }
    let cyclesBeforeBreak = state.cyclesSinceLongBreak
    countCycle(kind)
    state.owedBreak = nil
    var session = BreakSession(
      kind: kind, planned: plannedDuration ?? timer.duration(of: kind), startedAt: now,
      focusRemainingBeforeBreak: focusRemaining, cyclesBeforeBreak: cyclesBeforeBreak)
    if kind == .long { session.inputsBeforeBreak = clearInputs() }
    state.phase = .onBreak(session)
    emit(.showBreak(kind))
    emit(.breakBegan(kind))
    playSound(.breakStart)
  }

  mutating func playSound(_ cue: SoundCue) {
    let isOnCall = deferral.isActive && deferral.duringCalls && state.context.isCallInProgress
    guard !isOnCall, !isInMeeting else { return }
    emit(.play(cue))
  }

  mutating func countCycle(_ kind: BreakKind) {
    state.cyclesSinceLongBreak = kind == .long ? 0 : state.cyclesSinceLongBreak + 1
  }

  mutating func creditNaturalBreak(lasting duration: TimeInterval, endedAt: Date? = nil) {
    if duration >= timer.longBreakDuration {
      state.cyclesSinceLongBreak = 0
      clearInputs()
      recordNaturalBreak(.long, lasting: duration, endedAt: endedAt)
    } else if duration >= timer.naturalBreakThreshold {
      state.cyclesSinceLongBreak += 1
      recordNaturalBreak(.short, lasting: duration, endedAt: endedAt)
    }
    state.continuousActive = 0
    state.postponesUsed = 0
    state.owedBreak = nil
  }

  mutating func returnFromNaturalBreak(lasting duration: TimeInterval, endedAt: Date? = nil) {
    shiftWellness(by: duration)
    creditNaturalBreak(lasting: duration, endedAt: endedAt)
    emit(.telemetry(.focusStarted))
    beginFocus()
  }

  mutating func recordNaturalBreak(_ kind: BreakKind, lasting duration: TimeInterval, endedAt: Date? = nil) {
    let outcome = BreakOutcome(
      kind: kind, completed: true, rested: duration, planned: timer.duration(of: kind), endedAt: endedAt)
    emit(.telemetry(.naturalBreak(outcome)))
  }

  mutating func completeBreak(_ session: BreakSession, rested: TimeInterval) {
    emit(.hideOverlays)
    playSound(.breakEnd)
    emit(.breakFinished(session.kind))
    finishBreak(session, completed: true, rested: rested)
  }

  mutating func finishBreak(_ session: BreakSession, completed: Bool, rested: TimeInterval) {
    emit(
      .telemetry(
        .breakEnded(BreakOutcome(kind: session.kind, completed: completed, rested: rested, planned: session.planned))))
    emit(.telemetry(.focusStarted))
    state.continuousActive = 0
    state.postponesUsed = 0
    if !timer.resetFocusAfterBreak, let remaining = session.focusRemainingBeforeBreak, remaining >= 1 {
      beginFocus(remaining: remaining)
    } else {
      beginFocus()
    }
    deferRemindersMissedDuringBreak()
  }

  mutating func deferRemindersMissedDuringBreak() {
    guard case .focus(let block) = state.phase else { return }
    let midpoint = block.remaining(at: now) / 2
    for (kind, due) in state.wellnessDue where due.isAtOrBefore(now) {
      state.wellnessDue[kind] = now.addingTimeInterval(min(state.settings.wellness[kind].interval, midpoint))
    }
    for reminder in state.settings.customReminders {
      guard let interval = reminder.interval, let due = state.customDue[reminder.id], due.isAtOrBefore(now)
      else { continue }
      state.customDue[reminder.id] = now.addingTimeInterval(min(interval, midpoint))
    }
  }

  mutating func beginFocus(remaining: TimeInterval? = nil) {
    if remaining == nil { state.postponesUsed = 0 }
    state.phase = .focus(FocusBlock(deadline: now.addingTimeInterval(remaining ?? timer.workDuration), startedAt: now))
  }

  mutating func startBreakOnRequest() {
    let focusRemaining: TimeInterval?
    switch state.phase {
    case .onBreak:
      return
    case .paused(let pause):
      guard pause.reason != .system else { return }
      if case .onBreak = pause.resume {
        resumeFromPause(pause)
        return
      }
      if pause.reason == .schedule { state.scheduleOverride = true }
      state.lastTick = now
      shiftWellness(by: now.timeIntervalSince(pause.since))
      if case .focus(let remaining) = pause.resume { focusRemaining = remaining } else { focusRemaining = nil }
    case .naturalBreak:
      focusRemaining = nil
    case .focus(let block), .nudge(let block):
      focusRemaining = block.remaining(at: now)
    case .wellness(let pulse):
      focusRemaining = pulse.focus.remaining(at: now)
    }
    startBreak(kind: state.nextBreakKind, focusRemaining: focusRemaining, plannedDuration: state.nextBreakDuration)
  }

  mutating func skip() {
    switch state.phase {
    case .onBreak(let session):
      guard state.canSkip(at: now) else { return }
      abandonBreak(session)
    case .nudge:
      guard state.settings.skipPolicy.difficulty != .hardcore else { return }
      let kind = state.nextBreakKind
      let planned = state.nextBreakDuration
      emit(.hideOverlays)
      if kind == .short { countCycle(kind) }
      state.owedBreak = nil
      let skipped = BreakSession(kind: kind, planned: planned, startedAt: now)
      finishBreak(skipped, completed: false, rested: 0)
    default:
      return
    }
  }

  mutating func emergencyExit() {
    guard case .onBreak(let session) = state.phase, state.settings.skipPolicy.difficulty == .hardcore else { return }
    abandonBreak(session)
  }

  private mutating func abandonBreak(_ session: BreakSession) {
    emit(.hideOverlays)
    emit(.breakFinished(session.kind))
    if session.kind == .long {
      state.cyclesSinceLongBreak = session.cyclesBeforeBreak
      restoreInputs(from: session)
    }
    finishBreak(session, completed: false, rested: session.elapsed(at: now))
  }

  mutating func snooze(_ duration: TimeInterval) {
    guard case .nudge(let block) = state.phase, duration > 0, state.canPostpone(at: now) else { return }
    emit(.hideOverlays)
    let base = block.deadline.clamped(notBefore: now)
    state.phase = .focus(
      FocusBlock(
        deadline: base.addingTimeInterval(min(duration, Settings.maximumDuration)), startedAt: block.startedAt,
        deadlineBeforeMeeting: block.deadlineBeforeMeeting)
    )
    state.postponesUsed += 1
  }

  mutating func postpone(_ duration: TimeInterval) {
    guard duration.isFinite, duration > 0, state.canPostpone(at: now) else { return }
    let deadline = now.addingTimeInterval(min(duration, Settings.maximumDuration))
    switch state.phase {
    case .nudge(let block):
      emit(.hideOverlays)
      state.phase = .focus(
        FocusBlock(deadline: deadline, startedAt: block.startedAt, deadlineBeforeMeeting: block.deadlineBeforeMeeting))
    case .onBreak(let session):
      emit(.hideOverlays)
      emit(.breakFinished(session.kind))
      emit(
        .telemetry(
          .breakEnded(
            BreakOutcome(
              kind: session.kind, completed: false, rested: session.elapsed(at: now), planned: session.planned,
              postponed: true))))
      emit(.telemetry(.focusStarted))
      state.cyclesSinceLongBreak = session.cyclesBeforeBreak
      restoreInputs(from: session)
      if session.kind != state.nextBreakKind || session.plannedAtStart != timer.duration(of: session.kind) {
        state.owedBreak = OwedBreak(kind: session.kind, duration: session.plannedAtStart)
      }
      state.phase = .focus(FocusBlock(deadline: deadline, startedAt: now))
      deferRemindersMissedDuringBreak()
    default:
      return
    }
    state.postponesUsed += 1
  }

  mutating func extendBreak(by seconds: TimeInterval) {
    guard case .onBreak(var session) = state.phase, seconds > 0 else { return }
    session.planned = min(session.planned + seconds, Settings.maximumDuration)
    state.phase = .onBreak(session)
  }
}
