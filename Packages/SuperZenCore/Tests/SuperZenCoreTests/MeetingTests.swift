import Foundation
import Testing

@testable import SuperZenCore

private func event(
  _ startMinute: Double = 10, _ length: Double = 30, change: (inout CalendarEvent) -> Void = { _ in }
) -> CalendarEvent {
  let start = mondayNoon.addingTimeInterval(startMinute * 60)
  var event = CalendarEvent(
    calendarID: "work", start: start, end: start.addingTimeInterval(length * 60), hasOtherPeople: true)
  change(&event)
  return event
}

private func meeting(from start: Double, to end: Double) -> Meeting {
  Meeting(start: mondayNoon.addingTimeInterval(start * 60), end: mondayNoon.addingTimeInterval(end * 60))
}

private func harness(_ meetings: [Meeting], _ change: (inout Settings) -> Void = { _ in }) -> Harness {
  var settings = quietSettings()
  settings.timer.longBreakEvery = 0
  change(&settings)
  var harness = Harness(settings: settings)
  harness.send(.context(ContextSample(meetings: meetings)))
  harness.clearEffects()
  return harness
}

extension Harness {
  fileprivate var minutesIn: Double { now.timeIntervalSince(mondayNoon) / 60 }

  fileprivate mutating func runToBreak(within minutes: Double = 300, activity: ActivitySample = .present) -> Double {
    let limit = minutesIn + minutes
    while minutesIn < limit {
      run(for: 1, activity: activity)
      if phase.breakKind != nil { return minutesIn }
    }
    return .infinity
  }
}

struct MeetingFilterTests {
  private func count(_ events: [CalendarEvent], _ change: (inout CalendarSettings) -> Void = { _ in }) -> Int {
    var settings = CalendarSettings()
    change(&settings)
    return MeetingFilter.meetings(from: events, settings: settings, at: mondayNoon).count
  }

  @Test func onlyRealMeetingsCount() {
    #expect(count([event()]) == 1)
    #expect(count([event { $0.hasOtherPeople = false }]) == 0)
    #expect(count([event { ($0.hasOtherPeople, $0.hasVideoLink) = (false, true) }]) == 1)
    #expect(count([event { $0.isAllDay = true }]) == 0)
    #expect(count([event { $0.isBusy = false }]) == 0)
    #expect(count([event { $0.isDeclined = true }]) == 0)
    #expect(count([event { $0.isCancelled = true }]) == 0)
    #expect(count([event(10, 241)]) == 0)
    #expect(count([event(10, 240)]) == 1)
    #expect(count([event(10, 0)]) == 0)
    #expect(count([event(-60, 60)]) == 0)
    #expect(count([event(-60, 61)]) == 1)
  }

  @Test func settingsWidenAndNarrowTheChoice() {
    #expect(count([event { $0.hasOtherPeople = false }]) { $0.everyBusyEvent = true } == 1)
    #expect(count([event()]) { $0.excludedCalendars = ["work"] } == 0)
    #expect(count([event()]) { $0.excludedCalendars = ["home"] } == 1)
    #expect(count([event()]) { $0.enabled = false } == 0)
  }

  @Test func overlappingAndBackToBackMeetingsBecomeOne() {
    let meetings = MeetingFilter.meetings(
      from: [event(60, 30), event(10, 30), event(20, 60), event(90, 15), event(120, 10)],
      settings: CalendarSettings(), at: mondayNoon)
    #expect(meetings == [meeting(from: 10, to: 105), meeting(from: 120, to: 130)])
  }

  @Test(arguments: [
    ("https://us02web.zoom.us/j/123", true), ("Join: https://Meet.Google.com/abc-defg-hij", true),
    ("https://teams.microsoft.com/l/meetup-join/19", true), ("Room 4.12", false), ("https://example.com/agenda", false),
  ])
  func videoLinksAreRecognised(_ text: String, _ expected: Bool) {
    #expect(MeetingFilter.hasVideoLink(in: [nil, text]) == expected)
  }

  @Test func settingsReadFromStoredValues() {
    let stored: [String: Any] = [
      "calendarEnabled": false, "calendarHoldBreaks": false, "calendarBreakBefore": false,
      "calendarEveryBusyEvent": true, "calendarExcluded": "b, a,,b",
    ]
    let calendar = LegacySettingsMigration.migrate { stored[$0] }.calendar
    #expect(!calendar.enabled && !calendar.holdDuring && !calendar.breakBefore && calendar.everyBusyEvent)
    #expect(calendar.excludedCalendars == ["a", "b"])
    #expect(LegacySettingsMigration.migrate { _ in nil }.calendar == CalendarSettings())
  }
}

struct MeetingHoldTests {
  @Test func aMeetingThatEndsBeforeTheBreakChangesNothing() {
    var free = harness([])
    var busy = harness([meeting(from: 8, to: 12)])
    #expect(busy.remaining == free.remaining)
    #expect(busy.runToBreak() == free.runToBreak())
  }

  @Test func aBreakWaitsForTheMeetingEvenPastTheWaitCap() {
    var held = harness([meeting(from: 15, to: 60)]) { $0.calendar.breakBefore = false }
    let start = held.runToBreak()
    #expect(start >= 60 && start < 60.5)
    #expect(held.effects.filter { $0 == .showNudge }.count == 1)
  }

  @Test func aBreakThatDoesNotFitBetweenTwoMeetingsWaitsForTheSecond() {
    func firstBreak(gap: Double) -> Double {
      var held = harness([meeting(from: 10, to: 40), meeting(from: 40 + gap, to: 60)]) {
        $0.calendar.breakBefore = false
        $0.timer.longBreakEvery = 1
        $0.timer.longBreakDuration = 300
      }
      return held.runToBreak()
    }
    #expect(firstBreak(gap: 3) >= 60)
    #expect(firstBreak(gap: 8) < 41)
  }

  @Test func aDelayedHeadsUpDoesNotRunIntoTheMeeting() {
    var held = harness([meeting(from: 18, to: 48)]) {
      $0.timer.longBreakEvery = 1
      $0.timer.longBreakDuration = 300
      $0.timer.typingDeferralCap = 600
    }
    let start = held.runToBreak(activity: .typing)
    #expect(start >= 48 || start + 5 <= 18)
  }

  @Test func theCountdownShowsWhenTheMeetingEnds() {
    var held = harness([meeting(from: 15, to: 60)]) { $0.calendar.breakBefore = false }
    held.run(for: 16 * 60)
    #expect(held.remaining == 44 * 60)
    var menu = MenuBarSnapshot(state: held.state, at: held.now)
    #expect(menu.timingReason == .afterMeeting(at: meeting(from: 15, to: 60).end))
    #expect(menu.nextBreakAt == meeting(from: 15, to: 60).end)
    #expect(menu.progress == 0.8)
    held.run(for: 10 * 60)
    menu = MenuBarSnapshot(state: held.state, at: held.now)
    #expect(menu.remaining == 34 * 60)
    #expect(!menu.deferredByApp)
  }

  @Test func aHeadsUpRunningWhenTheMeetingStartsGoesAway() {
    var held = harness([])
    held.run(for: 19 * 60 + 55)
    #expect(held.phase.isNudge)
    held.send(.context(ContextSample(meetings: [meeting(from: 19.95, to: 40)])))
    held.run(for: 5)
    #expect(held.phase.isFocus)
    #expect(held.effects.contains(.hideOverlays))
  }

  @Test func aCallThatRunsOverGetsTheUsualWaitAfterTheMeeting() {
    var held = harness([meeting(from: 15, to: 60)]) { $0.calendar.breakBefore = false }
    held.send(
      .context(ContextSample(isCallInProgress: true, meetings: [meeting(from: 15, to: 60)])))
    let start = held.runToBreak()
    #expect(start >= 69.5 && start <= 70.5)
  }

  @Test func listeningInAMeetingCallIsNotABreak() {
    var held = harness([meeting(from: 5, to: 65)]) { $0.calendar.breakBefore = false }
    held.send(.context(ContextSample(isCallInProgress: true, meetings: [meeting(from: 5, to: 65)])))
    held.run(for: 360)
    held.runIdle(for: 50 * 60)
    #expect(held.phase.isFocus)
  }

  @Test func walkingOffToAMeetingRoomIsTimeAway() {
    var held = harness([meeting(from: 5, to: 65)])
    held.run(for: 360)
    held.runIdle(for: 200)
    #expect(held.phase.isNaturalBreak)
  }

  @Test func switchingHoldingOffLetsTheBreakThrough() {
    var free = harness([meeting(from: 15, to: 60)]) {
      $0.calendar.breakBefore = false
      $0.calendar.holdDuring = false
    }
    #expect(free.runToBreak() == 20)
  }

  @Test func switchingHoldingOffMidMeetingReleasesTheBreak() {
    var held = harness([meeting(from: 15, to: 60)]) { $0.calendar.breakBefore = false }
    held.run(for: 30 * 60)
    #expect(held.state.isDeferringForContext)
    var settings = held.state.settings
    settings.calendar.holdDuring = false
    held.send(.settingsChanged(settings))
    #expect(held.runToBreak(within: 1) < 31)
  }

  @Test func wellnessRemindersWaitToo() {
    var held = harness([meeting(from: 0, to: 60)]) { $0.wellness[.blink].enabled = true }
    held.run(for: 40 * 60)
    #expect(!held.effects.contains { if case .showWellness = $0 { return true } else { return false } })
  }

  @Test func aPlannedBreakStartsWhenTheMeetingEnds() {
    var held = harness([meeting(from: -10, to: 60)]) {
      $0.calendar.breakBefore = false
      $0.plannedBreaks = [PlannedBreak(id: "lunch", minuteOfDay: 12 * 60 + 5, weekdays: [2], duration: 1800)]
    }
    let start = held.runToBreak()
    #expect(start >= 60 && start < 60.5)
    #expect(held.state.currentBreak?.planned == 1800)
  }

  @Test func hardcoreCanBeSkippedInAMeetingAndStaysSilent() {
    var strict = harness([meeting(from: 0, to: 30)]) { $0.skipPolicy.difficulty = .hardcore }
    strict.send(.startBreak)
    #expect(strict.state.canSkip(at: strict.now))
    #expect(!strict.effects.contains(.play(.breakStart)))
    strict.send(.skipBreak)
    #expect(strict.phase.isFocus)
    var outside = harness([meeting(from: 10, to: 30)]) { $0.skipPolicy.difficulty = .hardcore }
    outside.send(.startBreak)
    #expect(!outside.state.canSkip(at: outside.now))
  }
}

struct BreakBeforeMeetingTests {
  @Test func theBreakMovesAheadOfAMeetingItWouldCollideWith() {
    var early = harness([meeting(from: 18, to: 48)])
    #expect(early.remaining == 18 * 60 - 60 - 20)
    let menu = MenuBarSnapshot(state: early.state, at: early.now)
    #expect(menu.timingReason == .beforeMeeting(at: meeting(from: 18, to: 48).start))
    early.run(for: 16 * 60 + 35)
    #expect(early.phase.isNudge)
    #expect(
      MenuBarSnapshot(state: early.state, at: early.now).timingReason
        == .beforeMeeting(at: meeting(from: 18, to: 48).start))
    let start = early.runToBreak()
    #expect(abs(start - (18 - 80.0 / 60)) < 0.05)
    early.run(for: 25)
    #expect(early.phase.isFocus)
    #expect(early.breakOutcomes.map(\.completed) == [true])
  }

  @Test func theFocusLeftBeforeAPulledForwardBreakResumesAfterItWhenResetIsOff() {
    var early = harness([meeting(from: 18, to: 48)]) { $0.timer.resetFocusAfterBreak = false }
    let start = early.runToBreak()
    #expect(abs(start - (18 - 80.0 / 60)) < 0.05)
    early.run(for: 25)
    #expect(early.phase.isFocus)
    #expect(abs(early.remaining - 195) <= 2)
  }

  @Test func snoozingAPulledForwardBreakKeepsTheFocusLeftBeforeIt() {
    var early = harness([meeting(from: 18, to: 48)]) { $0.timer.resetFocusAfterBreak = false }
    for _ in 0..<1200 where early.phase.isFocus { early.run(for: 1) }
    early.send(.snooze(30))
    guard case .focus(let block) = early.phase else {
      Issue.record("expected focus after the snooze")
      return
    }
    #expect(block.deadlineBeforeMeeting != nil)
  }

  @Test(arguments: [(22.0, 50.0), (5.0, 15.0)])
  func aBreakThatFitsAroundTheMeetingStaysPut(_ start: Double, _ end: Double) {
    var clear = harness([meeting(from: start, to: end)])
    #expect(clear.remaining == 1200)
    #expect(clear.runToBreak() == 20)
  }

  @Test func aFreshFocusBlockIsNotInterruptedForAMeetingMinutesAway() {
    var fresh = harness([meeting(from: 5, to: 50)])
    let start = fresh.runToBreak()
    #expect(start >= 50)
  }

  @Test func aMeetingAddedLateStillGetsABreakIfItFits() {
    var late = harness([])
    late.run(for: 15 * 60)
    late.send(.context(ContextSample(meetings: [meeting(from: 15.75, to: 45)])))
    let start = late.runToBreak()
    #expect(start > 15 && start < 15.4)

    var tooLate = harness([])
    tooLate.run(for: 15 * 60)
    tooLate.send(.context(ContextSample(meetings: [meeting(from: 15.25, to: 45)])))
    #expect(tooLate.runToBreak() >= 45)
  }

  @Test func aCancelledMeetingGivesTheTimeBack() {
    var early = harness([meeting(from: 18, to: 48)])
    early.run(for: 600)
    #expect(early.remaining < 600)
    early.send(.context(ContextSample()))
    #expect(early.remaining == 600)
  }

  @Test func aSnoozedBreakIsNotPulledForwardAgain() {
    var early = harness([meeting(from: 18, to: 48)])
    early.run(for: 16 * 60 + 35)
    #expect(early.phase.isNudge)
    early.send(.snooze(300))
    #expect(early.phase.isFocus)
    early.run(for: 30)
    #expect(early.phase.isFocus)
  }

  @Test func switchedOffItOnlyWaits() {
    var plain = harness([meeting(from: 18, to: 48)]) { $0.calendar.breakBefore = false }
    #expect(plain.remaining == 1200)
    #expect(plain.runToBreak() >= 48)
  }

  @Test func pausingKeepsTheRealCountdown() {
    var early = harness([meeting(from: 18, to: 48)])
    early.run(for: 60)
    early.send(.togglePause)
    #expect(early.remaining == 19 * 60)
    #expect(MenuBarSnapshot(state: early.state, at: early.now).timingReason == nil)
  }
}
