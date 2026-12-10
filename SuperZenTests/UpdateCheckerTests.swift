import Foundation
import SuperZenCore
import Testing

@testable import SuperZen

@MainActor
struct UpdateCheckerTests {
  private actor Server {
    private(set) var requests: [URLRequest] = []
    private var answers: [(status: Int, tag: String?)]

    init(_ answers: [(status: Int, tag: String?)]) {
      self.answers = answers
    }

    func answer(_ request: URLRequest) throws -> (Data, URLResponse) {
      requests.append(request)
      let next = answers.isEmpty ? (status: 500, tag: nil) : answers.removeFirst()
      guard let tag = next.tag else { throw URLError(.notConnectedToInternet) }
      let body = try JSONSerialization.data(withJSONObject: [
        "tag_name": tag, "html_url": ReleaseFeed.pagePrefix + "tag/\(tag)",
      ])
      let response = HTTPURLResponse(url: request.url!, statusCode: next.status, httpVersion: nil, headerFields: nil)!
      return (body, response)
    }
  }

  private func makeChecker(_ server: Server, defaults: UserDefaults = TestDefaults.make()) -> UpdateChecker {
    SettingKey.registerDefaults(in: defaults)
    return UpdateChecker(defaults: defaults, currentVersion: "0.1.1") { try await server.answer($0) }
  }

  @Test func aCheckSendsOneAnonymousRequestForTheLatestRelease() async throws {
    let server = Server([(200, "v0.2.0")])
    let checker = makeChecker(server)
    await checker.check()

    #expect(checker.availableRelease?.version == "0.2.0")
    let requests = await server.requests
    let request = try #require(requests.first)
    #expect(requests.count == 1)
    #expect(request.url?.absoluteString == ReleaseFeed.latest)
    #expect(request.value(forHTTPHeaderField: "User-Agent") == "SuperZen")
    #expect(request.httpBody == nil)
    #expect(request.url?.query == nil)
  }

  @Test func theSameVersionMeansUpToDate() async {
    let checker = makeChecker(Server([(200, "v0.1.1")]))
    await checker.check()
    #expect(checker.state == .upToDate)
  }

  @Test(arguments: [403, 404, 500])
  func anErrorStatusIsReportedAsAFailureEvenWithAReadableBody(_ status: Int) async {
    let checker = makeChecker(Server([(status, "v9.0.0")]))
    await checker.check()
    #expect(checker.state == .failed)
    #expect(checker.availableRelease == nil)
  }

  @Test func goingOfflineKeepsAnUpdateThatWasAlreadyFound() async {
    let checker = makeChecker(Server([(200, "v0.2.0"), (200, nil)]))
    await checker.check()
    await checker.check()
    #expect(checker.availableRelease?.version == "0.2.0")
  }

  @Test func nothingIsRequestedUntilTheUserTurnsChecksOn() async throws {
    let server = Server([(200, "v0.2.0")])
    let checker = makeChecker(server)
    #expect(!checker.checksAutomatically)
    checker.startAutomaticChecks()
    try await Task.sleep(for: .milliseconds(100))
    #expect(await server.requests.isEmpty)
    #expect(checker.state == .idle)
  }

  @Test func automaticChecksAskOnceAtLaunch() async throws {
    let server = Server([(200, "v0.2.0")])
    let defaults = TestDefaults.make()
    defaults.set(true, forKey: SettingKey.automaticUpdateChecks)
    let checker = makeChecker(server, defaults: defaults)
    checker.startAutomaticChecks()
    for _ in 0..<100 where checker.availableRelease == nil { try await Task.sleep(for: .milliseconds(10)) }
    #expect(checker.availableRelease?.version == "0.2.0")
    #expect(await server.requests.count == 1)
  }

  @Test(arguments: [
    UpdateChecker.State.idle, .checking, .upToDate, .failed,
    .available(AvailableRelease(version: "9.9.9", page: URL(fileURLWithPath: "/"))),
  ])
  func everyStateHasItsOwnDescription(_ state: UpdateChecker.State) {
    #expect(!UpdateRows.status(state).isEmpty)
    if case .available(let release) = state { #expect(UpdateRows.status(state).contains(release.version)) }
  }
}

struct NetworkSurfaceTests {
  private static let sources = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent()
    .deletingLastPathComponent()

  @Test func onlyTheUpdateCheckerCanReachTheNetwork() throws {
    let networking = try NSRegularExpression(
      pattern: #"\bURLSession\b|\bNWConnection\b|^import Network\b|\bCFSocket|contentsOf: *URL\(string"#,
      options: .anchorsMatchLines)
    var offenders: [String] = []
    var scanned = 0
    for folder in ["SuperZen", "Packages/SuperZenCore/Sources"] {
      let root = Self.sources.appendingPathComponent(folder)
      let enumerator = try #require(FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil))
      for case let url as URL in enumerator where url.pathExtension == "swift" {
        scanned += 1
        let text = try String(contentsOf: url, encoding: .utf8)
        if networking.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil {
          offenders.append(url.lastPathComponent)
        }
      }
    }
    #expect(scanned > 50)
    #expect(offenders == ["UpdateChecker.swift"])
  }
}
