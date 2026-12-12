import SuperZenCore
import SwiftUI

struct AdvancedSettingsView: View {
  let onRunSetup: () -> Void
  @AppStorage(SettingKey.balancedSkipLockRatio) private var balancedSkipLockRatio: Double = SettingsCatalog
    .balancedSkipLockRatioDefault
  @AppStorage(SettingKey.difficulty) private var difficultyRaw = BreakDifficulty.balanced.rawValue
  @AppStorage(SettingKey.dataRetentionEnabled) private var dataRetentionEnabled = true
  @AppStorage(SettingKey.dataRetentionDays) private var dataRetentionDays = SettingsCatalog.dataRetentionDaysDefault

  var body: some View {
    SettingsPage {
      CardSection("Break enforcement") {
        SettingRow(
          String(localized: "Balanced mode lock window", comment: "Advanced settings row title"),
          subtitle: String(
            localized: "How much of each break must pass before skipping, up to 20 seconds. Balanced mode only.",
            comment: "Advanced settings row subtitle for balanced mode lock window")
        ) {
          MenuPicker(
            String(localized: "Balanced mode lock window", comment: "Advanced settings row title"),
            selection: $balancedSkipLockRatio,
            catalog: SettingsCatalog.balancedSkipLockOptions)
        }
        .disabled(difficultyRaw != BreakDifficulty.balanced.rawValue)
      }

      CardSection("Setup") {
        SettingRow(
          String(localized: "Setup guide", comment: "Advanced settings row title: onboarding"),
          subtitle: String(
            localized: "Walk through it again. Changes apply as you make them.",
            comment: "Advanced settings row subtitle: onboarding")
        ) {
          PillButton(String(localized: "Open", comment: "Advanced settings button: open the setup guide")) {
            onRunSetup()
          }
        }
      }

      SettingsBackupSection()

      PrivacySection()

      PageSection("Analytics retention") {
        Card {
          LabeledToggle(
            String(localized: "Enable retention policy", comment: "Advanced settings row title"),
            subtitle: String(
              localized: "Automatically prune telemetry older than the configured window",
              comment: "Advanced settings row subtitle for retention policy"),
            isOn: $dataRetentionEnabled)
          CardDivider()
          Group {
            SettingRow(
              String(localized: "Retain telemetry for", comment: "Advanced settings row title")
            ) {
              MenuPicker(
                String(localized: "Retain telemetry for", comment: "Advanced settings row title"),
                selection: $dataRetentionDays,
                options: SettingsCatalog.retentionDaysOptions,
                label: {
                  String(localized: "\($0) days", comment: "Retention window option, plural count")
                })
            }
          }
          .disabled(!dataRetentionEnabled)
        }

        Text(
          String(
            localized: "Cleanup runs once a day. Streaks, trends and history reach back only this far.",
            comment: "Advanced settings: when old history is removed")
        )
        .font(ZenFont.bodySmall)
        .foregroundStyle(ZenColor.onSurfaceVariant)
      }
    }
  }
}
