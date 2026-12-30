import SwiftData
import SwiftUI
import YutoriCore

struct MenuBarPopover: View {
  let stateManager: StateManager
  @StateObject private var weeklyReview = WeeklyReviewModel()
  @Environment(\.openWindow) private var openWindow
  @Environment(\.dismiss) private var dismiss
  @State private var isOnScreen = true
  @State private var feed = PopoverFeed()

  var body: some View {
    let moment = feed.moment(isOnScreen: isOnScreen, from: stateManager)
    VStack(alignment: .leading, spacing: ZenSpacing.md) {
      if moment.needsSetup {
        setupPrompt
      } else {
        PopoverSession(
          stateManager: stateManager, moment: moment, weeklyReview: weeklyReview, dismiss: { dismiss() },
          openWindow: openWindow)
      }
      UpdateNotice(checker: UpdateChecker.shared)
      ZenDivider()
      footer
    }
    .onAppear { refreshWeeklyReview() }
    .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
      refreshWeeklyReview()
    }
    .padding(ZenSpacing.lg)
    .frame(width: 340)
    .background(ZenColor.surfaceContainerLow, ignoresSafeAreaEdges: .all)
    .zenOverlayHost()
    .zenThemed()
    .zenAnimation(.standard, value: moment.menu.glyph)
    .background(WindowVisibilityReader { isOnScreen = $0 })
  }

  static func breakDetail(for menu: MenuBarSnapshot, lasting duration: TimeInterval) -> String {
    let summary = "\(menu.nextBreakKind.title), \(DurationFormat.compact(duration))"
    guard menu.isLongForWorkload else { return summary }
    return String(
      localized: "\(summary), after a lot of typing and clicking",
      comment: "Menu bar popover: why the next break is long, argument is like Long break, 5m")
  }

  private func refreshWeeklyReview() {
    weeklyReview.refreshNotice(in: YutoriApp.sharedModelContainer.mainContext)
  }

  private var setupPrompt: some View {
    InfoLine(
      title: "",
      value: String(localized: "Finish setting up", comment: "Menu bar popover title before onboarding is finished"),
      detail: String(
        localized: "Finish the short setup, then your breaks begin.",
        comment: "Menu bar popover text before onboarding is finished"))
  }

  private var footer: some View {
    HStack(spacing: 0) {
      Button {
        dismiss()
        MainWindow.open(openWindow)
      } label: {
        Label(
          String(localized: "Open Yutori", comment: "Menu bar popover footer action"),
          systemImage: "gearshape")
      }
      .keyboardShortcut(",")
      Spacer()
      Button(String(localized: "Quit", comment: "Menu bar popover footer action")) {
        NSApplication.shared.terminate(nil)
      }
      .keyboardShortcut("q")
    }
    .buttonStyle(ZenButtonStyle(kind: .text, size: .small))
    .padding(.horizontal, -ZenSpacing.xs)
    .padding(.vertical, -ZenSpacing.xxs)
  }
}

struct PopoverMoment {
  let menu: MenuBarSnapshot
  let needsSetup: Bool
  let nextBreakDuration: TimeInterval
  let snoozeDuration: TimeInterval
  let dayProgress: DayProgress?
  let now: Date

  @MainActor
  init(_ stateManager: StateManager) {
    var live = stateManager.menuBar
    live.remaining = stateManager.timeRemaining
    menu = live
    needsSetup = stateManager.needsSetup
    nextBreakDuration = stateManager.session.nextBreakDuration
    snoozeDuration = stateManager.session.settings.timer.snoozeDuration
    dayProgress = stateManager.dayProgressEnabled ? stateManager.dayProgress : nil
    now = stateManager.currentTime
  }
}

@MainActor
final class PopoverFeed {
  private var latest: PopoverMoment?

  func moment(isOnScreen: Bool, from stateManager: StateManager) -> PopoverMoment {
    if !isOnScreen, let latest { return latest }
    let moment = PopoverMoment(stateManager)
    latest = moment
    return moment
  }
}

private struct PopoverSession: View {
  let stateManager: StateManager
  let moment: PopoverMoment
  let weeklyReview: WeeklyReviewModel
  let dismiss: () -> Void
  let openWindow: OpenWindowAction

  private var menu: MenuBarSnapshot { moment.menu }

  @ViewBuilder var body: some View {
    header
    HStack(alignment: .center, spacing: ZenSpacing.lg) {
      ProgressRing(menu: menu)
      VStack(alignment: .leading, spacing: ZenSpacing.sm) {
        scheduleSummary
        if let progress = moment.dayProgress, !menu.isPaused, menu.glyph != .away, !menu.deferredByApp {
          DayProgressSummary(progress: progress)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    actions
    TodayStrip()
    CalendarOffer()
    WeeklyReviewNotice(model: weeklyReview) {
      UserDefaults.standard.set(PreferencesSection.insights.rawValue, forKey: ContentView.selectionKey)
      dismiss()
      MainWindow.open(openWindow)
    }
  }

  private var header: some View {
    ZenBadge(
      text: menu.glyph.title,
      tone: menu.isPaused ? .warning : .primary,
      systemImage: menu.glyph.symbolName
    )
    .accessibilityElement(children: .combine)
  }

  @ViewBuilder private var scheduleSummary: some View {
    if menu.deferredByApp {
      InfoLine(
        title: String(localized: "Next break", comment: "Menu bar popover label"),
        value: String(localized: "Waiting", comment: "Menu bar popover: the next break is deferred"),
        detail: String(
          localized: "Starts once your call or app is done.",
          comment: "Menu bar popover: why the next break is deferred"))
    } else if let nextBreak = menu.nextBreakAt {
      InfoLine(
        title: String(localized: "Next break", comment: "Menu bar popover label"),
        value: nextBreak.formatted(date: .omitted, time: .shortened),
        detail: timingDetail
          ?? MenuBarPopover.breakDetail(for: menu, lasting: moment.nextBreakDuration))
    } else if let kind = menu.currentBreakKind {
      InfoLine(
        title: String(localized: "Back to work at", comment: "Menu bar popover label during a break"),
        value: moment.now.addingTimeInterval(menu.remaining)
          .formatted(date: .omitted, time: .shortened),
        detail: kind.title)
    } else {
      InfoLine(
        title: String(localized: "Next break", comment: "Menu bar popover label"),
        value: String(localized: "On hold", comment: "Menu bar popover: no break scheduled"),
        detail: pausedDetail)
    }
  }

  private var timingDetail: String? {
    switch menu.timingReason {
    case .beforeMeeting(let start):
      let time = start.formatted(date: .omitted, time: .shortened)
      return String(
        localized: "Early, before your \(time) meeting",
        comment: "Menu bar popover: the next break was moved ahead of a meeting")
    case .afterMeeting:
      return String(
        localized: "Starts once your meeting ends.", comment: "Menu bar popover: a meeting holds the next break")
    case nil:
      return nil
    }
  }

  private var pausedDetail: String? {
    if menu.glyph == .away {
      return String(
        localized: "Counts as a break. Focus restarts when you return.",
        comment: "Menu bar popover banner while the user has stepped away")
    }
    guard menu.isPaused else { return nil }
    if let until = menu.pausedUntil {
      let time =
        Calendar.current.isDate(until, inSameDayAs: moment.now)
        ? until.formatted(date: .omitted, time: .shortened)
        : until.formatted(.dateTime.weekday(.abbreviated).hour().minute())
      return String(
        localized: "Paused until \(time)",
        comment: "Menu bar popover banner while paused on a timer")
    }
    switch menu.glyph {
    case .scheduleSleep:
      return String(
        localized: "Outside your focus hours. Resume to start a session anyway.",
        comment: "Menu bar popover banner while sleeping on schedule")
    case .focusFilter:
      return String(
        localized: "Back when your Focus ends. Resume to start a session anyway.",
        comment: "Menu bar popover banner while a macOS Focus paused Yutori")
    default:
      return String(
        localized: "Breaks and reminders are on hold until you resume.",
        comment: "Menu bar popover banner while paused")
    }
  }

  private var actions: some View {
    PopoverActions(
      stateManager: stateManager, menu: menu, snoozeDuration: moment.snoozeDuration, dismiss: dismiss)
  }
}

private struct InfoLine: View {
  let title: String
  let value: String
  let detail: String?

  var body: some View {
    VStack(alignment: .leading, spacing: ZenSpacing.xxs / 2) {
      if !title.isEmpty {
        Text(title)
          .font(ZenFont.bodySmall)
          .foregroundStyle(ZenColor.onSurfaceVariant)
      }
      Text(value)
        .font(ZenFont.titleSmall)
        .foregroundStyle(ZenColor.onSurface)
        .monospacedDigit()
      if let detail {
        Text(detail)
          .font(ZenFont.bodySmall)
          .foregroundStyle(ZenColor.onSurfaceVariant)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
    .accessibilityElement(children: .combine)
  }
}

struct ProgressRing: View {
  let menu: MenuBarSnapshot
  private let diameter: CGFloat = 112
  private let lineWidth: CGFloat = 7

  var body: some View {
    ZStack {
      ZenCircularProgress(
        value: menu.progress,
        lineWidth: lineWidth,
        tint: menu.isPaused ? ZenColor.onSurfaceVariant : ZenColor.primary
      )
      .zenAnimation(.gentle, value: menu.progress)
      VStack(spacing: 0) {
        Text(TimerStyle.clock.format(menu.remaining))
          .font(ZenFont.ringTimer)
          .foregroundStyle(menu.isPaused ? ZenColor.onSurfaceVariant : ZenColor.onSurface)
          .contentTransition(.numericText(countsDown: true))
          .lineLimit(1)
          .minimumScaleFactor(0.7)
        Text(menu.glyph.ringCaption)
          .font(ZenFont.bodySmall)
          .foregroundStyle(ZenColor.onSurfaceVariant)
          .lineLimit(1)
          .minimumScaleFactor(0.8)
      }
      .padding(.horizontal, lineWidth + ZenSpacing.xxs)
    }
    .frame(width: diameter, height: diameter)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(MenuBarLabelContent.spokenSummary(for: menu))
    .accessibilityValue(Text(menu.progress, format: .percent.precision(.fractionLength(0))))
  }
}

private struct DayProgressSummary: View {
  let progress: DayProgress

  var body: some View {
    VStack(alignment: .leading, spacing: ZenSpacing.xxs) {
      Text(String(localized: "Workday", comment: "Menu bar popover day progress label"))
        .font(ZenFont.bodySmall)
        .foregroundStyle(ZenColor.onSurfaceVariant)
      GeometryReader { proxy in
        ZStack(alignment: .leading) {
          Capsule().fill(ZenColor.outlineVariant)
          Capsule()
            .fill(ZenColor.primary)
            .frame(width: proxy.size.width * progress.fraction)
        }
      }
      .frame(height: ZenSpacing.xs)
      Text(
        String(
          localized:
            "\(DayProgressMetric.percentDone.label(for: progress)) done, \(DayProgressMetric.timeRemaining.label(for: progress)) left",
          comment: "Menu bar popover day progress detail")
      )
      .font(ZenFont.bodySmall)
      .foregroundStyle(ZenColor.onSurfaceVariant)
      .monospacedDigit()
    }
    .accessibilityElement(children: .combine)
  }
}
