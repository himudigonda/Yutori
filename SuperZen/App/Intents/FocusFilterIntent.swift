import AppIntents
import Foundation
import SuperZenCore

enum FocusFilterBehavior: String, AppEnum {
  case pause
  case eyes2020
  case pomodoro
  case deepWork
  case gentle

  static let typeDisplayRepresentation: TypeDisplayRepresentation = "SuperZen behavior"
  static let caseDisplayRepresentations: [FocusFilterBehavior: DisplayRepresentation] = [
    .pause: "Pause breaks",
    .eyes2020: "20-20-20",
    .pomodoro: "Pomodoro",
    .deepWork: "Deep work",
    .gentle: "Gentle",
  ]

  var filter: FocusFilter {
    FocusFilter(rawValue: rawValue) ?? .pause
  }
}

struct SuperZenFocusFilter: SetFocusFilterIntent {
  static let title: LocalizedStringResource = "Change SuperZen's breaks"
  static let description: IntentDescription? = "Pause breaks or switch to another preset while this Focus is on."

  @Parameter(title: "During this Focus")
  var behavior: FocusFilterBehavior?

  var displayRepresentation: DisplayRepresentation {
    guard let behavior, let shown = FocusFilterBehavior.caseDisplayRepresentations[behavior] else {
      return "No change"
    }
    return shown
  }

  @MainActor func perform() async throws -> some IntentResult {
    FocusFilterStore.set(behavior?.filter)
    return .result()
  }
}

@MainActor
enum FocusFilterStore {
  static func stored(in defaults: UserDefaults = .standard) -> FocusFilter? {
    guard defaults.bool(forKey: SettingKey.focusFiltersEnabled) else { return nil }
    return FocusFilter(rawValue: defaults.string(forKey: SettingKey.activeFocusFilter) ?? "")
  }

  static func set(_ filter: FocusFilter?, in defaults: UserDefaults = .standard) {
    let value = filter?.rawValue ?? ""
    guard defaults.string(forKey: SettingKey.activeFocusFilter) != value else { return }
    defaults.set(value, forKey: SettingKey.activeFocusFilter)
  }

  static func syncWithSystem(
    in defaults: UserDefaults = .standard,
    reading current: () async throws -> FocusFilter? = { try await SuperZenFocusFilter.current.behavior?.filter }
  ) async {
    set(try? await current(), in: defaults)
  }
}
