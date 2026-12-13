import AppKit
import SuperZenCore
import SwiftUI

struct BreakShortcutsSection: View {
  @ObservedObject var shortcuts: BreakShortcuts
  @AppStorage(SettingKey.breakShortcutStart) private var startName = ""
  @AppStorage(SettingKey.breakShortcutEnd) private var endName = ""
  @AppStorage(SettingKey.breakShortcutLongOnly) private var longOnly = false

  init(shortcuts: BreakShortcuts = .shared) {
    self.shortcuts = shortcuts
  }

  static let shortcutsApp = URL(string: "shortcuts://")!

  var body: some View {
    CardSection(
      String(localized: "Run a shortcut", comment: "Break schedule section title"),
      subtitle: String(
        localized: "Pause music, dim the lights or anything else you build in the Shortcuts app.",
        comment: "Break schedule subtitle for running shortcuts")
    ) {
      if shortcuts.names?.isEmpty == true, startName.isEmpty, endName.isEmpty {
        SettingRow(
          String(localized: "No shortcuts yet", comment: "Run a shortcut row title when the user has none"),
          subtitle: String(
            localized: "Make one in Shortcuts, then choose it here.",
            comment: "Run a shortcut row subtitle when the user has none")
        ) {
          PillButton(String(localized: "Open Shortcuts", comment: "Button that opens the Shortcuts app")) {
            NSWorkspace.shared.open(Self.shortcutsApp)
          }
        }
      } else {
        row(String(localized: "When a break starts", comment: "Run a shortcut row title"), selection: $startName)
        CardDivider()
        row(String(localized: "When a break ends", comment: "Run a shortcut row title"), selection: $endName)
        CardDivider()
        LabeledToggle(
          String(localized: "Long breaks only", comment: "Run a shortcut row title"), isOn: $longOnly)
        ForEach(problems, id: \.self) { problem in
          CardDivider()
          ValidationNote(problem)
        }
      }
    }
    .task { await shortcuts.loadNames() }
    .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
      Task { await shortcuts.loadNames() }
    }
  }

  private func row(_ title: String, selection: Binding<String>) -> some View {
    SettingRow(title) {
      HStack(spacing: ZenSpacing.xs) {
        if !selection.wrappedValue.isEmpty {
          Button {
            shortcuts.run(selection.wrappedValue)
          } label: {
            Image(systemName: "play.circle.fill").accessibilityHidden(true)
          }
          .buttonStyle(.zenIcon)
          .accessibilityLabel(
            String(
              localized: "Run \(selection.wrappedValue) now",
              comment: "Run a shortcut test button, argument is the shortcut's name"))
        }
        MenuPicker(
          title, selection: selection, options: Self.options(shortcuts.names ?? [], selected: selection.wrappedValue),
          label: {
            $0.isEmpty ? String(localized: "None", comment: "Run a shortcut: no shortcut chosen") : $0
          })
      }
    }
  }

  private var problems: [String] {
    Self.problems(chosen: [startName, endName], known: shortcuts.names, failed: shortcuts.failedName)
  }

  static func options(_ names: [String], selected: String) -> [String] {
    let known = names.contains(selected) || selected.isEmpty ? names : [selected] + names
    return [""] + known
  }

  static func problems(chosen: [String], known: [String]?, failed: String?) -> [String] {
    let chosen = Set(chosen.filter { !$0.isEmpty })
    let gone = known.map { chosen.subtracting($0).sorted() } ?? []
    let missing = gone.map {
      String(
        localized: "“\($0)” is no longer in Shortcuts.", comment: "Run a shortcut problem, argument is the name")
    }
    guard let failed, chosen.contains(failed), !gone.contains(failed) else { return missing }
    return missing + [
      String(
        localized: "“\(failed)” did not finish last time. Run it in Shortcuts to see why.",
        comment: "Run a shortcut problem, argument is the name")
    ]
  }
}
