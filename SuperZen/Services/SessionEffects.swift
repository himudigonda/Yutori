import Foundation
import SuperZenCore

@MainActor
protocol SessionEffectPerforming: AnyObject {
  func perform(_ effect: SessionEffect, for manager: StateManager)
}

@MainActor
final class LiveSessionEffects: SessionEffectPerforming {
  private let overlays: OverlayCoordinator
  private let defaults: UserDefaults
  private let shortcuts: BreakShortcuts

  init(
    overlays: OverlayCoordinator? = nil, defaults: UserDefaults = .standard, shortcuts: BreakShortcuts? = nil
  ) {
    self.overlays = overlays ?? .shared
    self.defaults = defaults
    self.shortcuts = shortcuts ?? .shared
  }

  func perform(_ effect: SessionEffect, for manager: StateManager) {
    switch effect {
    case .showNudge:
      overlays.present(.nudge(manager), from: .live)
      presentAlertIfEnabled(for: manager)
    case .showBreak:
      presentBreak(for: manager)
    case .showGuideStep(let step):
      overlays.announceLive(step.announcement)
    case .showWellness(let kind, let duration):
      overlays.present(.wellness(kind), from: .live, for: duration)
    case .showReminder(let reminder, let duration):
      overlays.present(.reminder(reminder), from: .live, for: duration)
    case .hideOverlays:
      overlays.dismissLive()
    case .breakBegan(let kind):
      shortcuts.breakBegan(kind)
    case .breakFinished:
      shortcuts.breakFinished()
    case .play(let cue):
      SoundManager.shared.play(cue.soundEvent)
    case .telemetry(let event):
      TelemetryService.shared.record(event, at: manager.currentTime)
    }
  }

  private func presentBreak(for manager: StateManager) {
    let presentation = BreakPresentation(setting: defaults.string(forKey: SettingKey.breakPresentation))
      .effective(for: manager.difficulty)
    switch presentation {
    case .fullScreen: overlays.present(.breakScreen(manager), from: .live)
    case .banner: overlays.present(.breakBanner(manager), from: .live)
    }
  }

  private func presentAlertIfEnabled(for manager: StateManager) {
    guard defaults.bool(forKey: SettingKey.reminderEnabled) else { return }
    let position = defaults.string(forKey: SettingKey.alertPosition) ?? SettingsCatalog.alertPositionDefault
    let duration = defaults.double(forKey: SettingKey.reminderDuration)
    overlays.present(
      .alert(manager, AlertStyle(position: position, isPreview: false)), from: .live,
      for: duration > 0 ? duration : SettingsCatalog.reminderDurationDefault)
  }
}

extension SoundCue {
  var soundEvent: SoundManager.SoundEvent {
    switch self {
    case .breakStart: return .breakStart
    case .breakEnd: return .breakEnd
    case .nudge: return .nudge
    case .guideStep: return .guideStep
    }
  }
}
