import Foundation
import Testing

@testable import YutoriCore

private func parse(_ text: String) -> RemoteCommand? {
  let fromString = RemoteCommand(string: text)
  if let url = URL(string: text) { #expect(RemoteCommand(url: url) == fromString) }
  return fromString
}

@Suite struct RemoteCommandTests {
  @Test func parsesEveryDocumentedCommand() {
    #expect(parse("yutori://start-break") == .startBreak)
    #expect(parse("yutori://skip") == .skip)
    #expect(parse("yutori://pause") == .pause(minutes: nil))
    #expect(parse("yutori://pause?minutes=15") == .pause(minutes: 15))
    #expect(parse("yutori://resume") == .resume)
    #expect(parse("yutori://postpone") == .postpone)
  }

  @Test func pauseMinutesAcceptTheWholeRangeAndNothingOutsideIt() {
    for minutes in RemoteCommand.pauseMinutesRange {
      #expect(parse("yutori://pause?minutes=\(minutes)") == .pause(minutes: minutes))
    }
    #expect(parse("yutori://pause?minutes=0") == nil)
    #expect(parse("yutori://pause?minutes=481") == nil)
    #expect(parse("yutori://pause?minutes=1000") == nil)
    #expect(parse("yutori://pause?minutes=99999999999999999999") == nil)
  }

  @Test(arguments: [
    "yutori://pause?minutes=-1",
    "yutori://pause?minutes=1e9",
    "yutori://pause?minutes=abc",
    "yutori://pause?minutes=",
    "yutori://pause?minutes=+5",
    "yutori://pause?minutes=05",
    "yutori://pause?minutes=5.0",
    "yutori://pause?minutes=%35",
    "yutori://pause?minutes=5%20",
    "yutori://pause?minutes=%EF%BC%95",
    "yutori://pause?minutes=5&minutes=6",
    "yutori://pause?minutes=5&extra=1",
    "yutori://pause?extra=1&minutes=5",
    "yutori://pause?minute=5",
    "yutori://pause?Minutes=5",
    "yutori://pause?minutes=5&",
    "yutori://pause?&minutes=5",
    "yutori://pause?",
    "yutori://pause?5",
    "yutori://pause?minutes=5#frag",
  ])
  func hostilePauseQueriesAreRejected(text: String) {
    #expect(parse(text) == nil)
  }

  @Test(arguments: [
    "yutori://pause/x",
    "yutori://pause/",
    "yutori://skip/",
    "yutori://skip/extra",
    "yutori://skip/../pause",
    "yutori://start-break/now",
    "yutori:///skip",
    "yutori://",
    "yutori:",
    "yutori:skip",
    "yutori://skip#fragment",
    "yutori://skip?now=1",
    "yutori://skip?",
    "yutori://resume?minutes=5",
    "yutori://start-break?minutes=5",
    "yutori://postpone?minutes=5",
    "yutori://user@skip",
    "yutori://skip:80",
    "yutori://skip@evil.example",
    "yutori://evil.example@skip",
    "yutori://skip.evil.example",
    "yutori://skip%00",
    "yutori://%73kip",
    "yutori://skip%20",
    " yutori://skip",
  ])
  func structuralAbuseIsRejected(text: String) {
    #expect(parse(text) == nil)
  }

  @Test(arguments: [
    "YUTORI://skip",
    "Yutori://skip",
    "yutori://Skip",
    "yutori://SKIP",
    "yutori://Start-Break",
    "yutori://PAUSE?minutes=5",
    "yutori://Resume",
    "yutori://POSTPONE",
  ])
  func matchingIsCaseSensitive(text: String) {
    #expect(parse(text) == nil)
  }

  @Test(arguments: [
    "http://skip",
    "https://skip",
    "yutori2://skip",
    "xyutori://skip",
    "file:///skip",
    "javascript:skip",
    "yutori+x://skip",
  ])
  func otherSchemesAreRejected(text: String) {
    #expect(parse(text) == nil)
  }

  @Test(arguments: [
    "yutori://settings",
    "yutori://set?workDuration=1",
    "yutori://quit",
    "yutori://open",
    "yutori://start",
    "yutori://start_break",
    "yutori://unknown",
    "yutori://pause-forever",
    "yutori://pause,skip",
  ])
  func unknownHostsAreRejected(text: String) {
    #expect(parse(text) == nil)
  }

  @Test func stringInitialiserAppliesTheSameRules() {
    #expect(RemoteCommand(string: "yutori://skip") == .skip)
    #expect(RemoteCommand(string: "yutori://skip\n") == nil)
    #expect(RemoteCommand(string: "") == nil)
  }

  @Test func urlStringRoundTripsEveryValidCommand() {
    var commands: [RemoteCommand] = [.startBreak, .skip, .pause(minutes: nil), .resume, .postpone]
    commands += RemoteCommand.pauseMinutesRange.map { .pause(minutes: $0) }
    for command in commands {
      #expect(parse(command.urlString) == command)
    }
  }

  @Test func schemeConstantMatchesTheParsedPrefix() {
    #expect(RemoteCommand.scheme == "yutori")
    #expect(RemoteCommand.startBreak.urlString == "yutori://start-break")
    #expect(RemoteCommand.pause(minutes: 480).urlString == "yutori://pause?minutes=480")
  }

  @Test func linksMadeForSuperZenStillWork() {
    #expect(parse("superzen://start-break") == .startBreak)
    #expect(parse("superzen://pause?minutes=30") == .pause(minutes: 30))
    #expect(parse("superzen://pause?minutes=0") == nil)
    #expect(parse("superzenx://skip") == nil)
  }
}
