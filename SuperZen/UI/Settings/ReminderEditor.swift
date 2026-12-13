import SuperZenCore
import SwiftUI

struct ReminderEditor: View {
  enum Rhythm: CaseIterable {
    case every, at
  }

  @Binding var reminder: CustomReminder
  let isNew: Bool
  let onSave: () -> Void
  let onCancel: () -> Void
  let onDelete: () -> Void
  @Environment(\.locale) private var locale

  private let columns = Array(repeating: GridItem(.flexible(), spacing: ZenSpacing.xxs), count: 8)

  var body: some View {
    VStack(alignment: .leading, spacing: ZenSpacing.md) {
      ZenTextField(
        String(localized: "Reminder text", comment: "Custom reminder text field label"), text: $reminder.text,
        prompt: String(localized: "What should it say?", comment: "Custom reminder text field prompt")
      )
      .onSubmit { if reminder.isComplete { onSave() } }

      LazyVGrid(columns: columns, spacing: ZenSpacing.xxs) {
        ForEach(CustomReminder.symbols, id: \.self) { symbol in
          Button {
            reminder.symbol = symbol
          } label: {
            Image(systemName: symbol).accessibilityHidden(true)
          }
          .buttonStyle(ZenIconButtonStyle(size: 40, isSelected: reminder.symbol == symbol))
          .accessibilityLabel(Self.symbolName(symbol))
          .accessibilityAddTraits(reminder.symbol == symbol ? .isSelected : [])
        }
      }

      HStack(spacing: ZenSpacing.md) {
        ZenSegmentedPicker(
          String(localized: "When", comment: "Custom reminder: how it repeats"), selection: rhythm,
          options: Rhythm.allCases, title: Self.title)
        Spacer(minLength: 0)
        switch reminder.timing {
        case .every:
          DurationPicker(
            String(localized: "Repeat every", comment: "Duration picker sheet subject"), value: interval,
            options: SettingsCatalog.commonWellnessFrequencyOptions, minimum: 60)
        case .at(let minute, _):
          ZenMenu(items: timeItems(selected: minute)) {
            PickerPill(text: ZenTimeFormat.string(minuteOfDay: minute, locale: locale))
          }
          .accessibilityLabel(String(localized: "Reminder time", comment: "Custom reminder time of day picker"))
        }
      }
      if case .at = reminder.timing { WeekdayPicker(selection: weekdays) }

      HStack(spacing: ZenSpacing.xs) {
        if !isNew {
          Button(String(localized: "Delete", comment: "Custom reminder delete button"), action: onDelete)
            .buttonStyle(ZenButtonStyle(kind: .text, size: .small))
        }
        Spacer(minLength: 0)
        Button(String(localized: "Cancel", comment: "Duration picker custom sheet: cancel button"), action: onCancel)
          .buttonStyle(ZenButtonStyle(kind: .text, size: .small))
        Button(String(localized: "Save", comment: "Custom reminder save button"), action: onSave)
          .buttonStyle(ZenButtonStyle(kind: .filled, size: .small))
          .disabled(!reminder.isComplete)
      }
    }
    .padding(ZenSpacing.md)
  }

  private var rhythm: Binding<Rhythm> {
    Binding(
      get: { if case .every = reminder.timing { return .every } else { return .at } },
      set: { choice in
        switch (choice, reminder.timing) {
        case (.every, .at): reminder.timing = .every(seconds: 3600)
        case (.at, .every): reminder.timing = .at(minuteOfDay: 9 * 60, weekdays: Set(1...7))
        default: break
        }
      })
  }

  private var interval: Binding<Double> {
    Binding(
      get: { if case .every(let seconds) = reminder.timing { return seconds } else { return 3600 } },
      set: { reminder.timing = .every(seconds: $0) })
  }

  private var weekdays: Binding<Set<Int>> {
    Binding(
      get: { if case .at(_, let days) = reminder.timing { return days } else { return [] } },
      set: { days in
        if case .at(let minute, _) = reminder.timing { reminder.timing = .at(minuteOfDay: minute, weekdays: days) }
      })
  }

  private func timeItems(selected: Int) -> [ZenMenuItem] {
    ZenTimeFormat.options(stepMinutes: 15, including: [selected]).map { minute in
      .action(
        id: "\(minute)", ZenTimeFormat.string(minuteOfDay: minute, locale: locale), isSelected: minute == selected
      ) {
        if case .at(_, let days) = reminder.timing { reminder.timing = .at(minuteOfDay: minute, weekdays: days) }
      }
    }
  }

  private static func title(_ rhythm: Rhythm) -> String {
    switch rhythm {
    case .every: return String(localized: "Repeating", comment: "Custom reminder option: every so often")
    case .at: return String(localized: "Set time", comment: "Custom reminder option: at a time of day")
    }
  }

  static func symbolName(_ symbol: String) -> String {
    switch symbol {
    case "figure.stand": return String(localized: "Standing", comment: "Custom reminder symbol name")
    case "figure.walk": return String(localized: "Walking", comment: "Custom reminder symbol name")
    case "pills.fill": return String(localized: "Pills", comment: "Custom reminder symbol name")
    case "fork.knife": return String(localized: "Meal", comment: "Custom reminder symbol name")
    case "cup.and.saucer.fill": return String(localized: "Cup", comment: "Custom reminder symbol name")
    case "leaf.fill": return String(localized: "Leaf", comment: "Custom reminder symbol name")
    case "sun.max.fill": return String(localized: "Sun", comment: "Custom reminder symbol name")
    case "moon.fill": return String(localized: "Moon", comment: "Custom reminder symbol name")
    case "heart.fill": return String(localized: "Heart", comment: "Custom reminder symbol name")
    case "lungs.fill": return String(localized: "Lungs", comment: "Custom reminder symbol name")
    case "dumbbell.fill": return String(localized: "Dumbbell", comment: "Custom reminder symbol name")
    case "phone.fill": return String(localized: "Phone", comment: "Custom reminder symbol name")
    case "book.fill": return String(localized: "Book", comment: "Custom reminder symbol name")
    case "pawprint.fill": return String(localized: "Paw print", comment: "Custom reminder symbol name")
    case "star.fill": return String(localized: "Star", comment: "Custom reminder symbol name")
    default: return String(localized: "Bell", comment: "Custom reminder symbol name")
    }
  }
}
