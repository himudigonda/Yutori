import Foundation

public struct GuidedMoment: Equatable, Sendable {
  public var step: GuidedStep
  public var index: Int
  public var count: Int
  public var elapsed: TimeInterval
  public var remaining: TimeInterval

  public init(step: GuidedStep, index: Int, count: Int, elapsed: TimeInterval, remaining: TimeInterval) {
    self.step = step
    self.index = index
    self.count = count
    self.elapsed = elapsed
    self.remaining = remaining
  }

  public var isLast: Bool { index >= count - 1 }
}

public struct GuidedRoutine: Equatable, Sendable {
  public struct Slot: Equatable, Sendable {
    public var step: GuidedStep
    public var duration: TimeInterval
  }

  static let shortestTail: TimeInterval = 20
  private static let mixedOrder: [GuideStyle] = [.stretch, .eyes, .stretch, .breathing]

  public let slots: [Slot]

  public init(settings: GuideSettings, length: TimeInterval, seed: Int) {
    let length = length.isFinite ? min(max(0, length), Settings.maximumDuration) : 0
    var slots: [Slot] = []
    var filled: TimeInterval = 0
    while filled < length {
      let step = Self.step(at: slots.count, settings: settings, seed: seed)
      let left = length - filled
      let duration = left - step.duration < Self.shortestTail ? left : step.duration
      slots.append(Slot(step: step, duration: duration))
      filled += duration
    }
    self.slots = slots
  }

  static func seed(for start: Date) -> Int {
    let seconds = UInt32(truncatingIfNeeded: Int64(start.timeIntervalSinceReferenceDate.rounded(.down)))
    return Int((seconds &* 2_654_435_761) >> 16)
  }

  public func moment(at elapsed: TimeInterval) -> GuidedMoment? {
    guard !slots.isEmpty, elapsed.isFinite else { return nil }
    var start: TimeInterval = 0
    let position = max(0, elapsed)
    for (index, slot) in slots.enumerated() {
      if position + 0.001 < start + slot.duration || index == slots.count - 1 {
        let inside = max(0, position - start)
        return GuidedMoment(
          step: slot.step, index: index, count: slots.count, elapsed: inside,
          remaining: max(0, slot.duration - inside))
      }
      start += slot.duration
    }
    return nil
  }

  static func step(at index: Int, settings: GuideSettings, seed: Int) -> GuidedStep {
    let style: GuideStyle
    let turn: Int
    if settings.style == .mixed {
      let position = index % mixedOrder.count
      style = mixedOrder[position]
      let perRound = mixedOrder.filter { $0 == style }.count
      turn = index / mixedOrder.count * perRound + mixedOrder[..<position].filter { $0 == style }.count
    } else {
      style = settings.style
      turn = index
    }
    let pool = GuidedStep.allCases.filter { $0.style == style && !(settings.seatedOnly && $0.needsStanding) }
    return pool[(seed % pool.count + pool.count + turn) % pool.count]
  }
}

extension BreakSession {
  func guideProgress(at now: Date) -> TimeInterval {
    elapsed(at: now) + (timeClosed ?? 0) + (guideSkipped ?? 0)
  }
}

extension SessionState {
  public func guidedMoment(at now: Date) -> GuidedMoment? {
    guard settings.guide.enabled, let session = currentBreak, let seed = session.guideSeed,
      session.plannedAtStart >= GuideSettings.minimumBreak
    else { return nil }
    return guidedRoutine(for: session, seed: seed).moment(at: session.guideProgress(at: now))
  }

  func guidedRoutine(for session: BreakSession, seed: Int) -> GuidedRoutine {
    GuidedRoutine(settings: settings.guide, length: session.planned, seed: seed)
  }
}

extension Reducer {
  mutating func followGuide(from before: GuidedMoment?) {
    guard let moment = state.guidedMoment(at: now), let before, before.index != moment.index else { return }
    emit(.showGuideStep(moment.step))
    playSound(.guideStep)
  }

  mutating func nextGuideStep() {
    guard case .onBreak(var session) = state.phase, let moment = state.guidedMoment(at: now), !moment.isLast
    else { return }
    session.guideSkipped = (session.guideSkipped ?? 0) + moment.remaining
    state.phase = .onBreak(session)
    followGuide(from: moment)
  }

  mutating func previousGuideStep() {
    guard case .onBreak(var session) = state.phase, let seed = session.guideSeed,
      let moment = state.guidedMoment(at: now), moment.index > 0
    else { return }
    let previous = state.guidedRoutine(for: session, seed: seed).slots[moment.index - 1]
    session.guideSkipped = (session.guideSkipped ?? 0) - moment.elapsed - previous.duration
    state.phase = .onBreak(session)
    followGuide(from: moment)
  }
}
