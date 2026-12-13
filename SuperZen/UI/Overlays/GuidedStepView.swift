import SuperZenCore
import SwiftUI

extension GuidedStep {
  var title: String { String(localized: String.LocalizationValue(englishTitle)) }
  var text: String { String(localized: String.LocalizationValue(englishText)) }
  var announcement: String { "\(title). \(text)" }

  var symbolName: String {
    switch self {
    case .shoulderRolls: return "figure.cooldown"
    case .reachUp: return "figure.arms.open"
    case .neckTilts: return "figure.mind.and.body"
    case .sideBend: return "figure.flexibility"
    case .wristStretch: return "hand.raised.fingers.spread.fill"
    case .calfRaises: return "figure.stand"
    case .openChest: return "figure.yoga"
    case .shortWalk: return "figure.walk"
    case .lookFar: return "binoculars.fill"
    case .palming: return "eye.slash.fill"
    case .nearFar: return "arrow.up.left.and.arrow.down.right"
    case .slowBlinks: return "eye.fill"
    case .longExhale: return "wind"
    case .boxBreathing: return "square.dashed"
    }
  }
}

extension GuideStyle {
  var title: String {
    switch self {
    case .mixed: return String(localized: "A bit of everything", comment: "Guided break content option")
    case .stretch: return String(localized: "Stretching", comment: "Guided break content option")
    case .eyes: return String(localized: "Eye rest", comment: "Guided break content option")
    case .breathing: return String(localized: "Breathing", comment: "Guided break content option")
    }
  }
}

extension BreathPhase {
  var title: String {
    switch self {
    case .inhale: return String(localized: "Breathe in", comment: "Breathing step cue")
    case .holdIn, .holdOut: return String(localized: "Hold", comment: "Breathing step cue")
    case .exhale: return String(localized: "Breathe out", comment: "Breathing step cue")
    }
  }
}

struct GuidedStepView: View {
  let moment: GuidedMoment
  let onNext: () -> Void

  var body: some View {
    VStack(spacing: ZenSpacing.md) {
      HStack(spacing: ZenSpacing.lg) {
        badge
        VStack(alignment: .leading, spacing: ZenSpacing.xxs) {
          Text(moment.step.title)
            .font(ZenFont.headlineSmall)
            .foregroundStyle(ZenColor.overlayText)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
          Text(moment.step.text)
            .font(ZenFont.bodyLarge)
            .foregroundStyle(ZenColor.overlayTextSecondary)
            .lineLimit(2, reservesSpace: true)
            .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
      }
      .accessibilityElement(children: .combine)

      HStack(spacing: ZenSpacing.md) {
        Text("Step \(moment.index + 1) of \(moment.count)")
          .font(ZenFont.labelLarge)
          .foregroundStyle(ZenColor.overlayTextSecondary)
        Spacer(minLength: 0)
        if !moment.isLast {
          Button(action: onNext) {
            Label(String(localized: "Next step", comment: "Guided break button"), systemImage: "chevron.forward")
              .font(ZenFont.labelLarge)
              .foregroundStyle(ZenColor.overlayText)
          }
          .buttonStyle(ZenButtonStyle(kind: .text, size: .small))
        }
      }
    }
    .padding(ZenSpacing.lg)
    .frame(maxWidth: ZenOverlayMetrics.guideWidth)
    .background(ZenColor.overlayControl, in: RoundedRectangle(cornerRadius: ZenRadius.xl, style: .continuous))
    .id(moment.index)
    .transition(.opacity)
    .zenAnimation(.standard, value: moment.index)
  }

  @ViewBuilder private var badge: some View {
    if let breath = moment.step.breath {
      BreathingBadge(moment: breath.moment(at: moment.elapsed))
    } else {
      Image(systemName: moment.step.symbolName)
        .font(ZenFont.heroIcon)
        .foregroundStyle(ZenColor.overlayText)
        .frame(width: ZenOverlayMetrics.guideBadge, height: ZenOverlayMetrics.guideBadge)
        .accessibilityHidden(true)
    }
  }
}

private struct BreathingBadge: View {
  let moment: BreathMoment
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    ZStack {
      Circle().fill(ZenColor.overlayTrack)
      Circle()
        .fill(ZenColor.overlayControl)
        .scaleEffect(reduceMotion ? 1 : 0.5 + 0.5 * moment.fullness)
        .animation(reduceMotion ? nil : .linear(duration: 1), value: moment.fullness)
      Text(moment.phase.title)
        .font(ZenFont.labelMedium)
        .foregroundStyle(ZenColor.overlayText)
        .multilineTextAlignment(.center)
        .lineLimit(2)
        .minimumScaleFactor(0.7)
        .padding(ZenSpacing.xxs)
    }
    .frame(width: ZenOverlayMetrics.guideBadge, height: ZenOverlayMetrics.guideBadge)
    .accessibilityHidden(true)
  }
}
