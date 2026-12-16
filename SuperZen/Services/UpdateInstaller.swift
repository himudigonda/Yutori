import AppKit
import Foundation
import SuperZenCore

nonisolated struct CommandResult: Sendable {
  let status: Int32
  let output: String
}

nonisolated struct UpdateInstaller: Sendable {
  enum Refusal: Error, Equatable {
    case untrustedSource
    case unsupportedLocation
    case unidentifiedRunningApp
    case downloadFailed
    case unmountable
    case missingApp
    case copyFailed
    case invalidSignature
    case rejectedByGatekeeper
    case teamMismatch
    case bundleMismatch
    case versionMismatch
    case incompatibleSystem
  }

  typealias Download = @Sendable (URLRequest, URL) async throws -> URLResponse
  typealias Run = @Sendable (String, [String]) async throws -> CommandResult
  typealias Replace = @Sendable (URL, URL) throws -> Void
  typealias Relaunch = @MainActor @Sendable (URL) throws -> Void

  var bundle: URL
  var bundleIdentifier: String
  var download: Download
  var run: Run
  var replace: Replace
  var relaunch: Relaunch

  static var live: UpdateInstaller {
    UpdateInstaller(
      bundle: Bundle.main.bundleURL,
      bundleIdentifier: Bundle.main.bundleIdentifier ?? "",
      download: { try await UpdateChecker.downloadFile($0, to: $1) },
      run: { try await Self.execute($0, $1) },
      replace: {
        _ = try FileManager.default.replaceItemAt(
          $0, withItemAt: $1, backupItemName: Self.backupName, options: .withoutDeletingBackupItem)
      },
      relaunch: { try Self.relaunchAfterExit($0) })
  }

  static let backupName = ".SuperZen-previous.app"

  static func trusts(_ url: URL) -> Bool {
    guard url.scheme == "https", let host = url.host() else { return false }
    return host == "github.com" || host.hasSuffix(".githubusercontent.com")
  }

  func install(_ release: AvailableRelease) async throws {
    guard let source = release.download, Self.trusts(source),
      source.absoluteString.hasPrefix(ReleaseFeed.downloadPrefix), !source.pathComponents.contains("..")
    else { throw Refusal.untrustedSource }
    guard bundle.pathExtension == "app", InstallLocation.of(bundleURL: bundle) == .supported else {
      throw Refusal.unsupportedLocation
    }
    guard let team = try await teamIdentifier(of: bundle), !bundleIdentifier.isEmpty else {
      throw Refusal.unidentifiedRunningApp
    }

    let files = FileManager.default
    let work = files.temporaryDirectory.appendingPathComponent("SuperZenUpdate-\(UUID().uuidString)")
    try files.createDirectory(at: work, withIntermediateDirectories: true)
    defer { try? files.removeItem(at: work) }

    let image = work.appendingPathComponent("SuperZen.dmg")
    let response = try await download(URLRequest(url: source), image)
    guard let http = response as? HTTPURLResponse, http.statusCode == 200, let final = http.url,
      Self.trusts(final)
    else { throw Refusal.downloadFailed }

    let staging = try files.url(
      for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: bundle, create: true)
    defer { try? files.removeItem(at: staging) }
    let staged = staging.appendingPathComponent(bundle.lastPathComponent)
    try await copyApp(from: image, mountingAt: work.appendingPathComponent("mount"), to: staged)

    try await verify(staged, version: release.version, team: team)
    try replace(bundle, staged)
    try await relaunch(bundle)
  }

  private func copyApp(from image: URL, mountingAt mount: URL, to staged: URL) async throws {
    let attach = ["attach", "-nobrowse", "-readonly", "-noautoopen", "-mountpoint", mount.path, image.path]
    guard try await run("/usr/bin/hdiutil", attach).status == 0 else { throw Refusal.unmountable }
    let copied: Result<Void, any Error>
    do {
      let app = mount.appendingPathComponent("SuperZen.app")
      let kind = try? FileManager.default.attributesOfItem(atPath: app.path)[.type] as? FileAttributeType
      guard kind == .typeDirectory else { throw Refusal.missingApp }
      guard try await run("/usr/bin/ditto", [app.path, staged.path]).status == 0 else { throw Refusal.copyFailed }
      copied = .success(())
    } catch {
      copied = .failure(error)
    }
    _ = try? await run("/usr/bin/hdiutil", ["detach", mount.path, "-force"])
    try copied.get()
  }

  private func verify(_ app: URL, version: String, team: String) async throws {
    guard try await run("/usr/bin/codesign", ["--verify", "--deep", "--strict", app.path]).status == 0 else {
      throw Refusal.invalidSignature
    }
    let publisher =
      "-R=anchor apple generic and identifier \"\(bundleIdentifier)\" and certificate leaf[subject.OU] = \"\(team)\""
    guard try await run("/usr/bin/codesign", ["--verify", publisher, app.path]).status == 0 else {
      throw Refusal.teamMismatch
    }
    guard try await run("/usr/sbin/spctl", ["--assess", "--type", "execute", app.path]).status == 0 else {
      throw Refusal.rejectedByGatekeeper
    }
    let plist = app.appendingPathComponent("Contents/Info.plist")
    let info = (try? Data(contentsOf: plist)).flatMap {
      try? PropertyListSerialization.propertyList(from: $0, format: nil) as? [String: Any]
    }
    guard info?["CFBundleIdentifier"] as? String == bundleIdentifier else { throw Refusal.bundleMismatch }
    guard info?["CFBundleShortVersionString"] as? String == version else { throw Refusal.versionMismatch }
    let minimum = info?["LSMinimumSystemVersion"] as? String ?? "0"
    let system = ProcessInfo.processInfo.operatingSystemVersion
    let current = "\(system.majorVersion).\(system.minorVersion).\(system.patchVersion)"
    guard minimum.compare(current, options: .numeric) != .orderedDescending else { throw Refusal.incompatibleSystem }
  }

  private func teamIdentifier(of app: URL) async throws -> String? {
    let result = try await run("/usr/bin/codesign", ["-dv", "--verbose=4", app.path])
    guard result.status == 0 else { return nil }
    let prefix = "TeamIdentifier="
    let line = result.output.split(separator: "\n").first { $0.hasPrefix(prefix) }
    let team = line.map { String($0.dropFirst(prefix.count)) }
    return team == "not set" || team?.isEmpty == true ? nil : team
  }

  @concurrent
  private static func execute(_ tool: String, _ arguments: [String]) async throws -> CommandResult {
    let process = Process()
    let pipe = Pipe()
    process.executableURL = URL(fileURLWithPath: tool)
    process.arguments = arguments
    process.standardOutput = pipe
    process.standardError = pipe
    try process.run()
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    return CommandResult(status: process.terminationStatus, output: String(bytes: data, encoding: .utf8) ?? "")
  }

  @MainActor
  private static func relaunchAfterExit(_ app: URL) throws {
    let waiter = Process()
    waiter.executableURL = URL(fileURLWithPath: "/bin/sh")
    waiter.arguments = [
      "-c",
      #"""
      while kill -0 "$0" 2>/dev/null; do sleep 0.2; done
      if /usr/bin/open "$1"; then rm -rf "$2"; elif [ -d "$2" ]; then rm -rf "$1"; mv "$2" "$1"; /usr/bin/open "$1"; fi
      """#,
      String(ProcessInfo.processInfo.processIdentifier), app.path,
      app.deletingLastPathComponent().appendingPathComponent(backupName).path,
    ]
    try waiter.run()
    NSApp.terminate(nil)
  }
}
