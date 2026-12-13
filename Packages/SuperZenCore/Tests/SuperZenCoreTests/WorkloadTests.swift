import Foundation
import Testing

@testable import SuperZenCore

private func typing(_ count: Int) -> ActivitySample {
  ActivitySample(secondsSinceInput: 0, secondsSinceKeyboard: .infinity, newInputs: count)
}

private func workloadSettings(_ change: (inout Settings) -> Void = { _ in }) -> Settings {
  var settings = quietSettings()
  settings.timer.longBreakEvery = 4
  settings.skipPolicy.difficulty = .casual
  change(&settings)
  return settings
}

private func heavy(_ settings: Settings = workloadSettings()) -> Harness {
  var harness = Harness(settings: settings)
  harness.run(for: 80, activity: typing(100))
  return harness
}

struct WorkloadTests {
  @Test func reachingTheLimitMakesTheNextBreakLong() {
    var harness = Harness(settings: workloadSettings())
    harness.run(for: 79, activity: typing(100))
    #expect(harness.state.nextBreakKind == .short)
    harness.run(for: 1, activity: typing(100))
    #expect(harness.state.nextBreakKind == .long)
    let menu = MenuBarSnapshot(state: harness.state, at: harness.now)
    #expect(menu.isLongForWorkload)
    #expect(menu.nextBreakKind == .long)
    harness.run(for: harness.remaining + 1)
    #expect(harness.phase.breakKind == .long)
  }

  @Test func aLongBreakStartsTheCountOver() {
    var harness = heavy()
    harness.send(.startBreak)
    #expect(harness.phase.breakKind == .long)
    #expect(harness.state.inputsSinceLongBreak == 0)
    harness.run(for: harness.remaining + 1, activity: typing(50))
    #expect(harness.phase.isFocus)
    #expect(harness.state.nextBreakKind == .short)
  }

  @Test func aShortBreakKeepsTheCount() {
    var harness = Harness(settings: workloadSettings())
    harness.run(for: 10, activity: typing(100))
    harness.send(.startBreak)
    harness.run(for: 30)
    #expect(harness.state.inputsSinceLongBreak == 1000)
  }

  @Test func skippingOrPostponingTheLongBreakKeepsItDue() {
    var skipped = heavy()
    skipped.send(.startBreak)
    skipped.send(.skipBreak)
    #expect(skipped.state.nextBreakKind == .long)

    var postponed = heavy()
    postponed.send(.startBreak)
    postponed.send(.postpone(60))
    #expect(postponed.state.nextBreakKind == .long)
    #expect(postponed.state.owedBreak == nil)
  }

  @Test func aBreakOwedAfterAnEarlyReturnIsNotBlamedOnTyping() {
    var harness = heavy()
    harness.state.owedBreak = OwedBreak(kind: .short, duration: 10)
    let menu = MenuBarSnapshot(state: harness.state, at: harness.now)
    #expect(menu.nextBreakKind == .short)
    #expect(!menu.isLongForWorkload)
  }

  @Test func onlyALongRestAwayClearsTheCount() {
    var brief = heavy()
    brief.runIdle(for: 150)
    brief.tick()
    #expect(brief.state.inputsSinceLongBreak == 8000)

    var long = heavy()
    long.runIdle(for: 400)
    long.tick()
    #expect(long.state.inputsSinceLongBreak == 0)
  }

  @Test func aNightOffClearsTheCount() {
    var harness = heavy()
    harness.send(.togglePause)
    harness.jump(by: 16 * 3600)
    harness.send(.togglePause)
    #expect(harness.state.inputsSinceLongBreak == 0)
  }

  @Test func inputWhilePausedOrOnBreakIsNotCounted() {
    var harness = Harness(settings: workloadSettings())
    harness.send(.togglePause)
    harness.run(for: 20, activity: typing(100))
    harness.send(.togglePause)
    harness.send(.startBreak)
    harness.run(for: 10, activity: typing(100))
    #expect(harness.state.inputsSinceLongBreak == 0)
  }

  @Test func nothingChangesWhenTurnedOffOrWithoutLongBreaks() {
    #expect(heavy(workloadSettings { $0.workload.enabled = false }).state.nextBreakKind == .short)
    #expect(heavy(workloadSettings { $0.timer.longBreakEvery = 0 }).state.nextBreakKind == .short)
  }

  @Test func theReasonIsNotClaimedWhenTheCycleAlreadyMeansLong() {
    let harness = heavy(workloadSettings { $0.timer.longBreakEvery = 1 })
    #expect(harness.state.nextBreakKind == .long)
    #expect(!harness.state.isLongBreakForWorkload)
  }

  @Test func theCountSurvivesAQuickRelaunchOnly() throws {
    let harness = heavy()
    let snapshot = try #require(
      SessionSnapshot.decode(try SessionSnapshot(of: harness.state, at: harness.now).encoded()))
    func restored(after gap: TimeInterval) -> Int {
      harness.engine.start(
        settings: harness.state.settings, restoring: snapshot, at: harness.now.addingTimeInterval(gap)
      )
      .state.inputsSinceLongBreak
    }
    #expect(restored(after: 30) == 8000)
    #expect(restored(after: 3600) == 0)
  }

  @Test func theMeterReportsOnlyNewInputAndSurvivesWrapping() {
    var meter = InputMeter()
    #expect(meter.advance(to: [100, 5]) == 0)
    #expect(meter.advance(to: [110, 7]) == 12)
    #expect(meter.advance(to: [110, 7]) == 0)
    _ = meter.advance(to: [UInt32.max, 7])
    #expect(meter.advance(to: [4, 7]) == 5)
    #expect(meter.advance(to: [4]) == 0)
  }

  @Test(arguments: [(-5, 5_000), (8_000, 8_000), (Int.max, 12_000)])
  func limitsAreBounded(stored: Int, expected: Int) {
    var settings = Settings()
    settings.workload.limit = stored
    #expect(settings.validated().workload.limit == expected)
  }

  @Test func storedValuesAreRead() {
    let stored: [String: Any] = ["workloadLongBreaks": false, "workloadLimit": 5000]
    let settings = LegacySettingsMigration.migrate { stored[$0] }
    #expect(!settings.workload.enabled)
    #expect(settings.workload.limit == 5000)
  }
}
