import Foundation
import Testing

@testable import SuperZenCore

@Suite struct CallStateDemandTests {
  private func needed(_ harness: Harness, _ activity: ActivitySample = .present) -> Bool {
    harness.engine.needsCallState(harness.state, meetings: [], activity: activity, at: harness.now)
  }

  @Test func onlyNearABreakInsideOneOrWhileAway() {
    var harness = Harness(settings: quietSettings())
    let timer = harness.state.settings.timer
    #expect(!needed(harness))
    #expect(needed(harness, .away(for: timer.naturalBreakThreshold - 10)))
    harness.run(for: timer.workDuration - timer.nudgeLeadTime - SessionEngine.callProbeHorizon - 1)
    #expect(!needed(harness))
    harness.run(for: 1)
    #expect(needed(harness))
    harness.send(.startBreak)
    #expect(needed(harness))
    harness.send(.togglePause)
    #expect(!needed(harness))
  }

  @Test func beforeAReminderSounds() {
    var settings = quietSettings()
    settings.wellness[.posture].enabled = true
    settings.wellness[.posture].interval = 600
    var harness = Harness(settings: settings)
    harness.run(for: 600 - SessionEngine.callProbeHorizon - 1)
    #expect(!needed(harness))
    harness.run(for: 1)
    #expect(needed(harness))
  }
}

@Suite struct MenuBarDrawingTests {
  @Test func secondsMatterOnlyWhenTheyAreShown() {
    var harness = Harness(settings: quietSettings())
    harness.run(for: 1)
    let before = MenuBarSnapshot(state: harness.state, at: harness.now)
    harness.run(for: 1)
    let after = MenuBarSnapshot(state: harness.state, at: harness.now)
    #expect(!after.drawsSame(as: before, showingSeconds: true))
    #expect(after.drawsSame(as: before, showingSeconds: false))
    harness.send(.togglePause)
    let paused = MenuBarSnapshot(state: harness.state, at: harness.now)
    #expect(!paused.drawsSame(as: after, showingSeconds: false))
  }
}
