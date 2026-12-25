import FoodDatabase
import Foundation
import NutritionEngine
import SystemCore

/// A food that closes a nutrient gap, at a portion people eat: one tap to log. Which foods and
/// portions count is `FoodFix`'s; this finds them in the catalog and the person's foods.
public struct MicroFix: Hashable, Sendable {
    public var nutrient: NutrientInfo
    public var food: Food
    public var unit: PortionUnit
    public var count: Double
    /// How much of the nutrient the portion has.
    public var amount: Double
    public var kcal: Double
    /// One the person already eats.
    public var yours: Bool

    public var portion: String { FoodUnits.label(count: count, unit: unit) }

    /// The best fix: the most of the nutrient for the calories, at an ordinary portion that covers
    /// enough of the target, with the person's own foods preferred. Nil when `isCancelled` said so part-way.
    public static func find(
        for nutrient: NutrientInfo, target: Double, personal: [PersonalFood], catalog: FoodCatalog, isCancelled: () -> Bool = { false }
    ) -> MicroFix? {
        func make(_ food: Food, _ unit: PortionUnit, _ count: Double, yours: Bool) -> MicroFix? {
            let n = FoodUnits.nutrients(food, count: count, unit: unit)
            let amount = nutrient.key == "fiber" ? n.fiber : FoodUnits.micros(food, count: count, unit: unit)[nutrient.key]
            // Calories are `FoodFix.portion`'s to judge: it offers only a portion that fits.
            guard let amount, FoodFix.covers(amount, target: target) else { return nil }
            return MicroFix(nutrient: nutrient, food: food, unit: unit, count: count, amount: amount, kcal: n.kcal, yours: yours)
        }
        func fix(_ food: Food, lastUnitID: String?, lastCount: Double?, lastAmount: Double?, yours: Bool) -> MicroFix? {
            guard food.isPlausible else { return nil }
            let s = FoodUnits.suggested(for: food, lastUnitID: lastUnitID, lastCount: lastCount, lastAmount: lastAmount)
            return FoodFix.portion(
                usual: make(food, s.unit, s.count, yours: yours),
                others: FoodFix.otherPortions(of: food).compactMap { make(food, $0.unit, $0.count, yours: yours) }, kcal: \.kcal)
        }
        var options: [MicroFix] = []
        for p in personal {
            // Superseded by a newer search: stop rather than finish for nothing.
            if isCancelled() { return nil }
            if let found = fix(p.food, lastUnitID: p.lastUnitID, lastCount: p.lastCount, lastAmount: p.lastAmount, yours: true) {
                options.append(found)
            }
        }
        for name in FoodFix.nutrientStaples[nutrient.key] ?? [] {
            if isCancelled() { return nil }
            guard let match = catalog.candidates(name: name, brand: nil, limit: 3).first, match.score >= FoodFix.minimumMatchScore,
                let found = fix(match.food, lastUnitID: nil, lastCount: nil, lastAmount: nil, yours: false),
                !options.contains(where: { $0.food.id == found.food.id })
            else { continue }
            options.append(found)
        }
        return FoodFix.best(options, amount: \.amount, kcal: \.kcal, yours: \.yours)
    }
}

/// A fermented food at a portion people eat, for a week short of them: one tap to log. What to
/// offer and at what portion is `FoodFix`'s; this finds it. (The swap for an ultra-processed food
/// is `QualitySwap`, in NutritionEngine.)
public struct FermentedFix: Hashable, Sendable {
    public var food: Food
    public var unit: PortionUnit
    public var count: Double
    public var kcal: Double
    /// One the person already eats.
    public var yours: Bool

    public var portion: String { FoodUnits.label(count: count, unit: unit) }

    /// The person's own fermented foods first (the one they log most), else the first everyday one
    /// the catalog has. Nil when `isCancelled` said so part-way.
    public static func find(personal: [PersonalFood], catalog: FoodCatalog, isCancelled: () -> Bool = { false }) -> FermentedFix? {
        let yours = personal.filter { $0.food.fermented ?? Fermented.isFermented($0.food.name) }
            .filter { $0.food.processing != .ultraProcessed }
            .sorted { $0.score > $1.score }
        for p in yours {
            if isCancelled() { return nil }
            if let fix = make(p.food, lastUnitID: p.lastUnitID, lastCount: p.lastCount, lastAmount: p.lastAmount, yours: true) { return fix }
        }
        for name in FoodFix.fermentedStaples {
            if isCancelled() { return nil }
            guard let match = catalog.candidates(name: name, brand: nil, limit: 3).first, match.score >= FoodFix.minimumMatchScore,
                match.food.fermented == true || Fermented.isFermented(match.food.name),
                let fix = make(match.food, lastUnitID: nil, lastCount: nil, lastAmount: nil, yours: false)
            else { continue }
            return fix
        }
        return nil
    }

    /// The usual portion, unless it's a whole container: then the portion nearest a snack's calories.
    static func make(_ food: Food, lastUnitID: String?, lastCount: Double?, lastAmount: Double?, yours: Bool) -> FermentedFix? {
        guard food.isPlausible else { return nil }
        func option(_ unit: PortionUnit, _ count: Double) -> FermentedFix {
            FermentedFix(food: food, unit: unit, count: count, kcal: FoodUnits.nutrients(food, count: count, unit: unit).kcal, yours: yours)
        }
        let s = FoodUnits.suggested(for: food, lastUnitID: lastUnitID, lastCount: lastCount, lastAmount: lastAmount)
        return FoodFix.portion(
            usual: option(s.unit, s.count), others: FoodFix.otherPortions(of: food).map { option($0.unit, $0.count) }, kcal: \.kcal)
    }
}

extension FoodFix {
    /// What to try when a food's usual portion is a whole container ("1 bottle" of kefir is a
    /// quart): one of each of its own portions and servings, and the weights `gramPortions` lists.
    static func otherPortions(of food: Food) -> [(unit: PortionUnit, count: Double)] {
        let units = FoodUnits.units(for: food)
        var options = units.filter { $0.kind == .portion || $0.kind == .serving }.map { (unit: $0, count: 1.0) }
        if let grams = units.first(where: { $0.kind == .mass && $0.amount == 1 }) { options += gramPortions.map { (unit: grams, count: $0) } }
        return options
    }
}
