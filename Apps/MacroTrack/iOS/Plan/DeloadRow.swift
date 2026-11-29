import NutritionEngine
import SwiftUI
import SystemCore

/// Stadig Lift's deload week, running or next, and what it does to the targets here: the two apps
/// deload the same week, and this is where that shows before it comes. Beside the next check-in,
/// in its shape, but with nowhere to go.
struct DeloadRow: View {
    @Environment(AppModel.self) private var model
    let deload: DeloadWeek

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "pause.circle").font(.title3.weight(.light)).foregroundStyle(Ink.text2).frame(width: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Ink.text)
                if let line = deload.line {
                    Text(line).font(.caption).foregroundStyle(Ink.text3).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            if deload.changesCalories, let kcal = deload.targets.kcal {
                Text(Format.kcal(kcal)).font(.subheadline.monospacedDigit()).foregroundStyle(Ink.text2).lineLimit(1)
            }
        }
        .frame(minHeight: 36)
        .padding(.vertical, 12)
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.cardBackground, in: .rect(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("plan.deload")
    }

    /// "Deload week from Monday", or while it runs, "Deload week, through Sunday".
    var title: String {
        let today = model.today
        return deload.days.start > today
            ? "Deload week from \(Format.prepDay(deload.days.start, today: today))"
            : "Deload week, through \(Format.prepDay(deload.days.end, today: today))"
    }
}
