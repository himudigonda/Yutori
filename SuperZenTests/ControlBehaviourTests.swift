import AppKit
import Combine
import Foundation
import SwiftUI
import Testing

@testable import SuperZen

@MainActor
private final class ControlModel: ObservableObject {
  @Published var selection = "Day"
  @Published var start: Int
  @Published var end: Int
  @Published var chipTaps = 0

  init(start: Int = 540, end: Int = 1_020) {
    self.start = start
    self.end = end
  }
}

private final class ControlWindow: NSWindow {
  override var canBecomeKey: Bool { true }
}

private struct SegmentRoot: View {
  @ObservedObject var model: ControlModel

  var body: some View {
    ZenSegmentedPicker(
      "Range", selection: $model.selection, options: ["Day", "Week", "Month"], title: { $0 }
    )
    .frame(width: 300, height: 40, alignment: .topLeading)
    .zenOverlayHost()
    .zenThemed()
  }
}

private struct ChipRoot: View {
  @ObservedObject var model: ControlModel
  var enabled = true

  var body: some View {
    ZenFilterChip(title: "Work", isSelected: false, systemImage: "briefcase") {
      model.chipTaps += 1
    }
    .disabled(!enabled)
    .frame(width: 200, height: 40, alignment: .topLeading)
    .zenOverlayHost()
    .zenThemed()
  }
}

private struct TimeRangeRoot: View {
  @ObservedObject var model: ControlModel

  var body: some View {
    TimeRangePicker(start: $model.start, end: $model.end)
      .frame(width: 420, height: 120, alignment: .topLeading)
      .zenOverlayHost()
      .zenThemed()
  }
}

@MainActor
@Suite(.serialized)
struct ControlBehaviourTests {
  private let base = Date(timeIntervalSinceReferenceDate: 800_000_000)

  private func settle(_ interval: TimeInterval = 0.4) {
    RunLoop.main.run(until: Date().addingTimeInterval(interval))
  }

  private func makeWindow<V: View>(_ view: V, size: CGSize) -> NSWindow {
    let window = ControlWindow(
      contentRect: CGRect(origin: CGPoint(x: -6_000, y: -6_000), size: size), styleMask: [.titled],
      backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.contentView = NSHostingView(rootView: view)
    window.setContentSize(size)
    window.setFrameOrigin(CGPoint(x: -6_000, y: -6_000))
    window.orderFront(nil)
    window.makeKey()
    settle()
    return window
  }

  private func click(_ window: NSWindow, at point: CGPoint) {
    send([(.leftMouseDown, point), (.leftMouseUp, point)], to: window)
  }

  private func send(_ events: [(type: NSEvent.EventType, point: CGPoint)], to window: NSWindow) {
    for event in events {
      let location = CGPoint(x: event.point.x, y: window.contentView!.bounds.height - event.point.y)
      window.sendEvent(
        NSEvent.mouseEvent(
          with: event.type, location: location, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
          windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1,
          pressure: event.type == .leftMouseUp ? 0 : 1)!)
      settle(0.06)
    }
    settle()
  }

  private func expectDrawn(_ view: some View, width: CGFloat, height: CGFloat) async throws {
    for scheme in [NSAppearance.Name.aqua, .darkAqua] {
      let size = CGSize(width: width, height: height)
      let host = NSHostingView(rootView: view.frame(width: width, height: height).zenOverlayHost().zenThemed())
      host.frame = CGRect(origin: .zero, size: size)
      let window = NSWindow(
        contentRect: CGRect(origin: CGPoint(x: -30_000, y: -30_000), size: size), styleMask: [.borderless],
        backing: .buffered, defer: false)
      window.isReleasedWhenClosed = false
      window.appearance = NSAppearance(named: scheme)
      window.contentView = host
      window.orderFrontRegardless()
      try await Task.sleep(for: .milliseconds(120))
      host.layoutSubtreeIfNeeded()
      let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
      host.cacheDisplay(in: host.bounds, to: bitmap)
      #expect(distinctColours(in: bitmap) > 1, "nothing was drawn")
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

  private func gridHeight(width: CGFloat, count: Int) -> CGFloat {
    let grid = TileGrid {
      ForEach(0..<count, id: \.self) { _ in Color.red.frame(height: 20) }
    }
    .frame(width: width)
    return NSHostingView(rootView: grid).fittingSize.height
  }

  private func usage(
    _ app: String, seconds: Double, activations: Int = 1, block: UUID = UUID(), start: Double = 0
  ) -> InsightsViewModel.AppUsageSample {
    InsightsViewModel.AppUsageSample(
      blockID: block, blockStart: base.addingTimeInterval(start),
      blockEnd: base.addingTimeInterval(start + 1_800), appName: app, bundleIdentifier: "test.\(app)",
      activeSeconds: seconds, activationCount: activations)
  }

  @Test func sliderSnapsToNearestStepFromTheLowerBound() {
    #expect(ZenSliderMath.value(fraction: 0.4, in: 0...1, step: 0.25) == 0.5)
    #expect(ZenSliderMath.value(fraction: 0.3, in: 0...1, step: 0.25) == 0.25)
    #expect(ZenSliderMath.value(fraction: 0.5, in: 10...20, step: 3) == 16)
    #expect(ZenSliderMath.value(fraction: 1, in: 10...20, step: 3) == 19)
  }

  @Test func sliderIgnoresNonPositiveStepAndNonFiniteFraction() {
    #expect(ZenSliderMath.value(fraction: 0.33, in: 0...1, step: 0) == 0.33)
    #expect(ZenSliderMath.value(fraction: 0.5, in: 5...9, step: -1) == 7)
    #expect(ZenSliderMath.value(fraction: .infinity, in: 5...9, step: nil) == 5)
  }

  @Test func sliderFractionClampsAndRoundTrips() {
    #expect(ZenSliderMath.fraction(value: 50, in: 0...10) == 1)
    #expect(ZenSliderMath.fraction(value: -3, in: 0...10) == 0)
    #expect(ZenSliderMath.fraction(value: .nan, in: 0...10) == 0)
    #expect(ZenSliderMath.fraction(value: 7.5, in: 5...10) == 0.5)
    let value = ZenSliderMath.value(fraction: 0.6, in: 2...7, step: nil)
    #expect(abs(ZenSliderMath.fraction(value: value, in: 2...7) - 0.6) < 1e-9)
  }

  @Test func timeOptionsClampStepAndKeepExtraMinutesOnTheGrid() {
    #expect(ZenTimeFormat.options(stepMinutes: 1).count == 288)
    #expect(ZenTimeFormat.options(stepMinutes: 500).count == 12)
    let options = ZenTimeFormat.options(stepMinutes: 120, including: [-10, 60, 1_500])
    #expect(options == options.sorted())
    #expect(options.first == 0)
    #expect(options.last == 1_439)
    #expect(options.contains(60))
    #expect(options.count == 14)
  }

  @Test func timeRangeRuleClampsBeforeComparing() {
    #expect(TimeRangeRule.sameDay.issue(start: 1_500, end: 1_439) == .empty)
    #expect(TimeRangeRule.sameDay.issue(start: 600, end: -20) == .endBeforeStart)
    #expect(TimeRangeRule.allowsOvernight.issue(start: 600, end: -20) == nil)
    #expect(TimeRangeRule.allowsOvernight.issue(start: 1_439, end: 1_500) == .empty)
  }

  @Test func timeRangeAdjustedEndPicksTheNextValidEnd() {
    let options = [540, 600, 1_200, 1_260]
    #expect(TimeRangeRule.sameDay.adjustedEnd(start: 1_200, end: 1_080, options: options) == 1_260)
    #expect(TimeRangeRule.sameDay.adjustedEnd(start: 540, end: 600, options: options) == 600)
    #expect(TimeRangeRule.allowsOvernight.adjustedEnd(start: 1_200, end: 1_200, options: options) == 1_260)
  }

  @Test func timeRangeAdjustedEndWrapsOvernightAndKeepsEndWhenNothingFits() {
    #expect(TimeRangeRule.allowsOvernight.adjustedEnd(start: 1_260, end: 1_260, options: [540, 1_260]) == 540)
    let options = ZenTimeFormat.options(stepMinutes: 30)
    #expect(TimeRangeRule.sameDay.adjustedEnd(start: 1_439, end: 600, options: options) == 600)
  }

  @Test func statTileClampsInfiniteProgress() {
    #expect(StatTile.clampedProgress(.infinity) == 0)
    #expect(StatTile.clampedProgress(-.infinity) == 0)
  }

  @Test func tileGridColumnsSwitchAtFourTileWidths() {
    let layout = TileGridLayout(minimumTileWidth: 128, spacing: 16)
    #expect(layout.columnCount(forWidth: 560) == 4)
    #expect(layout.columnCount(forWidth: 559.9) == 2)
    #expect(layout.columnCount(forWidth: nil) == 4)
    let narrow = TileGridLayout(minimumTileWidth: 100, spacing: 8)
    #expect(narrow.columnCount(forWidth: 424) == 4)
    #expect(narrow.columnCount(forWidth: 423) == 2)
  }

  @Test func tileGridHeightFollowsColumnCount() {
    #expect(gridHeight(width: 560, count: 5) == 56)
    #expect(gridHeight(width: 559, count: 5) == 92)
  }

  @Test func topAppsSumsSecondsPerAppAndTruncatesToWholeMinutes() {
    let apps = InsightsViewModel.topApps(from: [
      usage("Xcode", seconds: 600, activations: 4),
      usage("Xcode", seconds: 1_200, activations: 6),
      usage("Safari", seconds: 119, activations: 9),
    ])
    #expect(apps.map(\.appName) == ["Xcode", "Safari"])
    #expect(apps.map(\.id) == ["Xcode", "Safari"])
    #expect(apps[0].activeMinutes == 30)
    #expect(apps[0].activationCount == 10)
    #expect(apps[1].activeMinutes == 1)
    #expect(apps[1].activationCount == 9)
  }

  @Test func topAppsBreaksMinuteTiesByActivations() {
    let apps = InsightsViewModel.topApps(from: [
      usage("Mail", seconds: 300, activations: 2),
      usage("Notes", seconds: 300, activations: 7),
      usage("Chat", seconds: 360, activations: 1),
    ])
    #expect(apps.map(\.appName) == ["Chat", "Notes", "Mail"])
  }

  @Test func topAppsKeepsTheEightLargest() {
    let apps = InsightsViewModel.topApps(from: (1...10).map { usage("App \($0)", seconds: Double($0) * 60) })
    #expect(apps.count == 8)
    #expect(apps.first?.appName == "App 10")
    #expect(apps.last?.appName == "App 3")
    #expect(!apps.contains { $0.appName == "App 2" })
    #expect(InsightsViewModel.topApps(from: []).isEmpty)
  }

  @Test func workBlocksGroupByBlockAndOrderByStart() {
    let early = UUID()
    let late = UUID()
    let blocks = InsightsViewModel.workBlocks(from: [
      usage("Xcode", seconds: 1_200, activations: 3, block: late, start: 3_600),
      usage("Safari", seconds: 300, activations: 2, block: early, start: 0),
      usage("Xcode", seconds: 600, activations: 1, block: early, start: 60),
    ])
    #expect(blocks.map(\.id) == [early, late])
    #expect(blocks.map(\.totalMinutes) == [15, 20])
    #expect(blocks.map(\.uniqueAppCount) == [2, 1])
    #expect(blocks.map(\.label) == ["Work block 1", "Work block 2"])
    #expect(blocks[0].blockStart == base)
    #expect(blocks[0].timeWindow.contains(" to "))
    #expect(blocks[0].rows.map(\.appName) == ["Xcode", "Safari"])
    #expect(abs(blocks[0].rows[0].share - 2.0 / 3.0) < 1e-9)
    #expect(abs(blocks[0].rows.reduce(0) { $0 + $1.share } - 1) < 1e-9)
  }

  @Test func workBlocksDropBlocksWithoutActiveTime() {
    let idle = UUID()
    let active = UUID()
    let blocks = InsightsViewModel.workBlocks(from: [
      usage("Idle", seconds: 0, block: idle),
      usage("Mail", seconds: 30, block: active),
    ])
    #expect(blocks.map(\.id) == [active])
    #expect(InsightsViewModel.workBlocks(from: []).isEmpty)
  }

  @Test func workBlocksCapRowsAtFiveWhileCountingEveryApp() {
    let block = UUID()
    let rows = (1...7).map { usage("App \($0)", seconds: Double($0) * 60, block: block) }
    let blocks = InsightsViewModel.workBlocks(from: rows)
    #expect(blocks.count == 1)
    #expect(blocks[0].uniqueAppCount == 7)
    #expect(blocks[0].rows.count == 5)
    #expect(blocks[0].rows.first?.appName == "App 7")
    #expect(blocks[0].rows.last?.appName == "App 3")
  }

  @Test func segmentedPickerSelectsTheTappedOption() {
    let model = ControlModel()
    let window = makeWindow(SegmentRoot(model: model), size: CGSize(width: 300, height: 40))
    defer { window.close() }
    click(window, at: CGPoint(x: 150, y: 20))
    #expect(model.selection == "Week")
    click(window, at: CGPoint(x: 250, y: 20))
    #expect(model.selection == "Month")
    click(window, at: CGPoint(x: 50, y: 20))
    #expect(model.selection == "Day")
  }

  @Test func filterChipFiresOnTap() {
    let model = ControlModel()
    let window = makeWindow(ChipRoot(model: model), size: CGSize(width: 200, height: 40))
    defer { window.close() }
    click(window, at: CGPoint(x: 20, y: 16))
    #expect(model.chipTaps == 1)
  }

  @Test func disabledFilterChipIgnoresTap() {
    let model = ControlModel()
    let window = makeWindow(ChipRoot(model: model, enabled: false), size: CGSize(width: 200, height: 40))
    defer { window.close() }
    click(window, at: CGPoint(x: 20, y: 16))
    #expect(model.chipTaps == 0)
  }

  @Test func statTileDrawsWithIconProgressAndCaption() async throws {
    try await expectDrawn(
      StatTile("Focus", value: "2h 10m", caption: "Goal 3h", icon: "timer", progress: 0.7), width: 240, height: 120)
  }

  @Test func timeRangePickerDrawsItsValidationMessage() async throws {
    try await expectDrawn(TimeRangeRoot(model: ControlModel(start: 600, end: 600)), width: 420, height: 120)
  }
}
