import SuperZenCore
import SwiftUI

struct WeeklyReviewSection: View {
  @ObservedObject var model: WeeklyReviewModel

  var body: some View {
    if let review = model.review {
      PageSection(
        String(localized: "Your last week", comment: "Weekly review section title"),
        subtitle: Self.dates(of: review.week)
      ) {
        TileGrid {
          ForEach(Self.figures(of: review)) { figure in
            StatTile(figure.title, value: figure.value, caption: figure.caption, icon: figure.icon)
          }
        }
        answer(for: review)
      }
      .onAppear { model.markSeen() }
    }
  }

  @ViewBuilder private func answer(for review: WeeklyReview) -> some View {
    if let suggestion = model.suggestion {
      Card {
        SettingRow(suggestion.title, subtitle: suggestion.reason(for: review.figures), icon: "lightbulb.fill") {
          HStack(spacing: ZenSpacing.xs) {
            Button(String(localized: "Not now", comment: "Button that hides an offer"), action: model.dismiss)
              .buttonStyle(ZenButtonStyle(kind: .text, size: .small))
            Button(String(localized: "Apply", comment: "Weekly review button: use the suggestion"), action: model.apply)
              .buttonStyle(ZenButtonStyle(kind: .filled, size: .small))
          }
        }
      }
    } else if let title = model.appliedTitle {
      Card {
        SettingRow(
          String(localized: "Applied to your settings", comment: "Weekly review: the suggestion is now in use"),
          subtitle: title,
          icon: "checkmark"
        ) {
          Button(String(localized: "Undo", comment: "Weekly review button: put the setting back"), action: model.undo)
            .buttonStyle(ZenButtonStyle(kind: .text, size: .small))
        }
      }
    } else if !model.isAnswered {
      Card {
        SettingRow(
          String(localized: "A steady week. Nothing to change.", comment: "Weekly review without a suggestion"),
          icon: "checkmark"
        ) {
          Button(String(localized: "Got it", comment: "Weekly review button: acknowledge"), action: model.dismiss)
            .buttonStyle(ZenButtonStyle(kind: .text, size: .small))
        }
      }
    }
  }

  struct Figure: Identifiable, Equatable {
    let title: String
    let value: String
    let caption: String?
    let icon: String
    var id: String { title }
  }

  static func dates(of week: DateInterval) -> String {
    (week.start..<week.end.addingTimeInterval(-1)).formatted(.interval.month(.abbreviated).day())
  }

  static func figures(of review: WeeklyReview) -> [Figure] {
    func figure(_ title: String, _ icon: String, _ value: (WeekFigures) -> String) -> Figure {
      Figure(title: title, value: value(review.figures), caption: review.previous.map { was(value($0)) }, icon: icon)
    }
    return [
      figure(String(localized: "Focus time", comment: "Weekly review figure"), "timer") {
        InsightsFormat.duration($0.focus)
      },
      figure(String(localized: "Breaks taken", comment: "Weekly review figure"), "cup.and.saucer") {
        $0.breaksTaken.formatted()
      },
      figure(String(localized: "Breaks skipped", comment: "Weekly review figure"), "forward.end") {
        ReviewSuggestion.percent($0.skipRate)
      },
      figure(String(localized: "Days with focus", comment: "Weekly review figure"), "calendar") {
        $0.activeDays.formatted()
      },
    ]
  }

  private static func was(_ value: String) -> String {
    String(localized: "\(value) the week before", comment: "Weekly review comparison, argument is the older figure")
  }
}

struct WeeklyReviewNotice: View {
  @ObservedObject var model: WeeklyReviewModel
  let onOpen: () -> Void

  var body: some View {
    if let review = model.review, !model.isSeen {
      VStack(alignment: .leading, spacing: ZenSpacing.sm) {
        Text(Self.summary(of: review.figures))
          .font(ZenFont.bodySmall)
          .foregroundStyle(ZenColor.onSurfaceVariant)
          .fixedSize(horizontal: false, vertical: true)
        HStack(spacing: ZenSpacing.xs) {
          Button(String(localized: "See your week", comment: "Menu bar popover button: open the weekly review")) {
            model.markSeen()
            onOpen()
          }
          .buttonStyle(ZenButtonStyle(kind: .tonal, size: .small))
          Button(String(localized: "Not now", comment: "Button that hides an offer")) { model.markSeen() }
            .buttonStyle(ZenButtonStyle(kind: .text, size: .small))
        }
      }
      .padding(ZenSpacing.md)
      .frame(maxWidth: .infinity, alignment: .leading)
      .zenSurface(cornerRadius: ZenRadius.md)
    }
  }

  static func summary(of week: WeekFigures) -> String {
    String(
      localized: "Last week: \(InsightsFormat.duration(week.focus)) of focus, \(week.breaksTaken) breaks taken.",
      comment: "Menu bar popover weekly review notice: a duration, then how many breaks")
  }
}
