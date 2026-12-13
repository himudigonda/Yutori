import Foundation
import Testing

@testable import SuperZenCore

private func every(_ minutes: Double, id: String = "stand") -> CustomReminder {
  CustomReminder(id: id, text: "Stand up", timing: .every(seconds: minutes * 60))
}

private func at(
  _ hour: Int, _ minute: Int = 0, on weekdays: Set<Int> = Set(1...7), id: String = "pill"
) -> CustomReminder {
  CustomReminder(
    id: id, text: "Take medication", symbol: "pills.fill",
    timing: .at(minuteOfDay: hour * 60 + minute, weekdays: weekdays))
}

private func harness(
  _ reminders: [CustomReminder], at start: Date = mondayNoon, _ change: (inout Settings) -> Void = { _ in }
) -> Harness {
  var settings = quietSettings()
  settings.timer.workDuration = 6 * 3600
  settings.customReminders = reminders
  change(&settings)
  var harness = Harness(settings: settings, at: start)
  harness.clearEffects()
  return harness
}

extension Harness {
  fileprivate var shown: [String] {
    effects.compactMap { if case .showReminder(let reminder, _) = $0 { return reminder.id } else { return nil } }
  }

  fileprivate mutating func change(_ edit: (inout Settings) -> Void) {
    var settings = state.settings
    edit(&settings)
    send(.settingsChanged(settings))
  }
}

struct CustomReminderModelTests {
  @Test func listsSurviveJSONAndAreCleaned() {
    let list = [every(45), at(9, 30, on: [2, 4])]
    #expect(CustomReminder.list(fromJSON: CustomReminder.json(from: list)) == list)
    #expect(CustomReminder.list(fromJSON: "broken").isEmpty)
    let untidy = CustomReminder(id: "a", text: "  Feed\n the  dog ", symbol: "nope", timing: .every(seconds: 5))
    let cleaned = CustomReminder.sanitized([untidy, untidy, CustomReminder(text: "  ", timing: .every(seconds: 60))])
    #expect(
      cleaned == [CustomReminder(id: "a", text: "Feed the dog", symbol: "bell.fill", timing: .every(seconds: 3600))])
    #expect(
      at(99, 0, on: [0, 2, 9]).validated.timing == .at(minuteOfDay: 1439, weekdays: [2]))
    let long = CustomReminder(text: String(repeating: "a", count: 500), timing: .every(seconds: .infinity)).validated
    #expect(long.text.count == CustomReminder.textLimit && long.timing == .every(seconds: 3600))
    #expect(CustomReminder.sanitized((0..<50).map { every(60, id: "\($0)") }).count == CustomReminder.listLimit)
  }

  @Test func readingTimeGrowsWithTheText() {
    #expect(CustomReminder(text: "Go", timing: .every(seconds: 60)).readingTime == 3.1)
    #expect(CustomReminder(text: String(repeating: "a", count: 120), timing: .every(seconds: 60)).readingTime == 8)
    var wellness = WellnessSettings()
    wellness.durationMultiplier = 2
    #expect(wellness.displayDuration(of: CustomReminder(text: "Go", timing: .every(seconds: 60))) == 6.2)
  }

  @Test func completenessNeedsWordsAndADay() {
    #expect(every(60).isComplete)
    #expect(!at(9, on: []).isComplete)
    #expect(!CustomReminder(text: " \n", timing: .every(seconds: 60)).isComplete)
  }

  @Test func savingReplacesInPlaceOrAppends() {
    var edited = every(45)
    edited.text = "Walk"
    #expect(CustomReminder.saving(edited, in: [every(45), at(9)]) == [edited, at(9)])
    #expect(CustomReminder.saving(at(9), in: [every(45)]) == [every(45), at(9)])
  }
}

struct RepeatingReminderTests {
  @Test func showsEveryIntervalWithItsOwnWords() {
    var subject = harness([every(30)])
    subject.run(for: 95 * 60)
    #expect(subject.shown == ["stand", "stand", "stand"])
    #expect(subject.telemetry.filter { $0 == .wellnessEnded(.custom, completed: true) }.count == 3)
    #expect(subject.phase.isFocus)
  }

  @Test func quietHoursHoldItButNotATimedOne() {
    var subject = harness([every(30), at(12, 45)]) {
      $0.quietHours.enabled = true
      $0.quietHours.window = TimeWindow(startMinute: 0, endMinute: 14 * 60)
    }
    subject.run(for: 119 * 60)
    #expect(subject.shown == ["pill"])
    subject.run(for: 60 * 60)
    #expect(subject.shown.contains("stand"))
  }

  @Test func switchedOffOrRemovedItStaysAway() {
    var off = every(30)
    off.isEnabled = false
    var subject = harness([off])
    subject.run(for: 40 * 60)
    #expect(subject.shown.isEmpty)
    subject.change { $0.customReminders = [every(30)] }
    subject.run(for: 29 * 60)
    #expect(subject.shown.isEmpty)
    subject.run(for: 2 * 60)
    #expect(subject.shown == ["stand"])
    subject.change { $0.customReminders = [] }
    subject.run(for: 60 * 60)
    #expect(subject.shown == ["stand"])
    #expect(subject.state.customDue.isEmpty)
  }

  @Test func editingOnlyTheWordsKeepsTheCountdown() {
    var subject = harness([every(30)])
    subject.run(for: 20 * 60)
    subject.change { $0.customReminders[0].text = "Walk" }
    subject.run(for: 11 * 60)
    #expect(subject.shown == ["stand"])
  }

  @Test func aPauseMovesItAlong() {
    var subject = harness([every(30)])
    subject.run(for: 20 * 60)
    subject.send(.togglePause)
    subject.run(for: 60 * 60)
    subject.send(.togglePause)
    subject.run(for: 9 * 60)
    #expect(subject.shown.isEmpty)
    subject.run(for: 2 * 60)
    #expect(subject.shown == ["stand"])
  }

  @Test func oneMissedDuringABreakComesLaterInTheNextBlock() {
    var subject = harness([every(30)]) {
      $0.timer.workDuration = 1800
      $0.timer.longBreakEvery = 1
    }
    subject.run(for: 29 * 60 + 55)
    subject.send(.startBreak)
    subject.run(for: 300)
    #expect(subject.phase.isFocus)
    subject.run(for: 5)
    #expect(subject.shown.isEmpty)
    subject.run(for: 16 * 60)
    #expect(subject.shown == ["stand"])
  }

  @Test func itIsSilentAndHeldDuringACall() {
    var subject = harness([every(30), at(12, 20)])
    subject.send(.context(ContextSample(isCallInProgress: true)))
    subject.run(for: 40 * 60)
    #expect(subject.shown.isEmpty)
    subject.send(.context(ContextSample()))
    subject.run(for: 30)
    #expect(Set(subject.shown) == ["pill", "stand"])
  }
}

struct TimedReminderTests {
  @Test func showsOnceAtItsTime() {
    var subject = harness([at(12, 30)])
    subject.run(for: 29 * 60 + 59)
    #expect(subject.shown.isEmpty)
    subject.run(for: 1)
    #expect(subject.shown == ["pill"])
    #expect(subject.effects.contains(.play(.nudge)))
    subject.run(for: 3 * 3600)
    #expect(subject.shown == ["pill"])
  }

  @Test func showsAgainTheNextChosenDay() {
    var subject = harness([at(12, 30, on: [2, 3])])
    subject.run(for: 2400)
    subject.now = mondayNoon.addingTimeInterval(86_400)
    subject.tick()
    subject.run(for: 2400)
    subject.now = mondayNoon.addingTimeInterval(2 * 86_400)
    subject.tick()
    subject.run(for: 2400)
    #expect(subject.shown == ["pill", "pill"])
  }

  @Test func waitsForYouToComeBackButNotForever() {
    var back = harness([at(12, 30)])
    back.run(for: 60)
    back.send(.suspend(.screenLock))
    back.jump(by: 3 * 3600)
    back.send(.resume(.screenLock))
    back.run(for: 5)
    #expect(back.shown == ["pill"])

    var late = harness([at(12, 30)])
    late.run(for: 60)
    late.send(.suspend(.screenLock))
    late.jump(by: 5 * 3600)
    late.send(.resume(.screenLock))
    late.run(for: 5)
    #expect(late.shown.isEmpty)
  }

  @Test func crossesMidnight() {
    var subject = harness([at(23, 50, on: [2])], at: utcDate(2026, 11, 2, 23, 45))
    subject.send(.suspend(.screenLock))
    subject.jump(by: 30 * 60)
    subject.send(.resume(.screenLock))
    subject.run(for: 5)
    #expect(subject.shown == ["pill"])
    var otherDay = harness([at(23, 50, on: [3])], at: utcDate(2026, 11, 3, 0, 15))
    otherDay.run(for: 60)
    #expect(otherDay.shown.isEmpty)
  }

  @Test func addingOneForATimeAlreadyPastStaysQuietToday() {
    var subject = harness([])
    subject.change { $0.customReminders = [at(11)] }
    subject.run(for: 60)
    #expect(subject.shown.isEmpty)
    subject.change { $0.customReminders = [at(11), at(12, 5, id: "tea")] }
    subject.run(for: 300)
    #expect(subject.shown == ["tea"])
  }

  @Test func startingTheMacLateStillShowsAMissedOne() {
    var subject = harness([at(11)])
    subject.run(for: 1)
    #expect(subject.shown == ["pill"])
  }

  @Test func typingDelaysItUntilTheCap() {
    var subject = harness([at(12, 1)]) { $0.timer.typingDeferralCap = 30 }
    subject.run(for: 85, activity: .typing)
    #expect(subject.shown.isEmpty)
    subject.run(for: 6, activity: .typing)
    #expect(subject.shown == ["pill"])
  }
}

struct ReminderSnapshotTests {
  private func relaunch(_ subject: Harness, after seconds: TimeInterval) throws -> Harness {
    let data = try SessionSnapshot(of: subject.state, at: subject.now).encoded()
    let decoded = try #require(SessionSnapshot.decode(data))
    var next = subject
    next.jump(by: seconds)
    next.clearEffects()
    next.state = subject.engine.start(settings: subject.state.settings, restoring: decoded, at: next.now).state
    return next
  }

  @Test func aRelaunchKeepsTheCountdownAndDoesNotRepeatATimedOne() throws {
    var subject = harness([every(30), at(12, 10)])
    subject.run(for: 20 * 60)
    #expect(subject.shown == ["pill"])
    var next = try relaunch(subject, after: 60)
    next.run(for: 8 * 60)
    #expect(next.shown.isEmpty)
    next.run(for: 2 * 60)
    #expect(next.shown == ["stand"])
    var muchLater = try relaunch(subject, after: 3600)
    muchLater.run(for: 60)
    #expect(muchLater.shown.isEmpty)
  }

  @Test func anOlderSnapshotStillLoads() throws {
    let subject = harness([every(30)])
    let data = try SessionSnapshot(of: subject.state, at: subject.now).encoded()
    var root = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    root["customDue"] = nil
    root["customFired"] = nil
    let older = try #require(SessionSnapshot.decode(try JSONSerialization.data(withJSONObject: root)))
    let restored = subject.engine.start(settings: subject.state.settings, restoring: older, at: subject.now)
    #expect(restored.state.customDue["stand"] == subject.now.addingTimeInterval(1800))
  }

  @Test func turningTheClockBackKeepsTheCountdown() {
    var subject = harness([every(30)])
    subject.run(for: 20 * 60)
    subject.now = mondayNoon
    subject.tick()
    subject.run(for: 11 * 60)
    #expect(subject.shown == ["stand"])
  }
}

struct ReminderInsightsTests {
  @Test func insightsListYourOwnRemindersOnlyOnceUsed() {
    let calculator = InsightsCalculator(calendar: .utc)
    func kinds(_ records: [WellnessRecord]) -> [WellnessKind] {
      calculator.compute(
        .today, at: mondayNoon, data: TelemetrySnapshot(wellness: records),
        configuration: InsightsConfiguration(goals: InsightsGoals(focusMinutes: 240, breaks: 8))
      ).wellnessByKind.map(\.kind)
    }
    let built = WellnessRecord(kind: .blink, at: mondayNoon.addingTimeInterval(-60), completed: true)
    let own = WellnessRecord(kind: .custom, at: mondayNoon.addingTimeInterval(-30), completed: true)
    #expect(kinds([built]) == WellnessKind.builtIn)
    #expect(kinds([built, own]) == WellnessKind.allCases)
  }
}
