import Foundation
import Testing

@testable import SuperZenCore

struct EmergencyExitTests {
  private func onBreak(_ difficulty: BreakDifficulty) -> Harness {
    var settings = Settings()
    settings.skipPolicy.difficulty = difficulty
    var harness = Harness(settings: settings)
    harness.send(.startBreak)
    return harness
  }

  @Test func hardcoreCanBeLeftOnlyThroughTheEmergencyExit() {
    var harness = onBreak(.hardcore)
    harness.send(.skipBreak)
    #expect(harness.state.currentBreak != nil)

    harness.send(.emergencyExit)
    #expect(harness.state.currentBreak == nil)
    #expect(harness.state.phaseIsFocus)
  }

  @Test(arguments: [BreakDifficulty.casual, .balanced])
  func theEmergencyExitDoesNothingWhereSkippingHasItsOwnRules(_ difficulty: BreakDifficulty) {
    var harness = onBreak(difficulty)
    harness.send(.emergencyExit)
    #expect(harness.state.currentBreak != nil)
  }

  @Test func theEmergencyExitIsIgnoredOutsideABreak() {
    var settings = Settings()
    settings.skipPolicy.difficulty = .hardcore
    var harness = Harness(settings: settings)
    let before = harness.state
    harness.send(.emergencyExit)
    #expect(harness.state == before)
  }
}

extension SessionState {
  fileprivate var phaseIsFocus: Bool {
    if case .focus = phase { return true }
    return false
  }
}
