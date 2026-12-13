import Foundation

public struct SessionState: Equatable, Sendable {
  public internal(set) var settings: Settings
  public internal(set) var phase: Phase
  public internal(set) var cyclesSinceLongBreak: Int = 0
  public internal(set) var wellnessDue: [WellnessKind: Date] = [:]
  public internal(set) var customDue: [String: Date] = [:]
  public internal(set) var customFired: [String: Date] = [:]
  public internal(set) var lastTick: Date?
  public internal(set) var lastInputAt: Date?
  public internal(set) var continuousActive: TimeInterval = 0
  public internal(set) var inputsSinceLongBreak = 0
  public internal(set) var suspensions: Set<SuspendCause> = []
  public internal(set) var scheduleOverride = false
  public internal(set) var focusFilterOverride = false
  public internal(set) var isTyping = false
  public internal(set) var context = ContextSample.unknown
  public internal(set) var postponesUsed = 0
  public internal(set) var plannedBreaksFired: [String: Date] = [:]
  public internal(set) var plannedBreaksHeld: [String: Date] = [:]
  public internal(set) var owedBreak: OwedBreak?

  init(settings: Settings, phase: Phase) {
    self.settings = settings
    self.phase = phase
  }

  public var nextBreakDuration: TimeInterval {
    owedBreak?.duration ?? settings.timer.duration(of: nextBreakKind)
  }

  public var nextBreakKind: BreakKind {
    if let owedBreak { return owedBreak.kind }
    return isLongBreakDueByCycle || hasHeavyWorkload ? .long : .short
  }

  var isLongBreakDueByCycle: Bool {
    let every = settings.timer.longBreakEvery
    return every > 0 && cyclesSinceLongBreak + 1 >= every
  }

  public var isScheduleSleeping: Bool {
    if case .paused(let pause) = phase { return pause.reason == .schedule }
    return false
  }

  public var isPaused: Bool {
    if case .paused = phase { return true }
    return false
  }

  public var isDeferringForTyping: Bool {
    guard isTyping, case .nudge(let block) = phase else { return false }
    return block.typingHeld < settings.timer.typingDeferralCap
  }

  var hasOpenFocusSession: Bool {
    switch phase {
    case .focus, .nudge, .wellness: return true
    case .naturalBreak, .onBreak, .paused: return false
    }
  }

  public var currentBreak: BreakSession? {
    if case .onBreak(let session) = phase { return session }
    return nil
  }

  public func remaining(at now: Date) -> TimeInterval {
    switch phase {
    case .focus(let block), .nudge(let block):
      return max(0, breakDeadline(of: block, at: now).timeIntervalSince(now))
    case .wellness(let pulse):
      return max(0, breakDeadline(of: pulse.focus, at: now).timeIntervalSince(now))
    case .naturalBreak:
      return settings.timer.workDuration
    case .onBreak(let session):
      return session.remaining(at: now)
    case .paused(let pause):
      switch pause.resume {
      case .focus(let remaining): return remaining
      case .naturalBreak: return settings.timer.workDuration
      case .onBreak(let session): return session.remaining(at: session.resumedAt)
      }
    }
  }

  public func canSkip(at now: Date) -> Bool {
    switch settings.skipPolicy.difficulty {
    case .casual: return true
    case .hardcore:
      guard currentBreak != nil else { return false }
      let isOnCall = settings.deferral.isActive && settings.deferral.duringCalls && context.isCallInProgress
      return isOnCall || meetingHoldingBreaks(at: now) != nil
    case .balanced: return skipLockRemaining(at: now) <= 0
    }
  }

  public func canPostpone(at now: Date) -> Bool {
    guard settings.skipPolicy.difficulty != .hardcore, postponesUsed < settings.timer.maxPostpones, canSkip(at: now)
    else { return false }
    switch phase {
    case .nudge, .onBreak: return true
    case .focus, .naturalBreak, .wellness, .paused: return false
    }
  }

  public func skipLockRemaining(at now: Date) -> TimeInterval {
    guard let session = currentBreak else { return 0 }
    let lock = settings.skipPolicy.lockDuration(forBreakOf: session.plannedAtStart)
    return max(0, lock - session.elapsed(at: now))
  }
}
