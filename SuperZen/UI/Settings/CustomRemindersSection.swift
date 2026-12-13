import SuperZenCore
import SwiftUI

struct CustomRemindersSection: View {
  @AppStorage(SettingKey.customReminders) private var storedJSON = CustomReminder.json(from: [])
  @State private var draft: CustomReminder?
  @Environment(\.calendar) private var calendar
  @Environment(\.locale) private var locale

  private var reminders: [CustomReminder] { CustomReminder.list(fromJSON: storedJSON) }
  private var isFull: Bool { reminders.count >= CustomReminder.listLimit }
  private var suggestions: [CustomReminder] {
    ReminderText.suggestions.filter { suggestion in !reminders.contains { $0.text == suggestion.text } }
  }

  var body: some View {
    CardSection(
      String(localized: "Your reminders", comment: "Wellness settings section title"),
      subtitle: String(
        localized: "Your own words, every so often or at a set time.",
        comment: "Wellness settings section subtitle for custom reminders")
    ) {
      ForEach(reminders) { reminder in
        if draft?.id == reminder.id { editor } else { row(reminder) }
        CardDivider()
      }
      if let draft, !reminders.contains(where: { $0.id == draft.id }) {
        editor
      } else if draft == nil {
        starter
      }
    }
  }

  private func row(_ reminder: CustomReminder) -> some View {
    SettingRow(
      reminder.text, subtitle: ReminderText.schedule(reminder.timing, calendar: calendar, locale: locale),
      icon: reminder.symbol
    ) {
      HStack(spacing: ZenSpacing.xs) {
        Button {
          OverlayCoordinator.shared.previewReminder(reminder)
        } label: {
          Image(systemName: "play.circle.fill").accessibilityHidden(true)
        }
        .buttonStyle(.zenIcon)
        .accessibilityLabel(
          String(localized: "Preview \(reminder.text) reminder", comment: "Wellness card preview button"))
        Button {
          draft = reminder
        } label: {
          Image(systemName: "pencil").accessibilityHidden(true)
        }
        .buttonStyle(.zenIcon)
        .accessibilityLabel(
          String(localized: "Edit \(reminder.text)", comment: "Custom reminder edit button, argument is its text"))
        Toggle(reminder.text, isOn: enabled(reminder))
          .toggleStyle(ZenSwitchStyle())
          .labelsHidden()
      }
    }
  }

  private var starter: some View {
    HStack(spacing: ZenSpacing.xs) {
      ForEach(suggestions, id: \.text) { suggestion in
        ZenFilterChip(title: suggestion.text, isSelected: false, systemImage: suggestion.symbol) {
          draft = suggestion
        }
      }
      Spacer(minLength: 0)
      PillButton(String(localized: "New reminder", comment: "Custom reminder add button")) {
        draft = CustomReminder(text: "", timing: .every(seconds: 3600))
      }
    }
    .disabled(isFull)
    .padding(ZenSpacing.md)
  }

  @ViewBuilder private var editor: some View {
    if let draft {
      ReminderEditor(
        reminder: Binding(get: { draft }, set: { self.draft = $0 }),
        isNew: !reminders.contains { $0.id == draft.id },
        onSave: {
          storedJSON = CustomReminder.json(from: CustomReminder.saving(draft, in: reminders))
          self.draft = nil
        },
        onCancel: { self.draft = nil },
        onDelete: {
          storedJSON = CustomReminder.json(from: reminders.filter { $0.id != draft.id })
          self.draft = nil
        })
    }
  }

  private func enabled(_ reminder: CustomReminder) -> Binding<Bool> {
    Binding(
      get: { reminder.isEnabled },
      set: { isOn in
        var changed = reminder
        changed.isEnabled = isOn
        storedJSON = CustomReminder.json(from: CustomReminder.saving(changed, in: reminders))
      })
  }
}

enum ReminderText {
  static var suggestions: [CustomReminder] {
    [
      CustomReminder(
        text: String(localized: "Stand up", comment: "Suggested custom reminder"), symbol: "figure.stand",
        timing: .every(seconds: 3600)),
      CustomReminder(
        text: String(localized: "Take medication", comment: "Suggested custom reminder"), symbol: "pills.fill",
        timing: .at(minuteOfDay: 9 * 60, weekdays: Set(1...7))),
      CustomReminder(
        text: String(localized: "Eat lunch", comment: "Suggested custom reminder"), symbol: "fork.knife",
        timing: .at(minuteOfDay: 12 * 60 + 30, weekdays: Set(2...6))),
    ]
  }

  static func schedule(_ timing: CustomReminder.Timing, calendar: Calendar, locale: Locale) -> String {
    switch timing {
    case .every(let seconds):
      return String(
        localized: "Every \(DurationFormat.compact(seconds))",
        comment: "Custom reminder schedule, argument is a short duration such as 45m")
    case .at(let minute, let weekdays):
      return
        "\(ZenTimeFormat.string(minuteOfDay: minute, locale: locale)) · \(WeekdayOrder.summary(weekdays, calendar: calendar))"
    }
  }
}
