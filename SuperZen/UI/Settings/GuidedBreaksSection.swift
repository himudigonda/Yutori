import SuperZenCore
import SwiftUI

struct GuidedBreaksSection: View {
  @AppStorage(SettingKey.guidedBreaksEnabled) private var enabled = GuideSettings().enabled
  @AppStorage(SettingKey.guidedBreakStyle) private var styleRaw = GuideSettings().style.rawValue
  @AppStorage(SettingKey.guidedBreaksSeatedOnly) private var seatedOnly = GuideSettings().seatedOnly
  @AppStorage(SettingKey.guidedExercisesOff) private var offCSV = ""
  @AppStorage(SettingKey.guidedExerciseOrder) private var orderCSV = ""
  @AppStorage(SettingKey.guidedCustomExercises) private var customJSON = CustomExercise.json(from: [])
  @State private var showsExercises = false
  @State private var draft: CustomExercise?

  private var guide: GuideSettings {
    var guide = GuideSettings()
    guide.off = Set(GuideSettings.ids(fromCSV: offCSV))
    guide.order = GuideSettings.ids(fromCSV: orderCSV)
    guide.custom = CustomExercise.list(fromJSON: customJSON)
    return guide
  }

  var body: some View {
    CardSection(
      String(localized: "Guided breaks", comment: "Break schedule section title"),
      subtitle: String(
        localized: "Breaks of 2 minutes or more walk you through short steps.",
        comment: "Break schedule guided breaks subtitle")
    ) {
      LabeledToggle(
        String(localized: "Guide me through breaks", comment: "Guided breaks row title"), isOn: $enabled)
      CardDivider()
      Group {
        SettingRow(String(localized: "Steps", comment: "Guided breaks row title for the kind of steps")) {
          MenuPicker(
            String(localized: "Steps", comment: "Guided breaks row title for the kind of steps"),
            selection: $styleRaw, options: GuideStyle.allCases.map(\.rawValue),
            label: { (GuideStyle(rawValue: $0) ?? .mixed).title })
        }
        CardDivider()
        LabeledToggle(
          String(localized: "Seated steps only", comment: "Guided breaks row title"),
          subtitle: String(
            localized: "Leaves out anything that needs you to stand up", comment: "Guided breaks row subtitle"),
          isOn: $seatedOnly)
        CardDivider()
        exerciseList
      }
      .disabled(!enabled)
    }
  }
  @ViewBuilder private var exerciseList: some View {
    let exercises = guide.exercises
    let onCount = exercises.filter { !guide.off.contains($0.id) }.count
    SettingRow(
      String(localized: "Exercises", comment: "Guided breaks row title for the exercise list"),
      subtitle: String(
        localized: "\(onCount) of \(exercises.count) on", comment: "Guided breaks exercise count, on and total")
    ) {
      PillButton(
        showsExercises
          ? String(localized: "Hide", comment: "Guided breaks exercise list button")
          : String(localized: "Show", comment: "Guided breaks exercise list button")
      ) {
        showsExercises.toggle()
        draft = nil
      }
    }
    if showsExercises {
      ForEach(Array(exercises.enumerated()), id: \.element.id) { index, step in
        CardDivider()
        if let draft, draft.id == step.id {
          editor
        } else {
          row(step, index: index, count: exercises.count)
        }
      }
      CardDivider()
      if let draft, !guide.custom.contains(where: { $0.id == draft.id }) {
        editor
      } else {
        HStack {
          Spacer(minLength: 0)
          PillButton(String(localized: "New exercise", comment: "Guided breaks add exercise button")) {
            draft = CustomExercise(title: "", text: "")
          }
        }
        .disabled(guide.custom.count >= CustomExercise.listLimit)
        .padding(ZenSpacing.md)
      }
    }
  }

  private func row(_ step: GuidedStep, index: Int, count: Int) -> some View {
    SettingRow(
      step.title, subtitle: "\(DurationFormat.compact(step.duration)) · \(step.text)", icon: step.symbolName
    ) {
      HStack(spacing: ZenSpacing.xs) {
        moveButton(
          String(localized: "Move \(step.title) up", comment: "Guided exercise reorder button"),
          symbol: "chevron.up", id: step.id, distance: -1
        )
        .disabled(index == 0)
        moveButton(
          String(localized: "Move \(step.title) down", comment: "Guided exercise reorder button"),
          symbol: "chevron.down", id: step.id, distance: 1
        )
        .disabled(index == count - 1)
        if case .custom(let exercise) = step {
          Button {
            draft = exercise
          } label: {
            Image(systemName: "pencil").accessibilityHidden(true)
          }
          .buttonStyle(.zenIcon)
          .accessibilityLabel(
            String(localized: "Edit \(step.title)", comment: "Guided exercise edit button, argument is its title"))
        }
        Toggle(step.title, isOn: isOn(step.id))
          .toggleStyle(.zenSwitch)
          .labelsHidden()
      }
    }
  }

  private func moveButton(_ label: String, symbol: String, id: String, distance: Int) -> some View {
    Button {
      orderCSV = GuideSettings.csv(from: guide.order(moving: id, by: distance))
    } label: {
      Image(systemName: symbol).accessibilityHidden(true)
    }
    .buttonStyle(.zenIcon)
    .accessibilityLabel(label)
  }

  private func isOn(_ id: String) -> Binding<Bool> {
    Binding(
      get: { !guide.off.contains(id) },
      set: { isOn in
        var off = guide.off
        if isOn { off.remove(id) } else { off.insert(id) }
        offCSV = GuideSettings.csv(from: off.sorted())
      })
  }

  @ViewBuilder private var editor: some View {
    if let draft {
      let binding = Binding(get: { draft }, set: { self.draft = $0 })
      let isNew = !guide.custom.contains { $0.id == draft.id }
      VStack(alignment: .leading, spacing: ZenSpacing.md) {
        ZenTextField(String(localized: "Title", comment: "Guided exercise title field label"), text: binding.title)
        ZenTextField(
          String(localized: "Instruction", comment: "Guided exercise instruction field label"), text: binding.text)
        HStack(spacing: ZenSpacing.xs) {
          MenuPicker(
            String(localized: "Duration", comment: "Guided exercise duration picker"), selection: binding.duration,
            options: CustomExercise.durations, label: { DurationFormat.compact($0) })
          Spacer(minLength: 0)
          if !isNew {
            Button(String(localized: "Delete", comment: "Custom reminder delete button")) {
              customJSON = CustomExercise.json(from: guide.custom.filter { $0.id != draft.id })
              self.draft = nil
            }
            .buttonStyle(ZenButtonStyle(kind: .text, size: .small))
          }
          Button(String(localized: "Cancel", comment: "Duration picker custom sheet: cancel button")) {
            self.draft = nil
          }
          .buttonStyle(ZenButtonStyle(kind: .text, size: .small))
          Button(String(localized: "Save", comment: "Custom reminder save button")) {
            customJSON = CustomExercise.json(from: CustomExercise.saving(draft, in: guide.custom))
            self.draft = nil
          }
          .buttonStyle(ZenButtonStyle(kind: .filled, size: .small))
          .disabled(!draft.isComplete)
        }
      }
      .padding(ZenSpacing.md)
    }
  }
}
