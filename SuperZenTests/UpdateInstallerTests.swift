import Foundation
import SuperZenCore
import Testing

@testable import SuperZen

private nonisolated struct Scenario: Sendable, CustomTestStringConvertible {
  var name: String
  var refusal: UpdateInstaller.Refusal?
  var source = ReleaseFeed.downloadPrefix + "v0.2.0/SuperZen-0.2.0.dmg"
  var finalURL = "https://release-assets.githubusercontent.com/SuperZen.dmg"
  var status = 200
  var runningTeam = "TEAM1"
  var stagedTeam = "TEAM1"
  var identifier = "com.example.SuperZen"
  var version = "0.2.0"
  var hasApp = true
  var minimumSystem = "15.0"
  var failing = ""

  var testDescription: String { name }
}

private nonisolated func fakeRunner(_ scenario: Scenario, installed: URL) -> UpdateInstaller.Run {
  { tool, arguments in
    let step = URL(fileURLWithPath: tool).lastPathComponent + " " + (arguments.first ?? "")
    if step == scenario.failing { return CommandResult(status: 1, output: "") }
    let files = FileManager.default
    if step == "codesign --verify", let pin = arguments.first(where: { $0.hasPrefix("-R=") }) {
      return CommandResult(status: pin.contains("\"\(scenario.stagedTeam)\"") ? 0 : 3, output: "")
    }
    switch step {
    case "codesign -dv":
      let team = arguments.last == installed.path ? scenario.runningTeam : scenario.stagedTeam
      return CommandResult(status: 0, output: "Identifier=x\nTeamIdentifier=\(team)\n")
    case "hdiutil attach" where scenario.hasApp:
      let contents = URL(fileURLWithPath: arguments[5]).appendingPathComponent("SuperZen.app/Contents")
      try files.createDirectory(at: contents, withIntermediateDirectories: true)
      let info = [
        "CFBundleIdentifier": scenario.identifier, "CFBundleShortVersionString": scenario.version,
        "LSMinimumSystemVersion": scenario.minimumSystem,
      ]
      try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
        .write(to: contents.appendingPathComponent("Info.plist"))
    case let copy where copy.hasPrefix("ditto "):
      try files.copyItem(atPath: arguments[0], toPath: arguments[1])
    default: break
    }
    return CommandResult(status: 0, output: "")
  }
}

@MainActor
struct UpdateInstallerTests {
  private func makeInstalledApp() throws -> URL {
    let app = FileManager.default.temporaryDirectory
      .appendingPathComponent("SuperZenTests-\(UUID().uuidString)/SuperZen.app")
    try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)
    try Data("old".utf8).write(to: app.appendingPathComponent("marker"))
    return app
  }

  private func makeInstaller(_ scenario: Scenario, app: URL) -> UpdateInstaller {
    let runner = fakeRunner(scenario, installed: app)
    return UpdateInstaller(
      bundle: app,
      bundleIdentifier: "com.example.SuperZen",
      download: { request, _ in
        let url = URL(string: scenario.finalURL) ?? request.url ?? app
        return HTTPURLResponse(url: url, statusCode: scenario.status, httpVersion: nil, headerFields: nil)
          ?? URLResponse()
      },
      run: { tool, arguments in
        if scenario.failing == "ditto", tool.hasSuffix("ditto") { return CommandResult(status: 1, output: "") }
        return try await runner(tool, arguments)
      },
      replace: { _ = try FileManager.default.replaceItemAt($0, withItemAt: $1) },
      relaunch: { _ in })
  }

  private func release(_ source: String?) -> AvailableRelease {
    AvailableRelease(
      version: "0.2.0", page: URL(fileURLWithPath: "/page"), download: source.flatMap(URL.init(string:)))
  }

  private func isUntouched(_ app: URL) -> Bool {
    FileManager.default.fileExists(atPath: app.appendingPathComponent("marker").path)
  }

  @Test(arguments: [
    Scenario(name: "other repo", refusal: .untrustedSource, source: "https://github.com/x/y/releases/download/a.dmg"),
    Scenario(
      name: "plain http", refusal: .untrustedSource,
      source: "http://github.com/himudigonda/SuperZen/releases/download/v0.2.0/SuperZen-0.2.0.dmg"),
    Scenario(name: "redirected off GitHub", refusal: .downloadFailed, finalURL: "https://evil.example/a.dmg"),
    Scenario(name: "redirected to http", refusal: .downloadFailed, finalURL: "http://github.com/a.dmg"),
    Scenario(name: "server error", refusal: .downloadFailed, status: 404),
    Scenario(name: "ad hoc running app", refusal: .unidentifiedRunningApp, runningTeam: "not set"),
    Scenario(name: "bad image", refusal: .unmountable, failing: "hdiutil attach"),
    Scenario(name: "no app in image", refusal: .missingApp, hasApp: false),
    Scenario(name: "copy failure", refusal: .copyFailed, failing: "ditto"),
    Scenario(name: "broken signature", refusal: .invalidSignature, failing: "codesign --verify"),
    Scenario(name: "not notarized", refusal: .rejectedByGatekeeper, failing: "spctl --assess"),
    Scenario(name: "other team", refusal: .teamMismatch, stagedTeam: "TEAM2"),
    Scenario(name: "other bundle", refusal: .bundleMismatch, identifier: "com.example.Other"),
    Scenario(name: "stale version", refusal: .versionMismatch, version: "0.1.0"),
    Scenario(name: "needs a newer macOS", refusal: .incompatibleSystem, minimumSystem: "99.0"),
  ])
  private func refusalLeavesTheInstalledApp(_ scenario: Scenario) async throws {
    let app = try makeInstalledApp()
    let installer = makeInstaller(scenario, app: app)
    let expected = try #require(scenario.refusal)
    let offered = release(scenario.source)
    await #expect(throws: expected) { try await installer.install(offered) }
    #expect(isUntouched(app))
  }

  @Test func aVerifiedAppReplacesTheInstalledOne() async throws {
    let app = try makeInstalledApp()
    let scenario = Scenario(name: "good")
    try await makeInstaller(scenario, app: app).install(release(scenario.source))
    #expect(!isUntouched(app))
    #expect(FileManager.default.fileExists(atPath: app.appendingPathComponent("Contents/Info.plist").path))
  }

  @Test func aRefusedInstallOpensTheReleasePage() async throws {
    let app = try makeInstalledApp()
    var opened: [URL] = []
    let payload: [String: Any] = ["tag_name": "v0.2.0", "html_url": ReleaseFeed.pagePrefix + "tag/v0.2.0"]
    let data = try JSONSerialization.data(withJSONObject: payload)
    let checker = UpdateChecker(
      defaults: TestDefaults.make(), currentVersion: "0.1.1",
      fetch: { request in
        let ok = HTTPURLResponse(url: request.url ?? app, statusCode: 200, httpVersion: nil, headerFields: nil)
        return (data, ok ?? URLResponse())
      },
      installer: makeInstaller(Scenario(name: "no asset"), app: app),
      openPage: { opened.append($0) })
    await checker.check()
    await checker.install()
    #expect(checker.installation == .failed)
    #expect(opened.map(\.absoluteString) == [ReleaseFeed.pagePrefix + "tag/v0.2.0"])
    #expect(isUntouched(app))
  }
}
