import AppKit
import SuperZenCore
import SwiftUI
import Testing

@testable import SuperZen

@MainActor
@Suite(.serialized)
struct GuidedBreakViewTests {
  private let clock = ManualClock(Date(timeIntervalSince1970: 1_793_620_800))
  private let effects = RecordingEffects()
  private let defaults = TestDefaults.make("guided")

  private func makeManager(_ overrides: [String: Any] = [:]) -> StateManager {
    SettingKey.registerDefaults(in: defaults)
    defaults.set(1, forKey: SettingKey.longBreakEvery)
    defaults.set(BreakDifficulty.casual.rawValue, forKey: SettingKey.difficulty)
    for (key, value) in overrides { defaults.set(value, forKey: key) }
    return StateManager(
      defaults: defaults, clock: clock, calendar: .current, activity: ScriptedActivity(), context: FakeContext(),
      effects: effects, locker: FakeLocker(), hotkeyRegistrar: FakeHotkeyRegistrar(), startsAutomatically: false)
  }

  private func advance(_ manager: StateManager, seconds: Int) {
    for _ in 0..<seconds {
      clock.advance(by: 1)
      manager.tick()
    }
  }

  private func show(_ view: some View, size: CGSize) -> NSWindow {
    let window = NSWindow(
      contentRect: CGRect(origin: CGPoint(x: -20000, y: -20000), size: size), styleMask: [.borderless],
      backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.contentView = NSHostingView(
      rootView: view.frame(width: size.width, height: size.height).zenThemed().defaultAppStorage(defaults))
    window.orderFrontRegardless()
    RunLoop.main.run(until: Date().addingTimeInterval(0.5))
    return window
  }

  private func click(_ window: NSWindow, x: CGFloat, y: CGFloat) {
    let location = CGPoint(x: x, y: window.contentView!.bounds.height - y)
    for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
      window.sendEvent(
        NSEvent.mouseEvent(
          with: type, location: location, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
          windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1,
          pressure: type == .leftMouseDown ? 1 : 0)!)
      RunLoop.main.run(until: Date().addingTimeInterval(0.1))
    }
  }

  @Test func everyStepHasASymbolAndDifferentWords() {
    for step in GuidedStep.allCases {
      #expect(NSImage(systemSymbolName: step.symbolName, accessibilityDescription: nil) != nil, "\(step)")
    }
    #expect(Set(GuidedStep.allCases.map(\.announcement)).count == GuidedStep.allCases.count)
    #expect(Set(GuideStyle.allCases.map(\.title)).count == GuideStyle.allCases.count)
  }

  @Test func aLongBreakPublishesItsStepsAndAnnouncesEachChange() throws {
    let manager = makeManager()
    #expect(manager.guide == nil)
    manager.startBreak()
    let first = try #require(manager.guide)
    advance(manager, seconds: 64)
    let second = try #require(manager.guide)
    #expect(second.index > first.index)
    #expect(effects.performed.contains(.showGuideStep(second.step)))
    manager.skipBreak()
    #expect(manager.guide == nil)
  }

  @Test func switchingTheGuideOffBringsBackThePlainBreak() {
    let manager = makeManager([SettingKey.guidedBreaksEnabled: false])
    manager.startBreak()
    #expect(manager.status == .onBreak)
    #expect(manager.guide == nil)
  }

  @Test func theSettingsReachTheRoutine() throws {
    let manager = makeManager([
      SettingKey.guidedBreakStyle: GuideStyle.breathing.rawValue, SettingKey.guidedBreaksSeatedOnly: true,
    ])
    manager.startBreak()
    #expect(try #require(manager.guide).step.style == .breathing)
    #expect(manager.session.settings.guide.seatedOnly)
  }

  @Test func theNextButtonMovesTheRoutineOn() throws {
    let manager = makeManager()
    manager.startBreak()
    let moment = try #require(manager.guide)
    var presses = 0
    let window = show(
      GuidedStepView(moment: moment, onPrevious: {}) {
        presses += 1
        manager.nextGuideStep()
      }, size: CGSize(width: 620, height: 190))
    defer { window.close() }
    click(window, x: 540, y: 148)
    #expect(presses == 1)
    #expect(try #require(manager.guide).index == moment.index + 1)
  }

  @Test func theBreakAnnouncementNamesTheFirstStep() throws {
    let manager = makeManager()
    let plain = try #require(OverlayContent.breakScreen(manager).announcement)
    manager.startBreak()
    let guided = try #require(OverlayContent.breakScreen(manager).announcement)
    #expect(guided.hasPrefix(plain))
    #expect(guided.hasSuffix(try #require(manager.guide).step.announcement))
  }

  @Test func liveEffectsSpeakTheStep() {
    let announcer = AnnouncementRecorder()
    let overlays = OverlayCoordinator(
      factory: FakeSurfaceFactory(), notificationCenter: NotificationCenter(), announce: announcer.announce)
    LiveSessionEffects(overlays: overlays).perform(.showGuideStep(.lookFar), for: makeManager())
    #expect(announcer.spoken == [GuidedStep.lookFar.announcement])
  }
}
