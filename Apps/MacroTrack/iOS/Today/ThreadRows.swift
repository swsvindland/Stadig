import FoodDatabase
import NutritionEngine
import SwiftUI
import SystemCore

// The thread's rows, still drawn by Log's meals and the menu bar's Today.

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

/// A food on the thread: its marker, name and amount, and its calories with the macro it's most of.
struct ThreadRow: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let entry: FoodEntry
    var later = false
    /// Estimated from words typed, and not yet confirmed: said in words rather than with a ≈.
    var estimate = false

    var body: some View {
        let lead = Self.lead(entry.nutrients)
        HStack(spacing: 12) {
            if later { LaterMark() }
            FoodTile(name: entry.name, size: 40, fill: Ink.surface)
            VStack(alignment: .leading, spacing: 2) {
                // How someone would say it ("Chicken breast, roasted"); the full name is on its amount.
                // A line each, until the accessibility sizes leave a line a word or two.
                Text(FoodLabel.short(entry.name)).font(.body.weight(.medium)).foregroundStyle(Ink.text)
                    .lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
                Text(Self.caption(entry, estimate: estimate))
                    .font(.caption).foregroundStyle(Ink.text3).lineLimit(typeSize.isAccessibilitySize ? 2 : 1)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(entry.isEstimate ? "≈" : "")\(Format.whole(entry.nutrients.kcal))").font(.body.weight(.semibold).monospacedDigit())
                    .foregroundStyle(Ink.text)
                if let lead {
                    Text("\(Format.whole(lead.grams)) \(lead.letter)").font(.caption.weight(.medium).monospacedDigit()).foregroundStyle(
                        Ink.words(lead.color))
                }
            }
        }
        .setBack(later, opacity: 0.55)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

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
