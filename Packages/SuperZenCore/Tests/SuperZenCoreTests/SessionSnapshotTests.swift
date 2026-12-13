import Foundation
import Testing

@testable import SuperZenCore

private func relaunch(_ harness: Harness, after gap: TimeInterval, settings: Settings? = nil) throws -> Harness {
  let data = try SessionSnapshot(of: harness.state, at: harness.now).encoded()
  let snapshot = try #require(SessionSnapshot.decode(data))
  var next = harness
  next.now = harness.now.addingTimeInterval(gap)
  let transition = harness.engine.start(
    settings: settings ?? harness.state.settings, restoring: snapshot, at: next.now)
  next.state = transition.state
  next.effects = transition.effects
  return next
}

@Suite struct SessionSnapshotTests {
  @Test func aQuickRelaunchKeepsTheFocusDeadlineAndTheCycleCount() throws {
    var harness = Harness(settings: quietSettings())
    harness.run(for: 1200 + 10 + 25 + 600)
    let before = harness.remaining
    let cycles = harness.state.cyclesSinceLongBreak
    #expect(cycles == 1)

    let restored = try relaunch(harness, after: 30)

    #expect(restored.phase.isFocus)
    #expect(restored.remaining == before - 30)
    #expect(restored.state.cyclesSinceLongBreak == cycles)
    #expect(restored.telemetry == [.focusStarted])
  }

  @Test func aLongGapStartsAFreshBlock() throws {
    var harness = Harness(settings: quietSettings())
    harness.run(for: 900)
    let restored = try relaunch(harness, after: SessionSnapshot.continuityWindow + 1)
    #expect(restored.remaining == 1200)
    #expect(restored.state.cyclesSinceLongBreak == 0)
    #expect(restored.telemetry == [.focusStarted])
  }

  @Test func aDeadlinePassedWhileClosedStillWarnsBeforeTheBreak() throws {
    var harness = Harness(settings: quietSettings())
    harness.run(for: 1100)
    var restored = try relaunch(harness, after: 200)
    restored.run(for: 1)
    #expect(restored.phase.isNudge)
    restored.run(for: 11)
    #expect(restored.phase.breakKind == .short)
  }

  @Test func aTimedPauseSurvivesUntilItsEnd() throws {
    var harness = Harness(settings: quietSettings())
    harness.send(.pause(for: 12 * 3600))
    var restored = try relaunch(harness, after: 6 * 3600)
    #expect(restored.phase.pauseReason == .user)
    #expect(restored.telemetry.isEmpty)
    restored.jump(by: 6 * 3600 + 1)
    restored.tick()
    #expect(restored.phase.isFocus)
  }

  @Test func anExpiredPauseStartsFresh() throws {
    var harness = Harness(settings: quietSettings())
    harness.send(.pause(for: 900))
    let restored = try relaunch(harness, after: 3600)
    #expect(restored.phase.isFocus)
    #expect(restored.remaining == 1200)
  }

  @Test(arguments: [(3600.0, true), (13 * 3600.0, false)])
  func anOpenEndedPauseLastsOnlyForTheDay(gap: TimeInterval, staysPaused: Bool) throws {
    var harness = Harness(settings: quietSettings())
    harness.send(.togglePause)
    let restored = try relaunch(harness, after: gap)
    #expect(restored.state.isPaused == staysPaused)
  }

  @Test func quittingDoesNotEscapeARunningHardcoreBreak() throws {
    var settings = quietSettings()
    settings.skipPolicy.difficulty = .hardcore
    settings.timer.shortBreakDuration = 60
    var harness = Harness(settings: settings)
    harness.send(.startBreak)
    harness.run(for: 10)

    let restored = try relaunch(harness, after: 20)
    #expect(restored.phase.breakKind == .short)
    #expect(restored.remaining == 30)
    #expect(restored.effects == [.showBreak(.short)])

    let late = try relaunch(harness, after: 90)
    #expect(late.phase.isFocus)
    #expect(late.breakOutcomes.isEmpty)
  }

  @Test func timeTheAppWasClosedIsNotCountedAsRest() throws {
    var settings = quietSettings()
    settings.timer.shortBreakDuration = 60
    var harness = Harness(settings: settings)
    harness.send(.startBreak)
    harness.run(for: 10)
    var restored = try relaunch(harness, after: 20)
    #expect(restored.remaining == 30)
    restored = try relaunch(restored, after: 5)
    #expect(restored.remaining == 25)
    restored.run(for: 25)
    #expect(restored.phase.isFocus)
    #expect(restored.breakOutcomes.map(\.rested) == [35])
    #expect(restored.breakOutcomes.map(\.planned) == [60])
  }

  @Test func relaunchingWhileTypingDoesNotGrantANewTypingCap() throws {
    var harness = Harness(settings: quietSettings())
    harness.run(for: 1195)
    #expect(harness.phase.isNudge)
    harness.run(for: 100, activity: .typing)
    #expect(harness.phase.isNudge)
    var restored = try relaunch(harness, after: 5)
    restored.run(for: 35, activity: .typing)
    #expect(restored.phase.breakKind == .short)
  }

  @Test func aPlannedBreakAlreadyTakenTodayDoesNotFireAgain() throws {
    var settings = quietSettings()
    settings.plannedBreaks = [PlannedBreak(id: "lunch", minuteOfDay: 12 * 60 + 1, weekdays: [2], duration: 30)]
    var harness = Harness(settings: settings)
    harness.run(for: 100)
    #expect(harness.breakOutcomes.count == 1)
    var restored = try relaunch(harness, after: 20)
    restored.run(for: 60)
    #expect(restored.phase.isFocus)
  }

  @Test func aNewFocusLengthOrAClockMovedBackIgnoresTheSavedBlock() throws {
    var harness = Harness(settings: quietSettings())
    harness.run(for: 600)
    var changed = quietSettings()
    changed.timer.workDuration = 1500
    #expect(try relaunch(harness, after: 10, settings: changed).remaining == 1500)
    #expect(try relaunch(harness, after: -60).remaining == 1200)
  }

  @Test func sleepingAtQuitComesBackWithTheTimeThatWasLeft() throws {
    var harness = Harness(settings: quietSettings())
    harness.run(for: 600)
    harness.send(.suspend(.screenLock))
    let restored = try relaunch(harness, after: 60)
    #expect(restored.phase.isFocus)
    #expect(restored.remaining == 600)
    #expect(restored.state.suspensions.isEmpty)
  }

  @Test func damagedOrNewerDataIsIgnored() throws {
    #expect(SessionSnapshot.decode(Data("{}".utf8)) == nil)
    #expect(SessionSnapshot.decode(Data()) == nil)
    var snapshot = SessionSnapshot(of: Harness().state, at: mondayNoon)
    snapshot.version = SessionSnapshot.currentVersion + 1
    #expect(SessionSnapshot.decode(try snapshot.encoded()) == nil)
  }
}

@Suite struct CallPresenceTests {
  @Test func listeningOnACallIsNotANaturalBreakUntilTheLimit() {
    var settings = quietSettings()
    settings.timer.workDuration = 7200
    settings.deferral.cap = 600
    var harness = Harness(settings: settings)
    harness.send(.context(ContextSample(isCallInProgress: true)))
    harness.runIdle(for: 599)
    #expect(harness.phase.isFocus)
    harness.runIdle(for: 2, alreadyIdle: 599)
    #expect(harness.phase.isNaturalBreak)
  }

  @Test func theSameSilenceOffACallIsANaturalBreak() {
    var settings = quietSettings()
    settings.timer.workDuration = 7200
    var harness = Harness(settings: settings)
    harness.runIdle(for: 121)
    #expect(harness.phase.isNaturalBreak)
  }

  @Test(arguments: [(1800.0, 420.0, 420.0), (600.0, 1200.0, 600.0)])
  func aPlannedBreakWaitsForACallThenStarts(cap: TimeInterval, callLength: TimeInterval, startsAt: TimeInterval) {
    var settings = quietSettings()
    settings.timer.workDuration = 4 * 3600
    settings.deferral.cap = cap
    settings.plannedBreaks = [PlannedBreak(id: "lunch", minuteOfDay: 12 * 60 + 1, weekdays: [2], duration: 900)]
    var harness = Harness(settings: settings)
    harness.send(.context(ContextSample(isCallInProgress: true)))
    harness.run(for: 60 + min(callLength, startsAt) - 1)
    #expect(harness.phase.isFocus)
    if callLength <= startsAt { harness.send(.context(.unknown)) }
    harness.run(for: 1)
    #expect(harness.phase.breakKind == .long)
    #expect(harness.state.plannedBreaksHeld.isEmpty)
  }
}
