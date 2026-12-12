import Foundation
import OSLog
import SuperZenCore

@MainActor
protocol SessionStoring: AnyObject {
  func load() -> SessionSnapshot?
  func save(_ snapshot: SessionSnapshot)
}

@MainActor
final class SessionFileStore: SessionStoring {
  static let shared = SessionFileStore(
    url: URL.applicationSupportDirectory.appending(path: "SuperZen/session.json"))

  private static let logger = Logger(subsystem: "com.himudigonda.SuperZen", category: "SessionStore")
  private let url: URL

  init(url: URL) {
    self.url = url
  }

  func load() -> SessionSnapshot? {
    (try? Data(contentsOf: url)).flatMap(SessionSnapshot.decode)
  }

  func save(_ snapshot: SessionSnapshot) {
    do {
      try FileManager.default.createDirectory(
        at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
      try snapshot.encoded().write(to: url, options: .atomic)
    } catch {
      Self.logger.error("Could not save the session: \(error.localizedDescription, privacy: .public)")
    }
  }
}
