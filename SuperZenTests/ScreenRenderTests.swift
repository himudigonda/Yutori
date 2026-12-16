import AppKit
import SuperZenCore
import SwiftData
import SwiftUI
import Testing

@testable import SuperZen

@MainActor
@Suite(.serialized)
struct ScreenRenderTests {
  private let container: ModelContainer

  init() throws {
    container = try TelemetryStore.makeInMemoryContainer()
  }

  private func makeDefaults(_ overrides: [String: Any] = [:]) -> UserDefaults {
    let defaults = TestDefaults.make("render")
    SettingKey.registerDefaults(in: defaults)
    defaults.set(true, forKey: SettingKey.hasCompletedOnboarding)
    for (key, value) in overrides { defaults.set(value, forKey: key) }
    return defaults
  }

  private func makeManager(_ overrides: [String: Any] = [:]) -> StateManager {
    StateManager(
      defaults: makeDefaults(overrides), clock: ManualClock(Date()), calendar: .current, activity: ScriptedActivity(),
      effects: RecordingEffects(), locker: FakeLocker(), hotkeyRegistrar: FakeHotkeyRegistrar(),
      startsAutomatically: false)
  }

  private func expectDrawn(
    _ view: some View, width: CGFloat, height: CGFloat, defaults: UserDefaults? = nil,
    sourceLocation: SourceLocation = #_sourceLocation
  ) async throws {
    for scheme in [
      NSAppearance.Name.aqua, .darkAqua, .accessibilityHighContrastAqua, .accessibilityHighContrastDarkAqua,
    ] {
      let size = CGSize(width: width, height: height)
      let root = view.frame(width: width, height: height)
        .zenOverlayHost()
        .zenThemed()
        .modelContainer(container)
        .defaultAppStorage(defaults ?? makeDefaults())
      let host = NSHostingView(rootView: root)
      host.frame = CGRect(origin: .zero, size: size)
      let window = NSWindow(
        contentRect: CGRect(origin: CGPoint(x: -30000, y: -30000), size: size), styleMask: [.borderless],
        backing: .buffered, defer: false)
      window.isReleasedWhenClosed = false
      window.appearance = NSAppearance(named: scheme)
      window.contentView = host
      window.orderFrontRegardless()
      try await Task.sleep(for: .milliseconds(120))
      host.layoutSubtreeIfNeeded()
      let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds), sourceLocation: sourceLocation)
      host.cacheDisplay(in: host.bounds, to: bitmap)
      #expect(distinctColours(in: bitmap) > 1, "nothing was drawn", sourceLocation: sourceLocation)
      window.contentView = nil
      window.close()
    }
  }

  private func distinctColours(in bitmap: NSBitmapImageRep) -> Int {
    var seen: Set<String> = []
    for x in stride(from: 0, to: bitmap.pixelsWide, by: 7) {
      for y in stride(from: 0, to: bitmap.pixelsHigh, by: 7) {
        guard let colour = bitmap.colorAt(x: x, y: y) else { continue }
        seen.insert(colour.description)
        if seen.count > 1 { return seen.count }
      }
    }
    return seen.count
  }

  private func seedHistory(now: Date = Date()) throws {
    let context = container.mainContext
    for day in 0..<8 {
      let start = now.addingTimeInterval(-Double(day) * 86_400 - 5_400)
      let session = UUID()
      context.insertRecord(
        .activity(
          ActivityInterval(sessionID: session, kind: .active, start: start, end: start.addingTimeInterval(1_200))))
      context.insertRecord(
        .activity(
          ActivityInterval(
            sessionID: session, kind: .idle, start: start.addingTimeInterval(1_200),
            end: start.addingTimeInterval(1_500))))
      for (index, result) in [BreakResult.completed, .skipped, .natural].enumerated() {
        let end = start.addingTimeInterval(1_600 + Double(index) * 300)
        context.insertRecord(
          .breakTaken(
            BreakRecord(kind: .short, result: result, start: end.addingTimeInterval(-20), end: end, planned: 20)))
      }
      for kind in WellnessKind.allCases {
        context.insertRecord(.wellness(WellnessRecord(kind: kind, at: start, completed: day.isMultiple(of: 2))))
      }
      context.insert(
        WorkBlockAppUsage(
          blockID: session, blockStart: start, blockEnd: start.addingTimeInterval(1_200), appName: "Editor",
          bundleIdentifier: "test.editor", activeSeconds: 900, activationCount: 3))
    }
    try context.save()
  }

  private func page(_ view: some View) -> some View {
    ScrollView {
      VStack(alignment: .leading, spacing: ZenSpacing.xl) { view }.padding(ZenSpacing.xl)
    }
    .background(ZenCanvasBackground())
  }

  private var everythingOn: [String: Any] {
    [
      SettingKey.focusScheduleEnabled: true,
      SettingKey.dayProgressEnabled: true,
      SettingKey.quietHoursEnabled: true,
      SettingKey.longBreakEvery: 2,
      SettingKey.customReminders: CustomReminder.json(from: ReminderText.suggestions),
      SettingKey.breakBackground: "Custom",
      SettingKey.customImagePath: "/no/such/file.png",
    ]
  }

  @Test(arguments: PreferencesSection.allCases)
  func everySettingsPageDrawsWithEveryOptionOn(_ section: PreferencesSection) async throws {
    try seedHistory()
    let defaults = makeDefaults(everythingOn)
    defaults.set(section.rawValue, forKey: "superzen.preferences.selection")
    let manager = makeManager(everythingOn)
    try await expectDrawn(ContentView(stateManager: manager), width: 900, height: 1_400, defaults: defaults)
    defaults.set(true, forKey: "superzen.preferences.drawerCollapsed")
    try await expectDrawn(ContentView(stateManager: manager), width: 850, height: 600, defaults: defaults)
  }

  @Test(arguments: PreferencesSection.allCases)
  func everySettingsPageDrawsWithDefaults(_ section: PreferencesSection) async throws {
    let defaults = makeDefaults()
    defaults.set(section.rawValue, forKey: "superzen.preferences.selection")
    try await expectDrawn(ContentView(stateManager: makeManager()), width: 900, height: 1_400, defaults: defaults)
  }

  @Test(arguments: OnboardingStep.allCases)
  func everyOnboardingStepDraws(_ step: OnboardingStep) async throws {
    try await expectDrawn(OnboardingView(initialStep: step), width: 900, height: 660)
  }

  @Test(arguments: [InsightsViewModel.Range.today, .week, .month])
  func insightsChartsDrawRecordedHistory(_ range: InsightsViewModel.Range) async throws {
    try seedHistory()
    let model = InsightsViewModel(defaults: makeDefaults())
    model.load(context: container.mainContext)
    model.select(range)
    let domain = try #require(model.timelineDomain)
    try await expectDrawn(
      page(
        VStack {
          InsightsTrendChart(points: model.trend, range: range, goalMinutes: model.goalLineMinutes)
          InsightsTimelineChart(blocks: model.timelineBlocks, domain: domain, totals: [.focus: 600])
          InsightsHeatmapChart(
            points: model.heatmap, days: model.heatmapDays, peakMinutes: 60, summary: "Focus by hour")
          InsightsAdherenceChart(adherence: model.adherence)
        }), width: 760, height: 900)
  }

  @Test(arguments: [BreakDifficulty.casual, .balanced, .hardcore])
  func everyBreakSurfaceDraws(_ difficulty: BreakDifficulty) async throws {
    let manager = makeManager([SettingKey.difficulty: difficulty.rawValue])
    manager.startBreak()
    try await expectDrawn(BreakOverlayView().environment(manager), width: 1_440, height: 900)
    try await expectDrawn(BreakOverlayView().environment(manager), width: 800, height: 600)
    try await expectDrawn(BreakBannerView().environment(manager), width: 520, height: 120)
    try await expectDrawn(MenuBarPopover(stateManager: manager), width: 340, height: 520)
  }

  @Test(arguments: GuideStyle.allCases)
  func guidedBreakSurfacesDraw(_ style: GuideStyle) async throws {
    let manager = makeManager([SettingKey.longBreakEvery: 1, SettingKey.guidedBreakStyle: style.rawValue])
    manager.startBreak()
    #expect(manager.guide != nil)
    try await expectDrawn(BreakOverlayView().environment(manager), width: 1_440, height: 900)
    try await expectDrawn(BreakOverlayView().environment(manager), width: 800, height: 600)
    try await expectDrawn(BreakBannerView().environment(manager), width: 520, height: 120)
  }

  @Test func heldAndIdleSurfacesDraw() async throws {
    let manager = makeManager()
    try await expectDrawn(
      FixedBreakAlertView(isPreview: true).environment(manager), width: 460, height: 240)
    try await expectDrawn(FixedBreakAlertView().environment(manager), width: 460, height: 240)
    try await expectDrawn(NudgeOverlay().environment(manager), width: 260, height: 80)
    manager.togglePause()
    try await expectDrawn(MenuBarPopover(stateManager: manager), width: 340, height: 520)
    let fresh = makeManager([SettingKey.hasCompletedOnboarding: false])
    try await expectDrawn(MenuBarPopover(stateManager: fresh), width: 340, height: 360)
  }

  @Test(arguments: WellnessKind.allCases)
  func everyWellnessReminderDraws(_ type: AppStatus.WellnessType) async throws {
    try await expectDrawn(WellnessOverlayView(type: type), width: 420, height: 320)
    try await expectDrawn(
      WellnessOverlayView(
        type: type, statement: String(repeating: "Take your medication ", count: 6), symbol: "pills.fill"),
      width: 1_000, height: 700)
    try await expectDrawn(
      WellnessOverlayView(type: type), width: 420, height: 320,
      defaults: makeDefaults([SettingKey.dimScreenWellness: false]))
  }

  @Test(arguments: ["Icon and text", "Icon only", "Text only"])
  func everyMenuBarStyleDraws(_ display: String) async throws {
    let manager = makeManager([SettingKey.menuBarDisplay: display, SettingKey.dayProgressEnabled: true])
    try await expectDrawn(MenuBarLabel(stateManager: manager), width: 220, height: 24)
  }
}
