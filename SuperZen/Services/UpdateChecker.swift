import Combine
import Foundation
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

  typealias Fetch = @Sendable (URLRequest) async throws -> (Data, URLResponse)

  static let shared = UpdateChecker()
  static let interval: Duration = .seconds(24 * 60 * 60)

  @Published private(set) var state = State.idle

  private let defaults: UserDefaults
  private let currentVersion: String
  private let fetch: Fetch
  private var schedule: Task<Void, Never>?

  init(
    defaults: UserDefaults = .standard,
    currentVersion: String = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "",
    fetch: @escaping Fetch = UpdateChecker.download
  ) {
    self.defaults = defaults
    self.currentVersion = currentVersion
    self.fetch = fetch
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
}
