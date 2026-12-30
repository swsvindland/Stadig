import FoodDatabase
import Foundation
import NutritionEngine
import SystemCore

/// What a search for a supplement lists, and what a row says is in it.
public enum SupplementMatches {
    /// The person's own bottles by name or brand first, then the label catalog's without those. Which letters are the same, big and small,
    /// is `locale`'s to say.
    public static func list(_ query: String, stack: [SupplementFacts], labels: SupplementCatalog?, locale: Locale) -> [SupplementFacts] {
        let own = stack.filter { $0.title.range(of: query, options: .caseInsensitive, locale: locale) != nil }
        return own + (labels?.search(query) ?? []).filter { facts in !own.contains { $0.id == facts.id } }
    }

    /// The two things worth saying of what's in one: caffeine before all, then what gives the most of a day's need.
    public static func highlights(_ facts: SupplementFacts) -> [(info: NutrientInfo, value: Double)] {
        let amounts = facts.amounts
        let ranked = Micronutrients.all.filter { $0.goal == .atLeast || $0.key == "caffeine" }
            .compactMap { info -> (info: NutrientInfo, value: Double, share: Double)? in
                guard let value = amounts[info.key], value > 0 else { return nil }
                let need = Micronutrients.target(info.key, sex: .unspecified, age: 35, kcal: 2000) ?? 1
                return (info, value, info.key == "caffeine" ? .infinity : value / need)
            }
        return ranked.sorted { $0.share > $1.share }.prefix(2).map { ($0.info, $0.value) }
    }
}
