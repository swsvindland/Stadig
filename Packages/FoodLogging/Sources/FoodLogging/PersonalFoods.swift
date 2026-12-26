import FoodDatabase
import Foundation
import NutritionEngine

/// The foods a person eats, best first, each with the portion they last had, so a search finds them
/// before the catalog's and an amount opens where they left it.
public struct PersonalFoods: Sendable {
    /// More than anyone eats from, and few enough to rank a search against.
    public static let limit = 400

    public var foods: [PersonalFood]
    /// The foods by id as they were read, for the caller to keep and pass back as `known`. Never one
    /// the person corrected: a correction taken away gives the catalog's back.
    public var read: [String: Food]

    /// Logged foods by frequency and recency (each time eaten counts half as much for every thirty days
    /// since), plus favourites and the person's own foods; foods level on that go by name, then by id.
    /// `known` are foods read before, and `food` looks one up in the catalog. Nil when `isCancelled`
    /// said so part-way.
    public static func ranked(
        _ entries: [FoodEntry], favorites: Set<String>, own: [Food], corrections: [String: Food], known: [String: Food], now: Date,
        food lookUp: (String) -> Food?, isCancelled: () -> Bool = { false }
    ) -> PersonalFoods? {
        var byFood: [String: (score: Double, last: FoodEntry)] = [:]
        for entry in entries {
            guard let id = entry.foodID else { continue }
            if isCancelled() { return nil }
            let days = max(0, now.timeIntervalSince(entry.date) / 86400)
            let weight = pow(0.5, days / 30)
            var current = byFood[id] ?? (0, entry)
            current.score += weight
            if entry.date > current.last.date { current.last = entry }
            byFood[id] = current
        }
        // The person's corrections stand in for the catalog's foods, and count as their own
        // even before they're logged, so a search finds them first.
        var foods = corrections
        for food in own { foods[food.id] = food }
        // A favourite never logged has no name to go by until it's read.
        for id in favorites where byFood[id] == nil && foods[id] == nil {
            if isCancelled() { return nil }
            foods[id] = known[id] ?? lookUp(id)
        }
        // Foods logged together score the same, and a set's order changes from one launch to the next. The name is the one that's shown,
        // which a correction can have changed since the food was logged. A catalog food nobody corrected goes by the name it was logged under.
        let ids = Set(byFood.keys).union(foods.keys)
        let order = ids.map { id in (id: id, name: foods[id]?.name ?? byFood[id]?.last.name ?? "", score: byFood[id]?.score ?? 0) }
            .sorted { ($1.score, $0.name, $0.id) < ($0.score, $1.name, $1.id) }
        var result: [PersonalFood] = []
        for (id, _, _) in order.prefix(limit) {
            if isCancelled() { return nil }
            guard let food = foods[id] ?? known[id] ?? lookUp(id) else { continue }
            foods[id] = food
            let usage = byFood[id]
            result.append(
                PersonalFood(
                    food: food, score: (usage?.score ?? 0) + (favorites.contains(id) ? 2 : 0), favorite: favorites.contains(id),
                    lastCount: usage?.last.count, lastUnitID: usage?.last.unitID, lastAmount: usage?.last.grams,
                    lastLogged: usage?.last.date))
        }
        return PersonalFoods(foods: result, read: foods.filter { corrections[$0.key] == nil })
    }

    /// The portion a food is offered at: the last one the person had, else the food's own.
    public static func portion(of food: Food, in foods: [PersonalFood]) -> (unit: PortionUnit, count: Double) {
        portion(of: food, last: foods.first { $0.food.id == food.id })
    }

    static func portion(of food: Food, last: PersonalFood?) -> (unit: PortionUnit, count: Double) {
        FoodUnits.suggested(for: food, lastUnitID: last?.lastUnitID, lastCount: last?.lastCount, lastAmount: last?.lastAmount)
    }
}
