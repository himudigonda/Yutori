import Foundation
import SwiftData
import Testing
import YutoriCore

@testable import Yutori

@MainActor
@Suite(.serialized)
struct PreviousAppImportTests {
  private let previousDomain = TestDefaults.suiteName("previous")
  private let domain = TestDefaults.suiteName("current")
  private let defaults: UserDefaults
  private let directory: URL
  private let previous: URL
  private let current: URL

  init() throws {
    defaults = UserDefaults(suiteName: domain)!
    SettingKey.registerDefaults(in: defaults)
    directory = FileManager.default.temporaryDirectory.appendingPathComponent("PreviousApp-\(UUID().uuidString)")
    previous = directory.appendingPathComponent("SuperZen")
    current = directory.appendingPathComponent("Yutori")
    try FileManager.default.createDirectory(at: previous, withIntermediateDirectories: true)
  }

  private func run() {
    PreviousAppImport.run(into: defaults, domain: domain, previousDomain: previousDomain, in: directory)
  }

  private func makePreviousHistory() throws -> ModelContainer {
    let container = TelemetryStore.makeContainer(at: previous.appendingPathComponent("telemetry.store"))
    container.mainContext.insertRecord(.wellness(WellnessRecord(kind: .blink, at: Date(), completed: true)))
    try container.mainContext.save()
    return container
  }

  private func historyCount() throws -> Int {
    let container = TelemetryStore.makeContainer(at: current.appendingPathComponent("telemetry.store"))
    return try container.mainContext.fetchCount(FetchDescriptor<WellnessRecordModel>())
  }

  private func historyCountAfterCreatingCurrentFolder() throws -> Int {
    try FileManager.default.createDirectory(at: current, withIntermediateDirectories: true)
    return try historyCount()
  }

  @Test func settingsCarryOverUnderTheirNewNames() {
    defaults.setPersistentDomain(
      [
        SettingKey.workDuration: 1500.0, "superzen.preferences.selection": "insights",
        "NSWindow Frame SuperZenMainWindow": "1 2 3 4",
      ], forName: previousDomain)
    run()
    #expect(defaults.double(forKey: SettingKey.workDuration) == 1500)
    #expect(defaults.string(forKey: ContentView.selectionKey) == "insights")
    #expect(defaults.string(forKey: "NSWindow Frame \(MainWindow.frameAutosaveName)") == "1 2 3 4")
    #expect(defaults.persistentDomain(forName: previousDomain)?.count == 3)
  }

  @Test func settingsAlreadyChosenInYutoriWin() {
    defaults.setPersistentDomain([SettingKey.workDuration: 1500.0], forName: previousDomain)
    defaults.set(600.0, forKey: SettingKey.workDuration)
    run()
    #expect(defaults.double(forKey: SettingKey.workDuration) == 600)
  }

  @Test func historyStillInTheWriteAheadLogIsCopiedWhileTheOldAppHasItOpen() throws {
    let open = try makePreviousHistory()
    try Data("{}".utf8).write(to: previous.appendingPathComponent("session.json"))
    run()
    #expect(try historyCount() == 1)
    #expect(FileManager.default.fileExists(atPath: current.appendingPathComponent("session.json").path))
    #expect(try open.mainContext.fetchCount(FetchDescriptor<WellnessRecordModel>()) == 1)
    #expect(FileManager.default.fileExists(atPath: previous.appendingPathComponent("session.json").path))
  }

  @Test func settingsAreImportedOnce() {
    run()
    defaults.setPersistentDomain([SettingKey.workDuration: 1500.0], forName: previousDomain)
    run()
    #expect(defaults.persistentDomain(forName: domain)?[SettingKey.workDuration] == nil)
  }

  @Test func historyIsImportedEvenWhenSettingsAlreadyWere() throws {
    run()
    _ = try makePreviousHistory()
    run()
    #expect(try historyCount() == 1)
  }

  @Test func anExistingHistoryIsNeverReplaced() throws {
    #expect(try historyCountAfterCreatingCurrentFolder() == 0)
    _ = try makePreviousHistory()
    try Data("{}".utf8).write(to: previous.appendingPathComponent("session.json"))
    run()
    #expect(try historyCount() == 0)
    #expect(!FileManager.default.fileExists(atPath: current.appendingPathComponent("session.json").path))
  }

  @Test func anUnreadableHistoryLeavesNothingBehind() throws {
    try Data("not a database".utf8).write(to: previous.appendingPathComponent("telemetry.store"))
    run()
    #expect(try FileManager.default.contentsOfDirectory(atPath: current.path).isEmpty)
  }

  @Test func aBackupSavedBySuperZenStillRestores() throws {
    let source = TestDefaults.make("backup")
    SettingKey.registerDefaults(in: source)
    source.set(1500.0, forKey: SettingKey.workDuration)
    let saved = String(decoding: try SettingsBackup.export(from: source), as: UTF8.self)
    let old = saved.replacingOccurrences(of: "\"Yutori\"", with: "\"SuperZen\"")
    #expect(old != saved)
    try SettingsBackup.restore(Data(old.utf8), into: defaults)
    #expect(defaults.double(forKey: SettingKey.workDuration) == 1500)
  }
}
