import AppKit
import Combine
import Foundation
import OSLog
import SuperZenCore

@MainActor
final class UpdateChecker: ObservableObject {
  enum State: Equatable {
    case idle
    case checking
    case upToDate
    case available(AvailableRelease)
    case failed
  }

  enum Installation: Equatable {
    case idle
    case installing
    case installed
    case failed
  }

  typealias Fetch = @Sendable (URLRequest) async throws -> (Data, URLResponse)

  static let shared = UpdateChecker()
  static let interval: Duration = .seconds(24 * 60 * 60)

  @Published private(set) var state = State.idle
  @Published private(set) var installation = Installation.idle

  private let defaults: UserDefaults
  private let currentVersion: String
  private let fetch: Fetch
  private let installer: UpdateInstaller
  private let openPage: (URL) -> Void
  private var schedule: Task<Void, Never>?

  init(
    defaults: UserDefaults = .standard,
    currentVersion: String = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "",
    fetch: @escaping Fetch = UpdateChecker.download,
    installer: UpdateInstaller = .live,
    openPage: @escaping (URL) -> Void = { NSWorkspace.shared.open($0) }
  ) {
    self.defaults = defaults
    self.currentVersion = currentVersion
    self.fetch = fetch
    self.installer = installer
    self.openPage = openPage
  }

  var availableRelease: AvailableRelease? {
    if case .available(let release) = state { return release }
    return nil
  }

  var checksAutomatically: Bool { defaults.bool(forKey: SettingKey.automaticUpdateChecks) }

  func check() async {
    guard state != .checking else { return }
    let known = availableRelease
    state = .checking
    do {
      guard let url = URL(string: ReleaseFeed.latest) else { throw ReleaseFeed.Failure.unreadable }
      var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
      request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
      request.setValue("SuperZen", forHTTPHeaderField: "User-Agent")
      let (data, response) = try await fetch(request)
      guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw ReleaseFeed.Failure.unreadable }
      let release = try ReleaseFeed.newerRelease(in: data, than: currentVersion)
      state = release.map(State.available) ?? .upToDate
    } catch {
      state = known.map(State.available) ?? .failed
    }
  }

  func install() async {
    guard let release = availableRelease, installation != .installing, installation != .installed else { return }
    installation = .installing
    do {
      try await installer.install(release)
      installation = .installed
    } catch {
      Logger(subsystem: "com.himudigonda.SuperZen", category: "Update")
        .error("Install refused: \(String(describing: error), privacy: .public)")
      installation = .failed
      openPage(release.page)
    }
  }

  func startAutomaticChecks() {
    schedule?.cancel()
    schedule = Task { [weak self] in
      while !Task.isCancelled {
        guard let self else { return }
        if self.checksAutomatically { await self.check() }
        do { try await Task.sleep(for: Self.interval) } catch { return }
      }
    }
  }

  nonisolated static func download(_ request: URLRequest) async throws -> (Data, URLResponse) {
    let session = URLSession(configuration: .ephemeral)
    defer { session.finishTasksAndInvalidate() }
    return try await session.data(for: request)
  }

  nonisolated static func downloadFile(_ request: URLRequest, to destination: URL) async throws -> URLResponse {
    let session = URLSession(configuration: .ephemeral)
    defer { session.finishTasksAndInvalidate() }
    let (file, response) = try await session.download(for: request, delegate: TrustedRedirects())
    try FileManager.default.moveItem(at: file, to: destination)
    return response
  }
}

nonisolated private final class TrustedRedirects: NSObject, URLSessionTaskDelegate {
  func urlSession(
    _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
    newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void
  ) {
    guard let url = request.url, UpdateInstaller.trusts(url) else { return completionHandler(nil) }
    completionHandler(request)
  }
}
