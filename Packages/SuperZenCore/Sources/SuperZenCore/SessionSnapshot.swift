import Foundation

public struct SessionSnapshot: Codable, Equatable, Sendable {
  public static let currentVersion = 1
  public static let continuityWindow: TimeInterval = 300

  public var version: Int
  public var savedAt: Date
  public var workDuration: TimeInterval
  public var phase: Phase
  public var cyclesSinceLongBreak: Int
  public var postponesUsed: Int
  public var continuousActive: TimeInterval
  public var scheduleOverride: Bool
  public var owedBreak: OwedBreak?
  public var wellnessDue: [WellnessKind: Date]
  public var plannedBreaksFired: [String: Date]
  public var plannedBreaksHeld: [String: Date]
  public var customDue: [String: Date]?
  public var customFired: [String: Date]?
  public var focusFilterOverride: Bool?
  public var inputsSinceLongBreak: Int?

  public init(of state: SessionState, at now: Date) {
    version = Self.currentVersion
    savedAt = now
    workDuration = state.settings.timer.workDuration
    phase = state.phase
    cyclesSinceLongBreak = state.cyclesSinceLongBreak
    postponesUsed = state.postponesUsed
    continuousActive = state.continuousActive
    scheduleOverride = state.scheduleOverride
    owedBreak = state.owedBreak
    wellnessDue = state.wellnessDue
    plannedBreaksFired = state.plannedBreaksFired
    plannedBreaksHeld = state.plannedBreaksHeld
    customDue = state.customDue
    customFired = state.customFired
    focusFilterOverride = state.focusFilterOverride
    inputsSinceLongBreak = state.inputsSinceLongBreak
  }

  public static func decode(_ data: Data) -> SessionSnapshot? {
    guard let snapshot = try? JSONDecoder().decode(SessionSnapshot.self, from: data),
      snapshot.version == currentVersion
    else { return nil }
    return snapshot
  }

  public func covers(_ current: Phase) -> Bool {
    guard case .nudge(let saved) = phase, case .nudge(let block) = current else { return phase == current }
    return saved.startedAt == block.startedAt
  }

  public func encoded() throws -> Data {
    try JSONEncoder().encode(self)
  }
}

extension SessionEngine {
  public func start(settings: Settings, restoring snapshot: SessionSnapshot?, at now: Date) -> Transition {
    let fresh = start(settings: settings, at: now)
    guard let snapshot, snapshot.savedAt.isAtOrBefore(now) else { return fresh }
    var reducer = Reducer(state: fresh.state, now: now, calendar: calendar)
    reducer.restore(snapshot)
    return reducer.transition
  }
}

extension Reducer {
  mutating func restore(_ snapshot: SessionSnapshot) {
    state.plannedBreaksFired = snapshot.plannedBreaksFired.filter { calendar.isDate($0.value, inSameDayAs: now) }
    state.plannedBreaksHeld = snapshot.plannedBreaksHeld

    let isContinuous =
      now.timeIntervalSince(snapshot.savedAt) <= SessionSnapshot.continuityWindow
      && snapshot.workDuration == timer.workDuration
    if isContinuous {
      state.cyclesSinceLongBreak = max(0, snapshot.cyclesSinceLongBreak)
      state.postponesUsed = max(0, snapshot.postponesUsed)
      state.continuousActive = max(0, snapshot.continuousActive)
      state.scheduleOverride = snapshot.scheduleOverride
      state.focusFilterOverride = snapshot.focusFilterOverride ?? false
      state.inputsSinceLongBreak = max(0, snapshot.inputsSinceLongBreak ?? 0)
      state.owedBreak = snapshot.owedBreak
      for (kind, due) in snapshot.wellnessDue where state.wellnessDue[kind] != nil {
        state.wellnessDue[kind] = due.clamped(notAfter: now.addingTimeInterval(state.settings.wellness[kind].interval))
      }
    }

    restoreCustomReminders(snapshot, isContinuous: isContinuous)

    if case .paused(let pause) = snapshot.phase, pause.reason == .user, restoreUserPause(pause) { return }
    if isContinuous { restorePhase(snapshot.phase, savedAt: snapshot.savedAt) }
    guard state.hasOpenFocusSession else { return }
    emit(.telemetry(.focusStarted))
  }

  private mutating func restoreUserPause(_ pause: Pause) -> Bool {
    if let until = pause.until {
      guard now < until, until.timeIntervalSince(now) <= Settings.maximumPauseDuration else { return false }
    } else if !calendar.isDate(pause.since, inSameDayAs: now) {
      return false
    }
    var restored = pause
    if case .onBreak = pause.resume { restored.resume = .focus(remaining: timer.workDuration) }
    state.phase = .paused(restored)
    return true
  }

  private mutating func restorePhase(_ phase: Phase, savedAt: Date) {
    switch phase {
    case .focus(let block), .nudge(let block):
      resumeFocus(until: block.deadline, startedAt: block.startedAt, typingHeld: block.typingHeld)
    case .wellness(let pulse):
      resumeFocus(until: pulse.focus.deadline, startedAt: pulse.focus.startedAt)
    case .paused(let pause):
      guard pause.reason == .system || pause.reason == .focusFilter, case .focus(let remaining) = pause.resume else {
        return
      }
      resumeFocus(until: now.addingTimeInterval(remaining), startedAt: now)
    case .onBreak(let session):
      guard now < session.deadline, session.remaining(at: now) <= Settings.maximumDuration else { return }
      state.phase = .onBreak(session.leavingOut(from: savedAt, to: now))
      emit(.showBreak(session.kind))
    case .naturalBreak:
      return
    }
  }

  private mutating func resumeFocus(until deadline: Date, startedAt: Date?, typingHeld: TimeInterval = 0) {
    let latest = now.addingTimeInterval(Settings.maximumDuration)
    state.phase = .focus(
      FocusBlock(
        deadline: deadline.clamped(notAfter: latest), startedAt: startedAt, typingHeld: max(0, typingHeld)))
  }
}
