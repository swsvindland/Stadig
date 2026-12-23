import Foundation
import SystemCore

/// How a food's row words it: its amount, and the macro it's most of.
public enum FoodRowFacts {
    /// The macro giving most of a food's calories.
    public enum Lead: String, Sendable { case protein, carbs, fat }

    /// "Chobani · 170 g", or for an estimate waiting to be confirmed "1 cup · 158 g · estimate".
    public static func caption(_ entry: FoodEntry, estimate: Bool) -> String {
        let amount = estimate && entry.amountLabel.hasPrefix("≈ ") ? String(entry.amountLabel.dropFirst(2)) : entry.amountLabel
        return ([entry.brand, amount].compactMap { $0 }.filter { !$0.isEmpty } + (estimate ? ["estimate"] : [])).joined(separator: " · ")
    }

    /// The macro giving most of a food's calories, and its grams: 54 of protein for chicken, 60 of
    /// carbs for rice.
    public static func lead(_ n: Nutrients) -> (macro: Lead, grams: Double)? {
        let options: [(kcal: Double, grams: Double, macro: Lead)] = [
            (n.protein * 4, n.protein, .protein), (n.carbs * 4, n.carbs, .carbs), (n.fat * 9, n.fat, .fat),
        ]
        guard let best = options.max(by: { $0.kcal < $1.kcal }), best.kcal > 0 else { return nil }
        return (best.macro, best.grams)
    }
}

/// What foods just logged count as, after "Logged …": their calories, or the caffeine of a drink
/// with next to none.
public enum LoggedAmount: Hashable, Sendable {
    case kcal(Double)
    /// Milligrams.
    case caffeine(Double)

    public init(_ entries: [FoodEntry]) {
        let kcal = entries.map(\.nutrients.kcal).reduce(0, +)
        let caffeine = entries.compactMap { $0.micros?["caffeine"] }.reduce(0, +)
        self = kcal < 15 && caffeine >= 1 ? .caffeine(caffeine) : .kcal(kcal)
    }
}
