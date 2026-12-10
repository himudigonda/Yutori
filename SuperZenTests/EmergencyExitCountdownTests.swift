import Foundation
import SuperZenCore
import SwiftData
import Testing

@testable import SuperZen

struct EmergencyExitCountdownTests {
  private func ticks(_ count: Int, of countdown: inout EmergencyExitCountdown) -> [Bool] {
    (0..<count).map { _ in countdown.tick() }
  }

  @Test func leavingTakesTheWholeCountdown() {
    var countdown = EmergencyExitCountdown()
    let idle = ticks(1, of: &countdown)
    countdown.toggle()
    let waiting = ticks(EmergencyExitCountdown.length - 1, of: &countdown)
    let remaining = countdown.remaining
    let last = ticks(2, of: &countdown)

    #expect(idle == [false])
    #expect(!waiting.contains(true))
    #expect(remaining == 1)
    #expect(last == [true, false])
    #expect(!countdown.isRunning)
  }

  @Test func pressingAgainStaysOnBreakAndRestartsFromTheTop() {
    var countdown = EmergencyExitCountdown()
    countdown.toggle()
    _ = ticks(1, of: &countdown)
    countdown.toggle()
    let stayed = ticks(EmergencyExitCountdown.length, of: &countdown)

    #expect(!stayed.contains(true))
    countdown.toggle()
    #expect(countdown.remaining == EmergencyExitCountdown.length)
  }
}

@MainActor
struct SharedEmergencyExitTests {
  private func makeManager() -> StateManager {
    let defaults = TestDefaults.make("exit")
    defaults.set(true, forKey: SettingKey.hasCompletedOnboarding)
    defaults.set(BreakDifficulty.hardcore.rawValue, forKey: SettingKey.difficulty)
    return StateManager(
      defaults: defaults, clock: ManualClock(Date()), calendar: .current, activity: ScriptedActivity(),
      effects: RecordingEffects(), locker: FakeLocker(), hotkeyRegistrar: FakeHotkeyRegistrar(),
      startsAutomatically: false)
  }

  @Test func everyScreenSharesOneCountdownAndItEndsTheBreak() {
    let manager = makeManager()
    manager.toggleEmergencyExit()
    #expect(!manager.emergencyExit.isRunning)

    manager.startBreak()
    manager.toggleEmergencyExit()
    manager.toggleEmergencyExit()
    #expect(!manager.emergencyExit.isRunning)

    manager.toggleEmergencyExit()
    for _ in 1..<EmergencyExitCountdown.length { manager.advanceEmergencyExit() }
    #expect(manager.status == .onBreak)
    manager.advanceEmergencyExit()
    #expect(manager.status != .onBreak)
  }

  @Test func aBreakThatEndsAnotherWayDropsTheCountdown() {
    let manager = makeManager()
    manager.startBreak()
    manager.toggleEmergencyExit()
    manager.send(.suspend(.screenLock))
    #expect(!manager.emergencyExit.isRunning)
  }
}

@MainActor
struct HistoryDurabilityTests {
  private struct Refused: Error {}

  @Test func fallingBackToMemoryIsReportedAsNotKeepingHistory() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("history-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let url = folder.appendingPathComponent("telemetry.store")

    #expect(TelemetryStore.keepsHistory(TelemetryStore.makeContainer(at: url)))
    let fallback = TelemetryStore.makeContainer(at: url) { configuration, usesMigrationPlan in
      guard configuration.isStoredInMemoryOnly else { throw Refused() }
      return try TelemetryStore.open(configuration, usesMigrationPlan: usesMigrationPlan)
    }
    #expect(!TelemetryStore.keepsHistory(fallback))
  }
}
