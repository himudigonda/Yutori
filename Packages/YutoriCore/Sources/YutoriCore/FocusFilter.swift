import Foundation

public enum FocusFilter: Equatable, Sendable {
  case pause
  case preset(SettingsPreset)

  private static let pauseValue = "pause"

  public init?(rawValue: String) {
    if rawValue == Self.pauseValue {
      self = .pause
    } else if let preset = SettingsPreset(rawValue: rawValue) {
      self = .preset(preset)
    } else {
      return nil
    }
  }

  public var rawValue: String {
    switch self {
    case .pause: return Self.pauseValue
    case .preset(let preset): return preset.rawValue
    }
  }

  public func apply(to settings: Settings) -> Settings {
    switch self {
    case .pause:
      var copy = settings
      copy.pausedByFocus = true
      return copy
    case .preset(let preset):
      return preset.apply(to: settings).validated()
    }
  }
}

extension Reducer {
  mutating func enforceFocusFilter() -> Bool {
    guard state.settings.pausedByFocus else {
      state.focusFilterOverride = false
      guard case .paused(let pause) = state.phase, pause.reason == .focusFilter else { return false }
      resumeFromPause(pause)
      return true
    }
    switch state.phase {
    case .focus, .nudge, .naturalBreak, .wellness:
      guard !state.focusFilterOverride else { return false }
      pause(.focusFilter, at: now)
      return true
    case .paused, .onBreak:
      return false
    }
  }
}
