import SuperZenCore
import SwiftUI

struct BreakBannerView: View {
  @EnvironmentObject var stateManager: StateManager

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: ZenRadius.xl, style: .continuous)
    let copy = stateManager.breakOverlayCopy
    HStack(spacing: ZenSpacing.md) {
      VStack(alignment: .leading, spacing: ZenSpacing.xxs) {
        if let step = stateManager.guide?.step {
          HStack(spacing: ZenSpacing.sm) {
            label(step.title)
            Spacer(minLength: 0)
            clock(ZenFont.titleSmall)
          }
          Text(step.text)
            .font(ZenFont.bodySmall)
            .foregroundStyle(ZenColor.onSurface)
            .lineLimit(2, reservesSpace: true)
            .minimumScaleFactor(0.7)
        } else {
          if let kind = stateManager.menuBar.currentBreakKind { label(kind.title) }
          clock(ZenFont.ringTimer)
        }

        ZenLinearProgress(
          value: breakProgress, tint: .primary, track: .surfaceContainerHighest,
          height: ZenSpacing.xxs
        )
        .zenAnimation(.standard, value: breakProgress)
        .accessibilityHidden(true)
      }
      .frame(maxWidth: .infinity, alignment: .leading)

      if copy.showsLater {
        Button(action: { stateManager.postponeBreak() }) {
          Text("Snooze").lineLimit(1).minimumScaleFactor(0.6)
        }
        .buttonStyle(ZenButtonStyle(kind: .tonal, size: .small))
        .disabled(!copy.canPostpone)
        .accessibilityLabel(copy.laterAccessibilityLabel)
      }

      Button(action: { stateManager.skipBreak() }) {
        Text(copy.skipTitle).lineLimit(1).minimumScaleFactor(0.6)
      }
      .buttonStyle(ZenButtonStyle(kind: .filled, size: .small))
      .disabled(!copy.canSkip)
      .zenAnimation(.emphasized, value: copy.canSkip)
      .accessibilityLabel(copy.skipAccessibilityLabel)
    }
    .padding(.horizontal, ZenSpacing.lg)
    .frame(width: OverlayGeometry.bannerCardSize.width, height: OverlayGeometry.bannerCardSize.height)
    .background(ZenColor.surfaceContainerHigh, in: shape)
    .overlay(shape.strokeBorder(ZenColor.outlineVariant, lineWidth: 1))
    .zenElevation(.level3)
    .padding(.horizontal, OverlayGeometry.bannerInset.width)
    .padding(.vertical, OverlayGeometry.bannerInset.height)
    .accessibilityElement(children: .contain)
    .zenThemed()
    .environment(\.colorScheme, .dark)
  }

  private func label(_ title: String) -> some View {
    Text(title)
      .font(ZenFont.labelMedium)
      .foregroundStyle(ZenColor.onSurfaceVariant)
      .lineLimit(1)
      .minimumScaleFactor(0.8)
  }

  private func clock(_ font: Font) -> some View {
    Text(DurationFormat.clock(stateManager.timeRemaining))
      .font(font)
      .monospacedDigit()
      .foregroundStyle(ZenColor.onSurface)
      .lineLimit(1)
      .contentTransition(.numericText(countsDown: true))
      .accessibilityLabel(
        "\(SpokenTimeFormatter.spokenTime(stateManager.timeRemaining)) of break remaining")
  }

  private var breakProgress: Double {
    let total = stateManager.breakDuration
    guard total > 0 else { return 0 }
    return 1 - stateManager.timeRemaining / total
  }
}
