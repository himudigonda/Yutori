import Foundation
import SuperZenCore
import Testing

@testable import SuperZen

private final class FakeShortcuts: ShortcutRunning, @unchecked Sendable {
  private let lock = NSLock()
  private var log: [String] = []
  let failing: Set<String>
  let hanging: Set<String>

  init(failing: Set<String> = [], hanging: Set<String> = []) {
    self.failing = failing
    self.hanging = hanging
  }

  var calls: [String] { lock.withLock { log } }

  func run(_ name: String) async throws {
    lock.withLock { log.append(name) }
    if hanging.contains(name) { try await Task.sleep(for: .seconds(30)) }
    if failing.contains(name) { throw ShortcutFailure(status: 1) }
  }

  func launch(_ name: String) { lock.withLock { log.append("quit:" + name) } }
  func names() async throws -> [String] { ["Music off"] }
}

@MainActor
@Suite(.serialized)
struct BreakShortcutsTests {
  private let defaults = TestDefaults.make("break-shortcuts")

  init() {
    SettingKey.registerDefaults(in: defaults)
    defaults.set("Start", forKey: SettingKey.breakShortcutStart)
    defaults.set("End", forKey: SettingKey.breakShortcutEnd)
  }

  private var isPending: Bool { defaults.bool(forKey: SettingKey.breakShortcutPending) }

  @Test func eachBreakRunsTheStartAndEndShortcutOnce() async {
    let runner = FakeShortcuts()
    let shortcuts = BreakShortcuts(defaults: defaults, runner: runner)
    shortcuts.breakBegan(.short)
    await shortcuts.running?.value
    shortcuts.breakFinished()
    await shortcuts.running?.value
    shortcuts.breakFinished()
    #expect(runner.calls == ["Start", "End"])
    #expect(!isPending)
  }

  @Test func longBreaksOnlyLeavesShortOnesAlone() async {
    defaults.set(true, forKey: SettingKey.breakShortcutLongOnly)
    let runner = FakeShortcuts()
    let shortcuts = BreakShortcuts(defaults: defaults, runner: runner)
    shortcuts.breakBegan(.short)
    shortcuts.breakFinished()
    #expect(shortcuts.running == nil)
    shortcuts.breakBegan(.long)
    await shortcuts.running?.value
    shortcuts.breakFinished()
    await shortcuts.running?.value
    #expect(runner.calls == ["Start", "End"])
  }

  @Test func anEndShortcutWorksWithoutAStartShortcut() async {
    defaults.set("", forKey: SettingKey.breakShortcutStart)
    let runner = FakeShortcuts()
    let shortcuts = BreakShortcuts(defaults: defaults, runner: runner)
    shortcuts.breakBegan(.short)
    shortcuts.breakFinished()
    await shortcuts.running?.value
    #expect(runner.calls == ["End"])
  }

  @Test func aSlowStartShortcutIsStoppedSoTheEndOneRunsAtOnce() async {
    let runner = FakeShortcuts(hanging: ["Start"])
    let shortcuts = BreakShortcuts(defaults: defaults, runner: runner)
    shortcuts.breakBegan(.short)
    let start = shortcuts.running
    while runner.calls.isEmpty { await Task.yield() }
    shortcuts.breakFinished()
    await start?.value
    await shortcuts.running?.value
    #expect(runner.calls == ["Start", "End"])
    #expect(shortcuts.failedName == nil)
  }

  @Test func aFailureIsRememberedUntilOneWorks() async {
    let shortcuts = BreakShortcuts(defaults: defaults, runner: FakeShortcuts(failing: ["Start"]))
    shortcuts.breakBegan(.short)
    await shortcuts.running?.value
    #expect(shortcuts.failedName == "Start")
    shortcuts.breakFinished()
    await shortcuts.running?.value
    #expect(shortcuts.failedName == nil)
  }

  @Test func quittingMidBreakRunsTheEndShortcut() {
    let runner = FakeShortcuts()
    let shortcuts = BreakShortcuts(defaults: defaults, runner: runner)
    shortcuts.appWillQuit()
    #expect(runner.calls.isEmpty)
    defaults.set(true, forKey: SettingKey.breakShortcutPending)
    shortcuts.appWillQuit()
    #expect(runner.calls == ["quit:End"])
    #expect(!isPending)
  }

  @Test func launchFinishesWhatACrashLeftBehind() async {
    defaults.set(true, forKey: SettingKey.breakShortcutPending)
    let runner = FakeShortcuts()
    let shortcuts = BreakShortcuts(defaults: defaults, runner: runner)
    shortcuts.start(duringBreak: nil)
    await shortcuts.running?.value
    #expect(runner.calls == ["End"])
  }

  @Test func launchIntoARestoredBreakRunsTheStartShortcutOnlyIfItIsNotInEffect() async {
    let runner = FakeShortcuts()
    let shortcuts = BreakShortcuts(defaults: defaults, runner: runner)
    shortcuts.start(duringBreak: .short)
    await shortcuts.running?.value
    shortcuts.start(duringBreak: .short)
    await shortcuts.running?.value
    #expect(runner.calls == ["Start"])
  }

  @Test func breakEffectsReachTheShortcuts() async {
    let runner = FakeShortcuts()
    let shortcuts = BreakShortcuts(defaults: defaults, runner: runner)
    let overlays = OverlayCoordinator(
      factory: FakeSurfaceFactory(), notificationCenter: NotificationCenter(), schedule: { _, _ in },
      announce: { _ in })
    let effects = LiveSessionEffects(overlays: overlays, defaults: defaults, shortcuts: shortcuts)
    let manager = StateManager(
      defaults: defaults, activity: ScriptedActivity(), context: FakeContext(), effects: RecordingEffects(),
      locker: FakeLocker(), hotkeyRegistrar: FakeHotkeyRegistrar(), startsAutomatically: false)
    effects.perform(.breakBegan(.short), for: manager)
    await shortcuts.running?.value
    effects.perform(.breakFinished(.short), for: manager)
    await shortcuts.running?.value
    #expect(runner.calls == ["Start", "End"])
  }

  @Test func theListIsCleanedAndSorted() throws {
    #expect(
      SystemShortcuts.names(fromList: "Zed\n\n alpha \nZed\nBeta 10\nBeta 2\n") == [
        "alpha", "Beta 2", "Beta 10", "Zed",
      ])
    #expect(try SystemShortcuts.runArguments("--help") == ["run", "--", "--help"])
  }

  @Test func theToolReportsSuccessFailureAndTimeouts() async throws {
    func tool(_ path: String, limit: TimeInterval = 30) -> SystemShortcuts {
      SystemShortcuts(tool: URL(fileURLWithPath: path), timeLimit: limit)
    }
    try await tool("/usr/bin/true").run("x")
    await #expect(throws: ShortcutFailure(status: 1)) { try await tool("/usr/bin/false").run("x") }
    #expect(try await tool("/bin/echo").names() == ["list"])
    await #expect(throws: (any Error).self) { try await tool("/nonexistent").run("x") }
  }

  @Test func aNameMacOSCannotPassOnFailsInsteadOfCrashing() async {
    let shortcuts = SystemShortcuts(tool: URL(fileURLWithPath: "/usr/bin/true"))
    await #expect(throws: ShortcutNameError.self) { try await shortcuts.run("a\u{0}b") }
    shortcuts.launch("a\u{0}b")
  }

  @Test func aToolThatIgnoresTheStopRequestIsForcedToQuit() async throws {
    let script = FileManager.default.temporaryDirectory.appendingPathComponent("stubborn-\(UUID().uuidString)")
    try "#!/bin/sh\ntrap '' TERM\nwhile :; do :; done\n".write(to: script, atomically: true, encoding: .utf8)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
    defer { try? FileManager.default.removeItem(at: script) }
    let began = Date()
    await #expect(throws: ShortcutFailure.self) { try await SystemShortcuts(tool: script, timeLimit: 0.5).run("x") }
    #expect(Date().timeIntervalSince(began) < 15)
  }

  @Test func aBackupNeverChoosesWhichShortcutsRun() throws {
    let file = #"{"app":"SuperZen","version":1,"settings":{"breakShortcutStart":"Wipe","breakShortcutLongOnly":true}}"#
    #expect(try SettingsBackup.restore(Data(file.utf8), into: defaults) == 1)
    #expect(defaults.string(forKey: SettingKey.breakShortcutStart) == "Start")
  }

  @Test func aHangingToolIsStoppedAtTheLimitAndOnCancel() async throws {
    let script = FileManager.default.temporaryDirectory.appendingPathComponent("hang-\(UUID().uuidString)")
    try "#!/bin/sh\nexec sleep 30\n".write(to: script, atomically: true, encoding: .utf8)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
    defer { try? FileManager.default.removeItem(at: script) }
    let began = Date()
    await #expect(throws: ShortcutFailure.self) { try await SystemShortcuts(tool: script, timeLimit: 0.3).run("x") }
    let task = Task { try await SystemShortcuts(tool: script).run("x") }
    try await Task.sleep(for: .milliseconds(200))
    task.cancel()
    await #expect(throws: (any Error).self) { try await task.value }
    #expect(Date().timeIntervalSince(began) < 10)
  }

  @Test func settingsNameWhatIsMissingOrFailed() {
    let none = BreakShortcutsSection.problems(chosen: ["", "A"], known: ["A"], failed: "Other")
    #expect(none.isEmpty)
    let gone = BreakShortcutsSection.problems(chosen: ["A", "A"], known: ["B"], failed: "A")
    #expect(gone == ["“A” is no longer in Shortcuts."])
    let failed = BreakShortcutsSection.problems(chosen: ["A"], known: nil, failed: "A")
    #expect(failed.count == 1 && failed[0].contains("did not finish"))
    #expect(BreakShortcutsSection.options(["B"], selected: "A") == ["", "A", "B"])
    #expect(BreakShortcutsSection.options(["A", "B"], selected: "A") == ["", "A", "B"])
  }
}
