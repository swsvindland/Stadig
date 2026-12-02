import NutritionEngine
import SwiftUI
import SystemCore

/// The Supplements tab's hero: what's left to take as the number ("2 to take today", "1 of 3 taken"
/// beside it), and once nothing's left, what was taken ("3 taken today", "All done" or "1 skipped"
/// beside it), over a short ruler for each time of day that has doses, filling as they're marked,
/// the time of day it is now lit under its ruler.
struct SupplementsHero: View {
    @Environment(AppModel.self) private var model
    let day: Day

    var body: some View {
        let summary = SupplementPlan.summary(model.doses(on: day))
        let now = day == model.today ? model.currentDoseTime : nil
        let number = Measure(
            value: summary.heroCount.formatted(), unit: day == model.today ? "\(summary.heroUnit) today" : summary.heroUnit, size: 48,
            weight: .heavy
        )
        .foregroundStyle(Ink.text)
        let beside = Text(summary.progressLabel).font(.caption).foregroundStyle(Ink.text3)
        VStack(alignment: .leading, spacing: 8) {
            // `HeroRow`, on the number's baseline rather than its foot, as the board has it.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    number
                    Spacer(minLength: 8)
                    beside.lineLimit(1)
                }
                VStack(alignment: .leading, spacing: 4) {
                    number
                    beside
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if !summary.times.isEmpty {
                VStack(spacing: 6) {
                    HStack(spacing: 4) {
                        ForEach(summary.times) { time in
                            Ruler(value: Double(time.done) / Double(time.total))
                        }
                    }
                    HStack(spacing: 4) {
                        ForEach(summary.times) { time in
                            ScaleLabel(time.time.label, highlighted: time.time == now)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                // The rulers are the only place each time's doses show: said in words.
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(summary.timesLabel)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("supplements.hero")
    }
}

extension DoseSummary {
    var total: Int { open + taken + skipped }

    /// With nothing left to take, folded into a line: "All 3 taken", or "3 taken, 1 skipped".
    var markedLabel: String { skipped == 0 ? "All \(taken) taken" : "\(taken) taken, \(skipped) skipped" }

    /// Whether the day's doses are all marked, so the hero counts what was taken rather than a 0 left.
    var allMarked: Bool { total > 0 && open == 0 }

    /// The hero's number: what's left to take, and once that's none, what was taken.
    var heroCount: Int { allMarked ? taken : open }

    /// What the hero's number counts, before "today".
    var heroUnit: String { allMarked ? "taken" : "to take" }

    /// Beside the number: "1 of 3 taken" while some are left; then "All done", or what was skipped,
    /// since the number says what was taken (and Today's line under it says both).
    var progressLabel: String {
        if total == 0 { return "None due" }
        if open > 0 { return "\(taken) of \(total) taken" }
        return skipped == 0 ? "All done" : "\(skipped) skipped"
    }

    /// The rulers for VoiceOver: "Morning done, Evening 1 of 2 done, Bedtime to take".
    var timesLabel: String {
        times.map { time in
            switch time.done {
            case time.total: "\(time.time.label) done"
            case 0: "\(time.time.label) to take"
            default: "\(time.time.label) \(time.done) of \(time.total) done"
            }
        }
        .joined(separator: ", ")
    }
}
