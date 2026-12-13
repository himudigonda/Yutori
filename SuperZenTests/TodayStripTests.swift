import AppKit
import Foundation
import SuperZenCore
import SwiftData
import Testing

@testable import SuperZen

@MainActor
struct TodayStripTests {
  private func makeModel(
    container: ModelContainer, center: NotificationCenter,
    liveActivity: @escaping @MainActor () -> ActivityInterval? = { nil }
  ) -> TodayStripModel {
    let defaults = TestDefaults.make("strip")
    return TodayStripModel(
      context: { container.mainContext }, defaults: defaults, notificationCenter: center,
      liveActivity: liveActivity, refreshInterval: 0.1)
  }

  private func settle() async {
    try? await Task.sleep(for: .milliseconds(150))
  }

  @Test func emptyDayLoadsCalmZeroSummary() async throws {
    let model = makeModel(container: try TelemetryStore.makeInMemoryContainer(), center: NotificationCenter())
    model.activate()
    await settle()
    let summary = try #require(model.summary)
    #expect(!summary.hasActivity)
    #expect(summary.focus == 0)
    #expect(summary.breaksTotal == 0)
  }

  @Test func anOpenPopoverFollowsTheRunningFocusBlock() async throws {
    let start = Date().addingTimeInterval(-60)
    var end = start
    let model = makeModel(container: try TelemetryStore.makeInMemoryContainer(), center: NotificationCenter()) {
      ActivityInterval(sessionID: UUID(), kind: .active, start: start, end: end)
    }
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 10, height: 10), styleMask: [], backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    defer { window.close() }
    model.host = window.contentView
    model.activate()
    await settle()
    end = start.addingTimeInterval(1)
    try await Task.sleep(for: .milliseconds(400))
    #expect(try #require(model.summary).focus == 0)
    window.orderFrontRegardless()
    try await Task.sleep(for: .milliseconds(400))
    #expect(try #require(model.summary).focus > 0)
  }

  @Test func stopsObservingWhenDeactivated() async throws {
    let center = NotificationCenter()
    let model = makeModel(container: try TelemetryStore.makeInMemoryContainer(), center: center)
    model.activate()
    #expect(model.isObserving)
    model.deactivate()
    #expect(!model.isObserving)
  }

  @Test func releasesAfterUse() async throws {
    let container = try TelemetryStore.makeInMemoryContainer()
    weak var released: TodayStripModel?
    do {
      let model = makeModel(container: container, center: NotificationCenter())
      released = model
      model.activate()
      await settle()
    }
    await settle()
    #expect(released == nil)
  }
}
