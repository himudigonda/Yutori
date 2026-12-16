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
  public struct Slot: Codable, Equatable, Sendable {
    public var step: GuidedStep
    public var duration: TimeInterval
  }

  static let shortestTail: TimeInterval = 20
  private static let mixedOrder: [GuideStyle] = [.stretch, .eyes, .stretch, .breathing]

  public let slots: [Slot]

  init(slots: [Slot]) {
    self.slots = slots
  }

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
    let order = styleOrder(settings)
    let position = index % order.count
    let style = order[position]
    let perRound = order.filter { $0 == style }.count
    let turn = index / order.count * perRound + order[..<position].filter { $0 == style }.count
    let pool = pool(style, settings: settings)
    let offset = settings.order.isEmpty ? seed : 0
    return pool[(offset % pool.count + pool.count + turn) % pool.count]
  }

  private static func styleOrder(_ settings: GuideSettings) -> [GuideStyle] {
    guard settings.style == .mixed else { return [settings.style] }
    var order = mixedOrder.filter { !enabled($0, settings: settings).isEmpty }
    let hasOwn = !enabled(.mixed, settings: settings).isEmpty
    if order.isEmpty { return hasOwn ? [.mixed] : mixedOrder }
    if hasOwn { order.insert(.mixed, at: 1) }
    return order
  }

  private static func candidates(_ style: GuideStyle, settings: GuideSettings) -> [GuidedStep] {
    settings.exercises.filter {
      ($0.style == style || (settings.style != .mixed && $0.style == .mixed))
        && !(settings.seatedOnly && $0.needsStanding)
    }
  }

  private static func enabled(_ style: GuideStyle, settings: GuideSettings) -> [GuidedStep] {
    candidates(style, settings: settings).filter { !settings.off.contains($0.id) }
  }

  private static func pool(_ style: GuideStyle, settings: GuideSettings) -> [GuidedStep] {
    let on = enabled(style, settings: settings)
    return on.isEmpty ? candidates(style, settings: settings) : on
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
    guard var slots = session.guideSlots, let last = slots.indices.last else {
      return GuidedRoutine(settings: settings.guide, length: session.planned, seed: seed)
    }
    slots[last].duration += max(0, session.planned - slots.reduce(0) { $0 + $1.duration })
    return GuidedRoutine(slots: slots)
  }
}

extension Reducer {
  mutating func followGuide(from before: GuidedMoment?) {
    guard let moment = state.guidedMoment(at: now), let before, before.index != moment.index else { return }
    emit(.showGuideStep(moment.step))
    playSound(.guideStep)
  }

  private mutating func swapHiddenSteps(since previous: GuideSettings, from index: Int) {
    var comparable = previous
    comparable.off = state.settings.guide.off
    guard case .onBreak(var session) = state.phase, let seed = session.guideSeed, comparable == state.settings.guide
    else { return }
    var former = state
    former.settings.guide = previous
    var slots = former.guidedRoutine(for: session, seed: seed).slots
    for position in slots.indices.dropFirst(index) where state.settings.guide.off.contains(slots[position].step.id) {
      slots[position].step = GuidedRoutine.step(at: position, settings: state.settings.guide, seed: seed)
    }
    session.guideSlots = slots
    state.phase = .onBreak(session)
  }

  mutating func realignGuide(from before: GuidedMoment?, previous: GuideSettings) {
    guard case .onBreak(var onBreak) = state.phase, let before else { return }
    var comparable = previous
    comparable.off = state.settings.guide.off
    if comparable != state.settings.guide {
      onBreak.guideSlots = nil
      state.phase = .onBreak(onBreak)
    }
    swapHiddenSteps(since: previous, from: before.index)
    guard case .onBreak(var session) = state.phase, let seed = session.guideSeed else { return }
    let slots = state.guidedRoutine(for: session, seed: seed).slots
    guard !slots.isEmpty else { return }
    let index = min(before.index, slots.count - 1)
    let start = slots.prefix(index).reduce(0) { $0 + $1.duration }
    let isSame = slots[index].step == before.step
    let target = start + (isSame ? before.elapsed : 0)
    session.guideSkipped = (session.guideSkipped ?? 0) + target - session.guideProgress(at: now)
    state.phase = .onBreak(session)
    if !isSame, state.settings.guide.enabled { emit(.showGuideStep(slots[index].step)) }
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
