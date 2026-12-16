import Foundation
import Testing

@testable import SuperZenCore

private func guideSettings(_ style: GuideStyle = .mixed, seatedOnly: Bool = false) -> GuideSettings {
  var guide = GuideSettings()
  guide.style = style
  guide.seatedOnly = seatedOnly
  return guide
}

private func longBreakHarness(_ change: (inout Settings) -> Void = { _ in }) -> Harness {
  var settings = quietSettings()
  settings.timer.longBreakEvery = 1
  change(&settings)
  var harness = Harness(settings: settings)
  harness.send(.startBreak)
  harness.clearEffects()
  return harness
}

extension Harness {
  fileprivate var moment: GuidedMoment? { state.guidedMoment(at: now) }

  fileprivate var shownSteps: [GuidedStep] {
    effects.compactMap { if case .showGuideStep(let step) = $0 { return step } else { return nil } }
  }
}

struct GuidedRoutineTests {
  @Test(arguments: GuideStyle.allCases, [false, true])
  func stepsFillTheBreakExactly(_ style: GuideStyle, _ seatedOnly: Bool) {
    for length in stride(from: 120.0, through: 1800, by: 35) {
      for seed in 0..<9 {
        let routine = GuidedRoutine(
          settings: guideSettings(style, seatedOnly: seatedOnly), length: length, seed: seed)
        #expect(routine.slots.map(\.duration).reduce(0, +) == length)
        #expect(routine.slots.allSatisfy { $0.duration >= GuidedRoutine.shortestTail })
        if seatedOnly { #expect(!routine.slots.contains { $0.step.needsStanding }) }
        if style != .mixed { #expect(routine.slots.allSatisfy { $0.step.style == style }) }
      }
    }
  }

  @Test func aMixedBreakCoversBodyEyesAndBreath() {
    let routine = GuidedRoutine(settings: guideSettings(), length: 300, seed: 3)
    #expect(Set(routine.slots.map { $0.step.style }) == [.stretch, .eyes, .breathing])
    #expect(zip(routine.slots, routine.slots.dropFirst()).allSatisfy { $0.step != $1.step })
  }

  @Test func differentBreaksStartDifferently() {
    let firsts = (0..<12).map { index in
      let seed = GuidedRoutine.seed(for: mondayNoon.addingTimeInterval(Double(index) * 4_800))
      return GuidedRoutine(settings: guideSettings(), length: 300, seed: seed).slots[0].step
    }
    #expect(Set(firsts).count >= 4)
  }

  @Test func aLongerBreakKeepsTheStepsAlreadyShown() {
    let short = GuidedRoutine(settings: guideSettings(), length: 300, seed: 5)
    let long = GuidedRoutine(settings: guideSettings(), length: 360, seed: 5)
    #expect(Array(long.slots.prefix(short.slots.count - 1)) == Array(short.slots.dropLast()))
  }

  @Test func momentsClampToTheRoutine() throws {
    let routine = GuidedRoutine(settings: guideSettings(), length: 200, seed: 0)
    let first = try #require(routine.moment(at: -5))
    #expect(first.index == 0 && first.elapsed == 0)
    let last = try #require(routine.moment(at: 999))
    #expect(last.isLast && last.remaining == 0)
    #expect(routine.moment(at: .nan) == nil)
    #expect(GuidedRoutine(settings: guideSettings(), length: .infinity, seed: 0).slots.isEmpty)
    #expect(GuidedRoutine(settings: guideSettings(), length: 0, seed: 0).moment(at: 0) == nil)
  }

  @Test func negativeSeedsAreSafe() {
    #expect(!GuidedRoutine(settings: guideSettings(), length: 300, seed: -7).slots.isEmpty)
    #expect(GuidedRoutine.seed(for: .distantPast) >= 0)
  }
}

struct BreathPatternTests {
  @Test func boxBreathingWalksThroughFourPhases() throws {
    let box = try #require(GuidedStep.boxBreathing.breath)
    #expect(box.length == 16)
    #expect(box.moment(at: 0) == BreathMoment(phase: .inhale, fullness: 0))
    #expect(box.moment(at: 2) == BreathMoment(phase: .inhale, fullness: 0.5))
    #expect(box.moment(at: 5) == BreathMoment(phase: .holdIn, fullness: 1))
    #expect(box.moment(at: 10) == BreathMoment(phase: .exhale, fullness: 0.5))
    #expect(box.moment(at: 13) == BreathMoment(phase: .holdOut, fullness: 0))
    #expect(box.moment(at: 18) == box.moment(at: 2))
  }

  @Test func breathStepsLastWholeCycles() {
    for step in GuidedStep.allCases {
      guard let breath = step.breath else { continue }
      #expect(step.duration.truncatingRemainder(dividingBy: breath.length) == 0)
    }
    #expect(BreathPattern(inhale: 0, exhale: 0).moment(at: 3).phase == .inhale)
    #expect(BreathPattern(inhale: 4, exhale: 4).moment(at: .nan).phase == .inhale)
  }
}

struct GuidedBreakEngineTests {
  @Test func aLongBreakStepsThroughTheRoutineOnce() throws {
    var harness = longBreakHarness()
    let first = try #require(harness.moment)
    #expect(first.index == 0 && first.count > 3)
    harness.run(for: 299)
    #expect(harness.shownSteps.count == first.count - 1)
    #expect(harness.effects.filter { $0 == .play(.guideStep) }.count == first.count - 1)
    harness.run(for: 2)
    #expect(harness.moment == nil)
    #expect(harness.breakOutcomes.map(\.completed) == [true])
  }

  @Test func shortBreaksAndSwitchedOffGuidesStayPlain() {
    var short = Harness(settings: quietSettings())
    short.send(.startBreak)
    #expect(short.moment == nil)
    #expect(longBreakHarness { $0.guide.enabled = false }.moment == nil)
    #expect(longBreakHarness { $0.timer.longBreakDuration = 119 }.moment == nil)
    #expect(longBreakHarness { $0.timer.longBreakDuration = 120 }.moment != nil)
  }

  @Test func aLongRegularBreakIsGuidedToo() {
    var settings = quietSettings()
    settings.timer.longBreakEvery = 0
    settings.timer.shortBreakDuration = 600
    var harness = Harness(settings: settings)
    harness.send(.startBreak)
    #expect(harness.moment != nil)
  }

  @Test func nextStepMovesOnWithoutShorteningTheBreak() throws {
    var harness = longBreakHarness()
    harness.run(for: 10)
    let before = try #require(harness.moment)
    let remaining = harness.remaining
    harness.send(.nextGuideStep)
    let after = try #require(harness.moment)
    #expect(after.index == before.index + 1)
    #expect(after.elapsed == 0)
    #expect(harness.remaining == remaining)
    #expect(harness.shownSteps == [after.step])
    for _ in 0..<40 { harness.send(.nextGuideStep) }
    #expect(harness.remaining == remaining)
    harness.run(for: 290)
    #expect(harness.phase.isFocus)
  }

  @Test func steppingNeverChangesTheStepCount() throws {
    var harness = longBreakHarness()
    let count = try #require(harness.moment).count
    for _ in 0..<40 { harness.send(.nextGuideStep) }
    let last = try #require(harness.moment)
    #expect(last.count == count && last.isLast)
    for _ in 0..<40 { harness.send(.previousGuideStep) }
    let first = try #require(harness.moment)
    #expect(first.count == count && first.index == 0)
  }

  @Test func previousStepRestartsTheOneBeforeWithoutLengtheningTheBreak() throws {
    var harness = longBreakHarness()
    let first = try #require(harness.moment)
    harness.run(for: 10)
    harness.send(.nextGuideStep)
    harness.run(for: 7)
    let remaining = harness.remaining
    harness.clearEffects()
    harness.send(.previousGuideStep)
    let back = try #require(harness.moment)
    #expect(back.index == 0 && back.step == first.step && back.elapsed == 0)
    #expect(harness.remaining == remaining)
    #expect(harness.shownSteps == [first.step])
    let state = harness.state
    harness.send(.previousGuideStep)
    #expect(harness.state == state)
  }

  @Test func nextStepDoesNothingWithoutAGuide() {
    var harness = Harness(settings: quietSettings())
    let before = harness.state
    harness.send(.nextGuideStep)
    #expect(harness.state == before)
    harness.send(.startBreak)
    let onBreak = harness.state
    harness.send(.nextGuideStep)
    #expect(harness.state == onBreak)
  }

  @Test func lockingTheScreenPausesTheRoutineAtTheSameStep() throws {
    var harness = longBreakHarness()
    harness.run(for: 60)
    let before = try #require(harness.moment)
    harness.send(.suspend(.screenLock))
    #expect(harness.moment == nil)
    harness.jump(by: 30)
    harness.send(.resume(.screenLock))
    harness.clearEffects()
    #expect(harness.moment == before)
    harness.run(for: 1)
    #expect(harness.shownSteps.isEmpty)
  }

  @Test func aRelaunchContinuesTheRoutineByTheClock() throws {
    var harness = longBreakHarness()
    harness.run(for: 60)
    let snapshot = SessionSnapshot(of: harness.state, at: harness.now)
    let decoded = try #require(SessionSnapshot.decode(try snapshot.encoded()))
    let later = harness.now.addingTimeInterval(30)
    let restored = harness.engine.start(settings: harness.state.settings, restoring: decoded, at: later)
    harness.run(for: 30)
    #expect(restored.state.guidedMoment(at: later) == harness.moment)
  }

  @Test func aBreakSavedByAnOlderVersionStaysPlain() throws {
    var harness = longBreakHarness()
    harness.run(for: 5)
    let data = try SessionSnapshot(of: harness.state, at: harness.now).encoded()
    let text = try #require(String(bytes: data, encoding: .utf8))
    let older = text.replacingOccurrences(of: #""guideSeed":\d+,?"#, with: "", options: .regularExpression)
    #expect(older != text)
    let decoded = try #require(SessionSnapshot.decode(Data(older.utf8)))
    let restored = harness.engine.start(settings: harness.state.settings, restoring: decoded, at: harness.now)
    #expect(restored.state.currentBreak != nil)
    #expect(restored.state.guidedMoment(at: harness.now) == nil)
  }

  @Test func aNewLengthRestartsTheRoutine() throws {
    var harness = longBreakHarness()
    harness.run(for: 50)
    harness.send(.nextGuideStep)
    var settings = harness.state.settings
    settings.timer.longBreakDuration = 600
    harness.send(.settingsChanged(settings))
    let moment = try #require(harness.moment)
    #expect(moment.index == 0 && moment.elapsed == 0)
  }

  @Test func stepsAreSilentDuringACall() {
    var harness = longBreakHarness()
    harness.send(.context(ContextSample(isCallInProgress: true)))
    harness.run(for: 120)
    #expect(!harness.shownSteps.isEmpty)
    #expect(!harness.effects.contains(.play(.guideStep)))
  }

  @Test func settingsReadFromStoredValues() {
    let stored: [String: Any] = [
      "guidedBreaksEnabled": false, "guidedBreakStyle": "eyes", "guidedBreaksSeatedOnly": true,
    ]
    let guide = LegacySettingsMigration.migrate { stored[$0] }.guide
    #expect(!guide.enabled && guide.style == .eyes && guide.seatedOnly)
    #expect(LegacySettingsMigration.migrate { $0 == "guidedBreakStyle" ? "yoga" : nil }.guide == GuideSettings())
  }
}
