import Foundation
import SuperZenCore
import Testing

@testable import SuperZen

@MainActor
@Suite struct PersonalizationTests {
  private func makeDefaults(_ label: String) -> UserDefaults {
    let defaults = TestDefaults.make(label)
    SettingKey.registerDefaults(in: defaults)
    return defaults
  }

  @Test func aBackupCarriesEverySettingToAnotherMac() throws {
    let source = makeDefaults("backup-source")
    SettingsPreset.deepWork.write(to: source)
    source.set(false, forKey: SettingKey.blinkEnabled)
    source.set(PersonalText.json(from: ["Breathe out."]), forKey: SettingKey.customAffirmations)
    source.set("/Users/me/photo.png", forKey: SettingKey.customImagePath)
    let data = try SettingsBackup.export(from: source)

    let target = makeDefaults("backup-target")
    #expect(try SettingsBackup.restore(data, into: target) == SettingsBackup.keys.count)
    #expect(SettingsPreset.active(in: target) == .deepWork)
    #expect(!target.bool(forKey: SettingKey.blinkEnabled))
    #expect(PersonalText.list(fromJSON: target.string(forKey: SettingKey.customAffirmations) ?? "") == ["Breathe out."])
    #expect(target.string(forKey: SettingKey.customImagePath) == "")
    #expect(!String(decoding: data, as: UTF8.self).contains("/Users/"))
  }

  @Test(arguments: [
    "not json", "{}", #"{"app":"Other","version":1,"settings":{"workDuration":900}}"#,
    #"{"app":"SuperZen","version":1,"settings":{"unknown":1}}"#,
  ])
  func aWrongFileChangesNothing(_ text: String) {
    let defaults = makeDefaults("backup-wrong")
    #expect(throws: SettingsBackup.Failure.notABackup) {
      try SettingsBackup.restore(Data(text.utf8), into: defaults)
    }
    #expect(defaults.double(forKey: SettingKey.workDuration) == SettingsCatalog.workDurationDefault)
  }

  @Test func aNewerFileIsRefusedAndWrongTypesAreSkipped() throws {
    let defaults = makeDefaults("backup-types")
    let newer = #"{"app":"SuperZen","version":99,"settings":{"workDuration":900}}"#
    #expect(throws: SettingsBackup.Failure.newerVersion) {
      try SettingsBackup.restore(Data(newer.utf8), into: defaults)
    }
    let mixed = #"{"app":"SuperZen","version":1,"settings":{"workDuration":900,"blinkEnabled":"no","difficulty":3}}"#
    #expect(try SettingsBackup.restore(Data(mixed.utf8), into: defaults) == 1)
    #expect(defaults.double(forKey: SettingKey.workDuration) == 900)
    #expect(defaults.bool(forKey: SettingKey.blinkEnabled))
    #expect(defaults.string(forKey: SettingKey.difficulty) == BreakDifficulty.balanced.rawValue)
  }

  @Test func valuesTheAppCannotUseAreSkipped() throws {
    let defaults = makeDefaults("backup-limits")
    let file = #"""
      {"app":"SuperZen","version":1,"settings":{"workDuration":-5,"breakDuration":1e12,"masterVolume":40,
      "dataRetentionDays":0,"dailyFocusGoalMinutes":0,"quietHoursStartMinute":9000,"difficulty":"Brutal",
      "uiAccentPalette":"Plaid","longBreakEvery":3}}
      """#
    #expect(try SettingsBackup.restore(Data(file.utf8), into: defaults) == 1)
    #expect(defaults.integer(forKey: SettingKey.longBreakEvery) == 3)
    #expect(defaults.double(forKey: SettingKey.workDuration) == SettingsCatalog.workDurationDefault)
    #expect(defaults.string(forKey: SettingKey.uiAccentPalette) == SettingsCatalog.accentPaletteDefault)
  }

  @Test func everyNumberAndChoiceInABackupHasALimitThatAllowsItsDefault() throws {
    let defaults = makeDefaults("backup-coverage")
    for key in SettingsBackup.keys {
      let value = try #require(defaults.object(forKey: key))
      #expect(SettingLimits.allow(value, for: key), "\(key)")
      guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else { continue }
      #expect(SettingLimits.ranges[key] != nil, "\(key)")
    }
  }

  @Test func personalTextIsTrimmedCappedAndNeverRepeated() {
    #expect(PersonalText.line("  two\n words ") == "two words")
    #expect(PersonalText.line(String(repeating: "a", count: 500)).count == PersonalText.lineLimit)
    #expect(PersonalText.adding(" ", to: ["a"]) == ["a"])
    #expect(PersonalText.adding("a", to: ["a"]) == ["a"])
    let full = (0..<PersonalText.listLimit).map(String.init)
    #expect(PersonalText.adding("more", to: full) == full)
    #expect(PersonalText.list(fromJSON: "broken").isEmpty)
    #expect(PersonalText.list(fromJSON: #"["Rest.", " Rest. ", "Look up."]"#) == ["Rest.", "Look up."])
  }

  @Test func yourOwnWordsReplaceTheBuiltInOnes() {
    #expect(WellnessOverlayView.affirmation(custom: ["Mine"]) == "Mine")
    #expect(!WellnessOverlayView.affirmation(custom: []).isEmpty)
    #expect(BreakOverlayCopy.headline(custom: " Stand up ") == "Stand up")
    #expect(BreakOverlayCopy.headline(custom: "  ") == BreakOverlayCopy.headline(custom: ""))
  }
}
