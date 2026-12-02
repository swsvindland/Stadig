import FoodDatabase
import NutritionEngine
import SwiftUI
import SystemCore

// The menu bar's Today is the one thread left: its meals' headers are these, and its rows and Log's
// meal cards word a food the way `ThreadRow` does.

/// A meal's time, its calories, and Undo while it's fresh.
struct ThreadHeader: View {
    let moment: Moment
    let fresh: Bool
    let undo: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Text(Format.time(moment.start)).eyebrow()
            Spacer()
            if fresh {
                Button(action: undo) {
                    // A fingertip's room to hit, in the 30 points the header gives it.
                    Text("Undo").frame(minWidth: 44, minHeight: 44).contentShape(.rect)
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Ink.words(.accentColor))
                .buttonStyle(.plain)
                .padding(.vertical, -7)
                .accessibilityIdentifier("today.undo")
            }
            Text(Format.kcal(moment.nutrients.kcal)).font(.caption.monospacedDigit()).foregroundStyle(Ink.text3)
        }
        .textCase(nil)
        .padding(.horizontal, -6)
    }
}

/// How a food's row words it: its amount, and the macro it's most of.
enum ThreadRow {
    /// "Chobani · 170 g", or for an estimate waiting to be confirmed "1 cup · 158 g · estimate".
    static func caption(_ entry: FoodEntry, estimate: Bool) -> String {
        let amount = estimate && entry.amountLabel.hasPrefix("≈ ") ? String(entry.amountLabel.dropFirst(2)) : entry.amountLabel
        return ([entry.brand, amount].compactMap { $0 }.filter { !$0.isEmpty } + (estimate ? ["estimate"] : [])).joined(separator: " · ")
    }

    /// The macro giving most of a food's calories: "54 P" for chicken, "60 C" for rice.
    static func lead(_ n: Nutrients) -> (grams: Double, letter: String, color: Color)? {
        let options: [(Double, Double, String, Color)] = [
            (n.protein * 4, n.protein, "P", Ink.protein), (n.carbs * 4, n.carbs, "C", Ink.carbs), (n.fat * 9, n.fat, "F", Ink.fat),
        ]
        guard let best = options.max(by: { $0.0 < $1.0 }), best.0 > 0 else { return nil }
        return (best.1, best.2, best.3)
    }
}
