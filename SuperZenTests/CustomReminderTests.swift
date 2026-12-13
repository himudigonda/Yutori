import AppKit
import SuperZenCore
import SwiftUI
import Testing

@testable import SuperZen

@MainActor
@Suite(.serialized)
struct CustomReminderTests {
  private final class TestWindow: NSWindow {
    override var canBecomeKey: Bool { true }
  }

  private let defaults = TestDefaults.make("custom-reminders")
  private let size = CGSize(width: 620, height: 560)

  init() {
    SettingKey.registerDefaults(in: defaults)
  }

  private var stored: [CustomReminder] {
    CustomReminder.list(fromJSON: defaults.string(forKey: SettingKey.customReminders) ?? "")
  }

  private func settle(_ interval: TimeInterval = 0.4) {
    RunLoop.main.run(until: Date().addingTimeInterval(interval))
  }

  private func show(_ view: some View) -> NSWindow {
    let window = TestWindow(
      contentRect: CGRect(origin: CGPoint(x: -6000, y: -6000), size: size), styleMask: [.borderless],
      backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.contentView = NSHostingView(
      rootView: view.frame(width: size.width, height: size.height, alignment: .top)
        .zenOverlayHost().zenThemed().defaultAppStorage(defaults))
    window.orderFront(nil)
    window.makeKey()
    settle(0.6)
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
      settle(0.06)
    }
    settle()
  }

  private func height(_ view: some View) -> CGFloat {
    NSHostingView(rootView: view.frame(width: 620).zenThemed().defaultAppStorage(defaults)).fittingSize.height
  }

  @Test func aSuggestionOpensTheEditorAndSavingStoresIt() throws {
    let window = show(CustomRemindersSection())
    defer { window.close() }
    click(window, x: 60, y: 80)
    #expect(stored.isEmpty)
    click(window, x: 576, y: 288)
    let saved = try #require(stored.first)
    #expect(saved.text == ReminderText.suggestions[0].text)
    #expect(saved.timing == .every(seconds: 3600))
    #expect(saved.isEnabled)
  }

  @Test func theSwitchInTheListTurnsOneReminderOff() throws {
    let reminders = [
      CustomReminder(id: "a", text: "Walk", timing: .every(seconds: 1800)),
      CustomReminder(id: "b", text: "Tea", timing: .at(minuteOfDay: 900, weekdays: [2])),
    ]
    defaults.set(CustomReminder.json(from: reminders), forKey: SettingKey.customReminders)
    let window = show(CustomRemindersSection())
    defer { window.close() }
    click(window, x: 578, y: 86)
    #expect(stored.map(\.isEnabled) == [false, true])
  }

  @Test func theListGrowsWithEachReminder() {
    let empty = height(CustomRemindersSection())
    defaults.set(
      CustomReminder.json(from: [CustomReminder(text: "Walk", timing: .every(seconds: 1800))]),
      forKey: SettingKey.customReminders)
    #expect(height(CustomRemindersSection()) - empty >= 72)
  }

  @Test func schedulesReadNaturally() {
    var calendar = Calendar(identifier: .gregorian)
    calendar.locale = Locale(identifier: "en_US")
    let locale = Locale(identifier: "en_US")
    #expect(ReminderText.schedule(.every(seconds: 2700), calendar: calendar, locale: locale) == "Every 45m")
    let daily = ReminderText.schedule(
      .at(minuteOfDay: 540, weekdays: Set(1...7)), calendar: calendar, locale: locale)
    #expect(daily.hasSuffix("Every day"))
    let some = ReminderText.schedule(.at(minuteOfDay: 540, weekdays: [2, 4]), calendar: calendar, locale: locale)
    #expect(some.hasSuffix("Mon, Wed"))
  }

  @Test func everySymbolExistsAndHasItsOwnName() {
    for symbol in CustomReminder.symbols {
      #expect(NSImage(systemSymbolName: symbol, accessibilityDescription: nil) != nil, "\(symbol)")
    }
    #expect(Set(CustomReminder.symbols.map(ReminderEditor.symbolName)).count == CustomReminder.symbols.count)
    #expect(ReminderText.suggestions.allSatisfy { $0.isComplete && CustomReminder.symbols.contains($0.symbol) })
  }

  @Test func aDueReminderReachesTheScreenAndVoiceOver() throws {
    let clock = ManualClock(Date(timeIntervalSince1970: 1_793_620_800))
    let factory = FakeSurfaceFactory()
    let announcer = AnnouncementRecorder()
    let overlays = OverlayCoordinator(
      factory: factory, notificationCenter: NotificationCenter(), schedule: { _, _ in }, announce: announcer.announce)
    for key in [
      SettingKey.postureEnabled, SettingKey.blinkEnabled, SettingKey.waterEnabled, SettingKey.affirmationEnabled,
    ] { defaults.set(false, forKey: key) }
    defaults.set(0, forKey: SettingKey.soundVolume)
    defaults.set(
      CustomReminder.json(from: [CustomReminder(text: "Feed the cat", timing: .every(seconds: 60))]),
      forKey: SettingKey.customReminders)
    let recorder = RecordingEffects()
    let manager = StateManager(
      defaults: defaults, clock: clock, calendar: .current, activity: ScriptedActivity(), context: FakeContext(),
      effects: recorder, locker: FakeLocker(), hotkeyRegistrar: FakeHotkeyRegistrar(), startsAutomatically: false)
    for _ in 0..<61 {
      clock.advance(by: 1)
      manager.tick()
    }
    let effect = try #require(
      recorder.performed.first { if case .showReminder = $0 { return true } else { return false } })
    LiveSessionEffects(overlays: overlays, defaults: defaults).perform(effect, for: manager)
    #expect(factory.surfaces(of: .wellness).count == 1)
    #expect(announcer.spoken == ["Feed the cat"])
    #expect(manager.status == .wellness(type: .custom))
  }

  @Test func remindersTravelInABackup() throws {
    let reminder = CustomReminder(text: "Stretch", timing: .at(minuteOfDay: 600, weekdays: [2, 3]))
    defaults.set(CustomReminder.json(from: [reminder]), forKey: SettingKey.customReminders)
    let target = TestDefaults.make("custom-target")
    SettingKey.registerDefaults(in: target)
    try SettingsBackup.restore(try SettingsBackup.export(from: defaults), into: target)
    #expect(CustomReminder.list(fromJSON: target.string(forKey: SettingKey.customReminders) ?? "") == [reminder])
  }
}
