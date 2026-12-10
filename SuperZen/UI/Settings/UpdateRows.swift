import SuperZenCore
import SwiftUI

struct UpdateRows: View {
  @ObservedObject var checker: UpdateChecker
  @AppStorage(SettingKey.automaticUpdateChecks) private var automatic = false

  var body: some View {
    SettingRow(
      String(localized: "Updates", comment: "About screen row title: newest release link"),
      subtitle: Self.status(checker.state)
    ) {
      if let release = checker.availableRelease {
        ReleaseLink(release: release)
      } else {
        PillButton(String(localized: "Check now", comment: "About screen button that looks for a newer version")) {
          Task { await checker.check() }
        }
        .disabled(checker.state == .checking)
      }
    }
    CardDivider()
    LabeledToggle(
      String(localized: "Check automatically", comment: "About screen switch for daily update checks"),
      subtitle: String(
        localized: "Asks GitHub for the newest version at launch and daily. Nothing about you is sent.",
        comment: "About screen subtitle for the automatic update check switch"),
      isOn: $automatic
    )
    .onChange(of: automatic) { _, enabled in
      if enabled { Task { await checker.check() } }
    }
  }

  static func status(_ state: UpdateChecker.State) -> String {
    switch state {
    case .idle:
      return String(localized: "SuperZen does not install updates by itself", comment: "Update row before any check")
    case .checking:
      return String(localized: "Checking…", comment: "Update row while asking GitHub")
    case .upToDate:
      return String(localized: "You have the newest version", comment: "Update row after a check found nothing newer")
    case .available(let release):
      return String(
        localized: "Version \(release.version) is available",
        comment: "Update row and menu bar notice naming the newer version")
    case .failed:
      return String(localized: "Could not check. Try again later.", comment: "Update row after a failed check")
    }
  }
}

struct UpdateNotice: View {
  @ObservedObject var checker: UpdateChecker

  var body: some View {
    if let release = checker.availableRelease {
      HStack(spacing: ZenSpacing.sm) {
        Text(UpdateRows.status(.available(release)))
          .font(ZenFont.bodySmall)
          .foregroundStyle(ZenColor.onSurfaceVariant)
          .lineLimit(2)
        Spacer(minLength: ZenSpacing.sm)
        ReleaseLink(release: release)
      }
    }
  }
}

private struct ReleaseLink: View {
  let release: AvailableRelease

  var body: some View {
    Link(destination: release.page) {
      Text("Download")
    }
    .buttonStyle(ZenButtonStyle(kind: .tonal, size: .small))
  }
}
