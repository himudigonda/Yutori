import Foundation

extension StateManager {
  static let shared = StateManager(
    store: AppRuntime.isHostingUnitTests ? nil : SessionFileStore.shared,
    startsAutomatically: !AppRuntime.isHostingUnitTests)
}
