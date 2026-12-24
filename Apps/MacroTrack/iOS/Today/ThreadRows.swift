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
    static func caption(_ entry: FoodEntry, estimate: Bool) -> String { FoodRowFacts.caption(entry, estimate: estimate) }

    /// The macro giving most of a food's calories: "54 P" for chicken, "60 C" for rice.
    static func lead(_ n: Nutrients) -> (grams: Double, letter: String, color: Color)? {
        guard let lead = FoodRowFacts.lead(n) else { return nil }
        switch lead.macro {
        case .protein: return (lead.grams, "P", Ink.protein)
        case .carbs: return (lead.grams, "C", Ink.carbs)
        case .fat: return (lead.grams, "F", Ink.fat)
        }
    }
}
