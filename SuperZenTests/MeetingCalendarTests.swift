import AppKit
import EventKit
import SuperZenCore
import SwiftUI
import Testing

@testable import SuperZen

actor FakeCalendarReader: CalendarReading {
  private var status: CalendarAccess
  private let answer: Bool
  private var found: [CalendarEvent]
  private(set) var requests = 0
  private(set) var reads = 0

  init(_ status: CalendarAccess, answer: Bool = true, events: [CalendarEvent] = []) {
    self.status = status
    self.answer = answer
    found = events
  }

  func access() -> CalendarAccess { status }

  func requestAccess() -> Bool {
    requests += 1
    status = answer ? .granted : .denied
    return answer
  }

  func calendars() -> [CalendarChoice] {
    [
      CalendarChoice(id: "work", title: "Work", account: "iCloud"),
      CalendarChoice(id: "home", title: "Home", account: ""),
    ]
  }

  func events(from start: Date, to end: Date) -> [CalendarEvent] {
    reads += 1
    return found.filter { $0.end > start && $0.start < end }
  }

  func replace(_ events: [CalendarEvent]) { found = events }
  func revoke() { status = .denied }
  func allow() { status = .granted }
}

private struct FixedMeetings: MeetingProviding {
  let list: [Meeting]
  func meetings(for settings: CalendarSettings, at now: Date) -> [Meeting] { settings.enabled ? list : [] }
}

@MainActor
@Suite(.serialized)
struct MeetingCalendarTests {
  private let now = Date(timeIntervalSince1970: 1_793_620_800)
  private let center = NotificationCenter()

  private func event(_ minute: Double, calendarID: String = "work") -> CalendarEvent {
    CalendarEvent(
      calendarID: calendarID, start: now.addingTimeInterval(minute * 60),
      end: now.addingTimeInterval((minute + 30) * 60), hasOtherPeople: true)
  }

  private func makeDefaults(_ overrides: [String: Any] = [:]) -> UserDefaults {
    let defaults = TestDefaults.make("meetings")
    SettingKey.registerDefaults(in: defaults)
    defaults.set(true, forKey: SettingKey.hasCompletedOnboarding)
    for (key, value) in overrides { defaults.set(value, forKey: key) }
    return defaults
  }

  private func waitForReads(_ reader: FakeCalendarReader, _ count: Int) async throws {
    for _ in 0..<200 where await reader.reads < count { try await Task.sleep(for: .milliseconds(10)) }
    try await Task.sleep(for: .milliseconds(30))
    #expect(await reader.reads == count)
  }

  @Test func nothingIsAskedUntilTheUserSaysSo() async {
    let reader = FakeCalendarReader(.notAsked, events: [event(10)])
    let calendar = MeetingCalendar(reader: reader, notificationCenter: center)
    await calendar.refresh(at: now)
    #expect(calendar.meetings(for: CalendarSettings(), at: now).isEmpty)
    #expect(calendar.access == .notAsked)
    #expect(await reader.requests == 0)
    #expect(await reader.reads == 0)

    await calendar.requestAccess(at: now)
    #expect(await reader.requests == 1)
    #expect(calendar.access == .granted)
    #expect(calendar.meetings(for: CalendarSettings(), at: now).count == 1)
    #expect(calendar.calendars.map(\.id) == ["work", "home"])
  }

  @Test func aRefusalIsRememberedAndNotAskedAgain() async {
    let reader = FakeCalendarReader(.notAsked, answer: false, events: [event(10)])
    let calendar = MeetingCalendar(reader: reader, notificationCenter: center)
    await calendar.requestAccess(at: now)
    await calendar.requestAccess(at: now)
    #expect(calendar.access == .denied)
    #expect(await reader.requests == 1)
    #expect(calendar.meetings(for: CalendarSettings(), at: now).isEmpty)
  }

  @Test func eventsAreReadAgainAfterFiveMinutesOrAChange() async throws {
    let reader = FakeCalendarReader(.granted, events: [event(10)])
    let calendar = MeetingCalendar(reader: reader, notificationCenter: center)
    _ = calendar.meetings(for: CalendarSettings(), at: now)
    try await waitForReads(reader, 1)
    _ = calendar.meetings(for: CalendarSettings(), at: now.addingTimeInterval(299))
    try await waitForReads(reader, 1)
    _ = calendar.meetings(for: CalendarSettings(), at: now.addingTimeInterval(300))
    try await waitForReads(reader, 2)
    await reader.replace([event(10), event(90)])
    center.post(name: .EKEventStoreChanged, object: nil)
    try await Task.sleep(for: .milliseconds(50))
    _ = calendar.meetings(for: CalendarSettings(), at: now.addingTimeInterval(301))
    try await waitForReads(reader, 3)
    #expect(calendar.meetings(for: CalendarSettings(), at: now.addingTimeInterval(302)).count == 2)
  }

  @Test func aRevokedPermissionDropsTheMeetings() async {
    let reader = FakeCalendarReader(.granted, events: [event(10)])
    let calendar = MeetingCalendar(reader: reader, notificationCenter: center)
    await calendar.refresh(at: now)
    await reader.revoke()
    await calendar.refresh(at: now)
    #expect(calendar.access == .denied)
    #expect(calendar.calendars.isEmpty)
    #expect(calendar.meetings(for: CalendarSettings(), at: now).isEmpty)
  }

  @Test func comingBackFromSystemSettingsNoticesTheNewPermission() async throws {
    let reader = FakeCalendarReader(.denied, events: [event(10)])
    let calendar = MeetingCalendar(reader: reader, notificationCenter: center)
    await calendar.refresh(at: now)
    await reader.allow()
    center.post(name: NSApplication.didBecomeActiveNotification, object: nil)
    for _ in 0..<200 where calendar.access != .granted { try await Task.sleep(for: .milliseconds(10)) }
    #expect(calendar.access == .granted)
    #expect(!calendar.calendars.isEmpty)
  }

  @Test func switchedOffTheCalendarIsNeverRead() async throws {
    let reader = FakeCalendarReader(.granted, events: [event(10)])
    let calendar = MeetingCalendar(reader: reader, notificationCenter: center)
    var settings = CalendarSettings()
    settings.enabled = false
    #expect(calendar.meetings(for: settings, at: now).isEmpty)
    try await Task.sleep(for: .milliseconds(50))
    #expect(await reader.reads == 0)
  }

  @Test func aMeetingMovesTheNextBreakInTheRunningApp() {
    let clock = ManualClock(now)
    let meeting = Meeting(start: now.addingTimeInterval(15 * 60), end: now.addingTimeInterval(45 * 60))
    let manager = StateManager(
      defaults: makeDefaults(), clock: clock, calendar: .current, activity: ScriptedActivity(),
      context: FakeContext(), meetings: FixedMeetings(list: [meeting]), effects: RecordingEffects(),
      locker: FakeLocker(), hotkeyRegistrar: FakeHotkeyRegistrar(), startsAutomatically: false)
    clock.advance(by: 1)
    manager.tick()
    #expect(manager.menuBar.timingReason == .beforeMeeting(at: meeting.start))
    #expect(manager.timeRemaining == 15 * 60 - 80 - 1)
  }

  @Test func theAppExplainsItselfToMacOSInEveryLanguage() throws {
    let key = "NSCalendarsFullAccessUsageDescription"
    let english = try #require(Bundle.main.object(forInfoDictionaryKey: key) as? String)
    #expect(!english.isEmpty)
    for language in ["es", "fr", "de"] {
      let url = try #require(Bundle.main.url(forResource: language, withExtension: "lproj"))
      let text = try #require(Bundle(url: url)).localizedString(forKey: key, value: nil, table: "InfoPlist")
      #expect(text != key && text != english, "\(language)")
    }
  }

  @Test func theOfferAndSettingsRowsFollowThePermission() async {
    let heights = await [CalendarAccess.notAsked, .denied, .granted].asyncMap { status -> [CGFloat] in
      let calendar = MeetingCalendar(reader: FakeCalendarReader(status), notificationCenter: center)
      await calendar.refresh(at: now)
      return [
        height(CalendarOffer(calendar: calendar)), height(CalendarAccessRow(calendar: calendar)),
        height(CalendarOffer(calendar: calendar), [SettingKey.calendarOfferDismissed: true]),
        height(CalendarOffer(calendar: calendar), [SettingKey.calendarEnabled: false]),
      ]
    }
    #expect(heights[0][0] > 60 && heights[0][1] > 40)
    #expect(heights[0][2] == 0 && heights[0][3] == 0)
    #expect(heights[1][0] == 0 && heights[1][1] > 40)
    #expect(heights[2] == [0, 0, 0, 0])
  }

  private func height(_ view: some View, _ overrides: [String: Any] = [:]) -> CGFloat {
    NSHostingView(
      rootView: view.frame(width: 300).zenThemed().defaultAppStorage(makeDefaults(overrides))
    ).fittingSize.height
  }
}

extension Array {
  fileprivate func asyncMap<T>(_ transform: (Element) async -> T) async -> [T] {
    var results: [T] = []
    for element in self { results.append(await transform(element)) }
    return results
  }
}
