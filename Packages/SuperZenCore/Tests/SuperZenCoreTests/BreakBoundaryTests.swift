import Foundation
import Testing

@testable import SuperZenCore

extension Harness {
  fileprivate var boundaries: [SessionEffect] {
    effects.filter {
      switch $0 {
      case .breakBegan, .breakFinished: return true
      default: return false
      }
    }
  }
}

struct BreakBoundaryTests {
  private func onBreak(_ difficulty: BreakDifficulty = .casual) -> Harness {
    var settings = quietSettings()
    settings.skipPolicy.difficulty = difficulty
    var harness = Harness(settings: settings)
    harness.send(.startBreak)
    return harness
  }

  private let both: [SessionEffect] = [.breakBegan(.short), .breakFinished(.short)]

  @Test func aCompletedBreakBeginsAndFinishesOnce() {
    var harness = onBreak()
    harness.run(for: 30)
    #expect(harness.boundaries == both)
  }

  @Test func skippingPostponingAndTheEmergencyExitAllFinishTheBreak() {
    var skipped = onBreak()
    skipped.send(.skipBreak)
    #expect(skipped.boundaries == both)

    var postponed = onBreak()
    postponed.send(.postpone(60))
    #expect(postponed.boundaries == both)

    var escaped = onBreak(.hardcore)
    escaped.send(.emergencyExit)
    #expect(escaped.boundaries == both)
  }

  @Test func aBreakThatEndsWhileTheMacSleepsIsFinishedOnReturn() {
    var harness = onBreak()
    harness.send(.suspend(.sleep))
    #expect(harness.boundaries == [.breakBegan(.short)])
    harness.jump(by: 600)
    harness.send(.resume(.sleep))
    #expect(harness.boundaries == both)
  }

  @Test func pausingABreakNeitherFinishesNorRestartsIt() {
    var harness = onBreak()
    harness.run(for: 5)
    harness.send(.togglePause)
    harness.run(for: 60)
    harness.send(.togglePause)
    #expect(harness.boundaries == [.breakBegan(.short)])
  }

  @Test func skippingTheHeadsUpIsNotABreak() {
    var harness = Harness(settings: quietSettings())
    harness.run(for: harness.state.settings.timer.workDuration - 5)
    #expect(harness.phase.isNudge)
    harness.send(.skipBreak)
    #expect(harness.phase.isFocus)
    #expect(harness.boundaries.isEmpty)
  }

  @Test func theKindFollowsTheBreak() {
    var settings = quietSettings()
    settings.timer.longBreakEvery = 1
    var harness = Harness(settings: settings)
    harness.send(.startBreak)
    #expect(harness.boundaries == [.breakBegan(.long)])
  }
}
