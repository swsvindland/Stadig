import FoodDatabase
import Foundation
import NutritionEngine
import SystemCore

/// Log entries made from foods: a food at an amount, an entry at a new one, and either at the numbers
/// the person corrected the food to.
public enum FoodEntries {
    /// A ready-to-save entry for a food and portion. A drink keeps its fluid, and its caffeine when the
    /// catalog didn't list it (a café latte, a can without it). Its day is `date`'s in the device's time
    /// zone, and its `updatedAt` the device's clock: a caller answering for another zone or another
    /// moment sets both itself.
    public static func entry(
        for food: Food, count: Double, unit: PortionUnit, source: EntrySource, confidence: Double? = nil, date: Date
    ) -> FoodEntry {
        let amount = FoodUnits.amount(count, unit)
        var micros = FoodUnits.micros(food, count: count, unit: unit)
        let drink =
            Hydration.isDrink("\(food.name) \(food.brand ?? "")")
            || (food.basis == .ml && !notDrunk.contains { food.name.localizedCaseInsensitiveContains($0) })
        if drink, micros["caffeine"] == nil, let mg = Caffeine.estimate(name: food.name, brand: food.brand, grams: amount) {
            micros["caffeine"] = mg
        }
        return FoodEntry(
            date: date, name: food.name, brand: food.brand, foodID: food.id,
            amountLabel: FoodUnits.entryLabel(for: food, count: count, unit: unit, estimate: confidence != nil),
            grams: amount, unitID: unit.id, count: count, nutrients: FoodUnits.nutrients(food, count: count, unit: unit),
            micros: micros, processing: food.processing, fermented: food.fermented,
            fluid: drink ? amount : nil, source: source, confidence: confidence)
    }

    /// Foods sold by the millilitre that aren't drunk.
    private static let notDrunk = [
        "oil", "sauce", "syrup", "vinegar", "dressing", "ketchup", "mayo", "honey", "cream", "creamer", "soup",
        "spray", "extract", "marinade", "gravy",
    ]

    /// An entry at a new amount, with what it knew beyond the food scaling along with it (a drink's
    /// caffeine, when the catalog didn't list it, and its fluid). A food that's gone from the catalog,
    /// or never was in it (a quick add, an estimate), scales by `count` as a multiplier, which its label
    /// says in `locale`.
    public static func rescaled(
        _ entry: FoodEntry, food: Food?, unit: PortionUnit?, count: Double, locale: Locale = .current
    ) -> FoodEntry {
        var updated = entry
        if let food, let unit {
            let amount = FoodUnits.amount(count, unit)
            var micros = FoodUnits.micros(food, count: count, unit: unit)
            let ratio = entry.grams.flatMap { $0 > 0 ? amount / $0 : nil }
            if micros["caffeine"] == nil, let mg = entry.micros?["caffeine"], let ratio { micros["caffeine"] = mg * ratio }
            updated.nutrients = FoodUnits.nutrients(food, count: count, unit: unit)
            updated.micros = micros
            updated.fluid = entry.fluid.map { fluid in ratio.map { fluid * $0 } ?? fluid }
            updated.amountLabel = FoodUnits.entryLabel(for: food, count: count, unit: unit, estimate: entry.isEstimate)
            updated.grams = amount
            updated.unitID = unit.id
            updated.count = count
        } else if count != 1 {
            updated.nutrients = entry.nutrients.scaled(count)
            updated.micros = entry.micros?.mapValues { $0 * count }
            updated.fluid = entry.fluid.map { $0 * count }
            updated.amountLabel = "\(AmountChoices.number(count, locale: locale)) × \(entry.amountLabel)"
            updated.grams = entry.grams.map { $0 * count }
        }
        return updated
    }

    // MARK: Corrected numbers

    /// Search results with the person's numbers in place of the catalog's.
    public static func corrected(_ matches: [FoodMatch], by corrections: [String: Food]) -> [FoodMatch] {
        guard !corrections.isEmpty else { return matches }
        return matches.map { match in
            var match = match
            match.food = corrections[match.food.id] ?? match.food
            return match
        }
    }

    /// An entry with the person's numbers for its food, when they've corrected it since the entry
    /// was made: a copy logged again (Log Again, a moment, a saved meal, Same as yesterday) or a
    /// catalog match (a description, a photo) gets the same amount at their numbers. An entry
    /// whose amount isn't known keeps its own.
    public static func withCorrection(_ entry: FoodEntry, from corrections: [String: Food]) -> FoodEntry {
        guard let id = entry.foodID, let food = corrections[id], entry.grams != nil || entry.count != nil else { return entry }
        let amount = FoodUnits.logged(for: food, unitID: entry.unitID, count: entry.count, amount: entry.grams)
        var fresh = self.entry(
            for: food, count: amount.count, unit: amount.unit, source: entry.source, confidence: entry.confidence, date: entry.date)
        guard fresh.nutrients != entry.nutrients || fresh.name != entry.name || fresh.brand != entry.brand else { return entry }
        fresh.id = entry.id
        fresh.day = entry.day
        fresh.updatedAt = entry.updatedAt
        fresh.loggedAt = entry.loggedAt
        return fresh
    }
}
