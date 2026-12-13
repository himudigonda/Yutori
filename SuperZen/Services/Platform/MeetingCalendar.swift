import AppKit
import Combine
import EventKit
import SuperZenCore

@MainActor
protocol MeetingProviding {
  func meetings(for settings: CalendarSettings, at now: Date) -> [Meeting]
}

struct NoMeetings: MeetingProviding {
  func meetings(for settings: CalendarSettings, at now: Date) -> [Meeting] { [] }
}

@MainActor
final class MeetingCalendar: ObservableObject, MeetingProviding {
  static let shared = MeetingCalendar(reader: EventKitCalendar())
  static let refreshInterval: TimeInterval = 300
  static let lookBehind = MeetingFilter.longestMeeting
  static let lookAhead: TimeInterval = 24 * 3600
  static let privacySettings = URL(
    string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Calendars")!

  @Published private(set) var access = CalendarAccess.notAsked
  @Published private(set) var calendars: [CalendarChoice] = []

  private let reader: any CalendarReading
  private var events: [CalendarEvent] = []
  private var lastRefresh: Date?
  private var refreshing: Task<Void, Never>?
  private var observers: Set<AnyCancellable> = []

  init(reader: any CalendarReading, notificationCenter: NotificationCenter = .default) {
    self.reader = reader
    notificationCenter.publisher(for: .EKEventStoreChanged)
      .receive(on: DispatchQueue.main)
      .sink { [weak self] _ in self?.lastRefresh = nil }
      .store(in: &observers)
    notificationCenter.publisher(for: NSApplication.didBecomeActiveNotification)
      .receive(on: DispatchQueue.main)
      .sink { [weak self] _ in self?.recheckRefusedAccess() }
      .store(in: &observers)
  }

  private func recheckRefusedAccess() {
    guard access == .denied else { return }
    Task { await refresh(at: Date()) }
  }

  func meetings(for settings: CalendarSettings, at now: Date) -> [Meeting] {
    guard settings.enabled else { return [] }
    refreshIfStale(at: now)
    guard access == .granted else { return [] }
    return MeetingFilter.meetings(from: events, settings: settings, at: now)
  }

  func refreshIfStale(at now: Date) {
    let age = lastRefresh.map { now.timeIntervalSince($0) }
    if let age, age >= 0, age < Self.refreshInterval { return }
    guard refreshing == nil else { return }
    lastRefresh = now
    refreshing = Task { [weak self] in
      await self?.refresh(at: now)
      self?.refreshing = nil
    }
  }

  func refresh(at now: Date) async {
    let current = await reader.access()
    var found: [CalendarEvent] = []
    var choices: [CalendarChoice] = []
    if current == .granted {
      found = await reader.events(
        from: now.addingTimeInterval(-Self.lookBehind), to: now.addingTimeInterval(Self.lookAhead))
      choices = await reader.calendars()
    }
    events = found
    if access != current { access = current }
    if calendars != choices { calendars = choices }
  }

  func requestAccess(at now: Date = Date()) async {
    if await reader.access() == .notAsked { _ = await reader.requestAccess() }
    await refresh(at: now)
    lastRefresh = now
  }

  func openPrivacySettings() {
    NSWorkspace.shared.open(Self.privacySettings)
  }
}
