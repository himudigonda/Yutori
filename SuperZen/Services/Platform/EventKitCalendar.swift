import EventKit
import SuperZenCore

nonisolated enum CalendarAccess: Equatable, Sendable {
  case notAsked
  case granted
  case denied
}

nonisolated struct CalendarChoice: Equatable, Identifiable, Sendable {
  let id: String
  let title: String
  let account: String
}

nonisolated protocol CalendarReading: Sendable {
  func access() async -> CalendarAccess
  func requestAccess() async -> Bool
  func calendars() async -> [CalendarChoice]
  func events(from start: Date, to end: Date) async -> [CalendarEvent]
}

actor EventKitCalendar: CalendarReading {
  private let store = EKEventStore()
  private var wasGranted = EKEventStore.authorizationStatus(for: .event) == .fullAccess

  func access() -> CalendarAccess {
    switch EKEventStore.authorizationStatus(for: .event) {
    case .fullAccess:
      if !wasGranted { store.reset() }
      wasGranted = true
      return .granted
    case .notDetermined:
      wasGranted = false
      return .notAsked
    default:
      wasGranted = false
      return .denied
    }
  }

  func requestAccess() async -> Bool {
    guard (try? await store.requestFullAccessToEvents()) == true else { return false }
    return access() == .granted
  }

  func calendars() -> [CalendarChoice] {
    store.calendars(for: .event)
      .map { CalendarChoice(id: $0.calendarIdentifier, title: $0.title, account: $0.source?.title ?? "") }
      .sorted { ($0.account, $0.title, $0.id) < ($1.account, $1.title, $1.id) }
  }

  func events(from start: Date, to end: Date) -> [CalendarEvent] {
    let predicate = store.predicateForEvents(withStart: start, end: end, calendars: nil)
    return store.events(matching: predicate).map(Self.describe)
  }

  private static func describe(_ event: EKEvent) -> CalendarEvent {
    let attendees = event.attendees ?? []
    return CalendarEvent(
      calendarID: event.calendar?.calendarIdentifier ?? "",
      start: event.startDate,
      end: event.endDate,
      isAllDay: event.isAllDay,
      isBusy: event.availability != .free,
      isDeclined: attendees.contains { $0.isCurrentUser && $0.participantStatus == .declined },
      isCancelled: event.status == .canceled,
      hasOtherPeople: attendees.contains {
        !$0.isCurrentUser && $0.participantType != .room && $0.participantType != .resource
      },
      hasVideoLink: MeetingFilter.hasVideoLink(in: [event.url?.absoluteString, event.location, event.notes]))
  }
}
