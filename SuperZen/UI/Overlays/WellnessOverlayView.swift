import SuperZenCore
import SwiftUI

struct WellnessOverlayView: View {
  let type: AppStatus.WellnessType
  var affirmation = WellnessOverlayView.affirmation(custom: [])
  @AppStorage(SettingKey.dimScreenWellness) var dimScreenWellness = true

  private static let affirmations: [String] = [
    "You are making real progress. Keep going.",
    "Deep focus creates extraordinary results.",
    "Every minute of effort compounds over time.",
    "You have what it takes to crush this.",
    "Small wins lead to big victories. Stay the course.",
    "Your best work is ahead of you.",
    "Focused minds achieve great things.",
    "You are stronger than any distraction.",
    "Progress, not perfection. Keep moving forward.",
    "Your effort today builds your success tomorrow.",
    "Believe in the work. Believe in yourself.",
    "Stay patient. Stay consistent. Win.",
    "You showed up. That already makes you exceptional.",
    "One focused session at a time. You've got this.",
    "The work you do in quiet moments defines you.",
  ]

  static func affirmation(custom: [String]) -> String {
    custom.randomElement() ?? localizedAffirmation(affirmations.randomElement() ?? affirmations[0])
  }

  private static func localizedAffirmation(_ raw: String) -> String {
    String(
      localized: String.LocalizationValue(raw), comment: "Wellness overlay affirmation sentence")
  }

  var body: some View {
    VStack(spacing: ZenSpacing.xxl) {
      ZStack {
        Circle().fill(ZenPalette.wellnessContainer(type, scheme: .dark))
        Image(systemName: ZenPalette.wellnessSymbol(type))
          .font(ZenFont.overlayEmoji)
          .foregroundStyle(ZenPalette.wellnessOnContainer(type, scheme: .dark))
      }
      .frame(width: ZenOverlayMetrics.symbolBadge, height: ZenOverlayMetrics.symbolBadge)
      .accessibilityHidden(true)

      if type == .affirmation {
        Text(verbatim: affirmation)
          .font(ZenFont.overlayStatement)
          .foregroundStyle(ZenColor.overlayText)
          .multilineTextAlignment(.center)
          .lineLimit(4)
          .minimumScaleFactor(0.6)
      } else {
        Text(type.overlayTitle)
          .font(ZenFont.overlayTitle)
          .foregroundStyle(ZenColor.overlayText)
          .multilineTextAlignment(.center)
          .lineLimit(2)
          .minimumScaleFactor(0.6)
      }
    }
    .frame(maxWidth: ZenOverlayMetrics.contentMaxWidth)
    .padding(ZenSpacing.xxxl)
    .background {
      if !dimScreenWellness {
        RoundedRectangle(cornerRadius: ZenRadius.xxl, style: .continuous).fill(ZenColor.overlayScrim)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .overlayContentScale()
    .background {
      if dimScreenWellness {
        ZenBackgroundView(atmosphereColors: ZenPalette.wellnessAtmosphere(type))
        Rectangle().fill(ZenColor.overlayScrim).ignoresSafeArea()
      }
    }
    .zenThemed()
    .environment(\.colorScheme, .dark)
  }
}
