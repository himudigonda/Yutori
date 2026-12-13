import Foundation

public struct Meeting: Codable, Equatable, Sendable {
  public var start: Date
  public var end: Date

  public init(start: Date, end: Date) {
    self.start = start
    self.end = end
  }

  func contains(_ moment: Date) -> Bool {
    moment.isAtOrAfter(start) && moment < end
  }
}

public struct CalendarSettings: Codable, Equatable, Sendable {
  public var enabled = true
  public var holdDuring = true
  public var breakBefore = true
  public var everyBusyEvent = false
  public var excludedCalendars: [String] = []

  public init() {}

  public func validated() -> CalendarSettings {
    var copy = self
    copy.excludedCalendars = Self.identifiers(fromCSV: Self.csv(from: excludedCalendars))
    return copy
  }

  public static func identifiers(fromCSV text: String) -> [String] {
    let parts = text.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
    return Array(Set(parts.filter { !$0.isEmpty })).sorted()
  }

  public static func csv(from identifiers: [String]) -> String {
    identifiers.joined(separator: ",")
  }
}

public struct CalendarEvent: Equatable, Sendable {
  public var calendarID: String
  public var start: Date
  public var end: Date
  public var isAllDay: Bool
  public var isBusy: Bool
  public var isDeclined: Bool
  public var isCancelled: Bool
  public var hasOtherPeople: Bool
  public var hasVideoLink: Bool

  public init(
    calendarID: String, start: Date, end: Date, isAllDay: Bool = false, isBusy: Bool = true,
    isDeclined: Bool = false, isCancelled: Bool = false, hasOtherPeople: Bool = false, hasVideoLink: Bool = false
  ) {
    self.calendarID = calendarID
    self.start = start
    self.end = end
    self.isAllDay = isAllDay
    self.isBusy = isBusy
    self.isDeclined = isDeclined
    self.isCancelled = isCancelled
    self.hasOtherPeople = hasOtherPeople
    self.hasVideoLink = hasVideoLink
  }
}

public enum MeetingFilter {
  public static let longestMeeting: TimeInterval = 4 * 3600

  private static let videoHosts = [
    "zoom.us/", "zoomgov.com/", "meet.google.com/", "teams.microsoft.com/", "teams.live.com/", "webex.com/",
    "whereby.com/", "facetime.apple.com/", "meet.jit.si/", "gotomeeting.com/", "gotomeet.me/", "bluejeans.com/",
    "chime.aws/", "app.slack.com/huddle/", "discord.gg/", "around.co/", "ringcentral.com/",
  ]

  public static func meetings(
    from events: [CalendarEvent], settings: CalendarSettings, at now: Date
  ) -> [Meeting] {
    guard settings.enabled else { return [] }
    let chosen = events.filter { isMeeting($0, settings: settings) && now < $0.end }
      .sorted { $0.start < $1.start }
    var merged: [Meeting] = []
    for event in chosen {
      if let last = merged.last, event.start.isAtOrBefore(last.end) {
        merged[merged.count - 1].end = last.end.clamped(notBefore: event.end)
      } else {
        merged.append(Meeting(start: event.start, end: event.end))
      }
    }
    return merged
  }

  static func isMeeting(_ event: CalendarEvent, settings: CalendarSettings) -> Bool {
    let length = event.end.timeIntervalSince(event.start)
    guard !event.isAllDay, event.isBusy, !event.isDeclined, !event.isCancelled, length > 0, length <= longestMeeting,
      !settings.excludedCalendars.contains(event.calendarID)
    else { return false }
    return settings.everyBusyEvent || event.hasOtherPeople || event.hasVideoLink
  }

  public static func hasVideoLink(in texts: [String?]) -> Bool {
    texts.contains { text in
      guard let text = text?.lowercased() else { return false }
      return videoHosts.contains(where: text.contains)
    }
  }
}
