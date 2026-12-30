import SwiftUI

struct PersonalTextSection: View {
  @AppStorage(SettingKey.customAffirmations) private var storedJSON = PersonalText.json(from: [])
  @State private var draft = ""

  private var lines: [String] { PersonalText.list(fromJSON: storedJSON) }
  private var extended: [String] { PersonalText.adding(draft, to: lines) }

  var body: some View {
    CardSection(
      String(localized: "Your affirmations", comment: "Wellness settings section title"),
      subtitle: String(
        localized: "Add your own lines and affirmations will use only these.",
        comment: "Wellness settings section subtitle for custom affirmations")
    ) {
      ForEach(lines, id: \.self) { line in
        SettingRow(line) {
          Button {
            storedJSON = PersonalText.json(from: lines.filter { $0 != line })
          } label: {
            Image(systemName: "trash")
              .accessibilityHidden(true)
          }
          .buttonStyle(.zenIcon)
          .accessibilityLabel(
            String(localized: "Remove \(line)", comment: "Custom affirmation remove button, argument is the line"))
        }
        CardDivider()
      }
      HStack(spacing: ZenSpacing.sm) {
        ZenTextField(
          String(localized: "New affirmation", comment: "Custom affirmation text field label"),
          text: $draft,
          prompt: String(localized: "Write something kind to yourself", comment: "Custom affirmation prompt")
        )
        .onSubmit(add)
        PillButton(String(localized: "Add", comment: "Custom affirmation add button"), action: add)
          .disabled(extended == lines)
      }
      .padding(ZenSpacing.md)
    }
  }

  private func add() {
    storedJSON = PersonalText.json(from: extended)
    draft = ""
  }
}
