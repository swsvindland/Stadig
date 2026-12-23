import Foundation

/// What foods eaten together are to the saved meals: none of them, one of them as it was saved, or
/// one of them with an amount changed.
public enum MealSaveState: Hashable, Sendable {
    case new
    case saved(SavedMeal)
    case changed(SavedMeal)
}

/// A meal on the Log tab's now line: yesterday's, as it was, or a saved one.
public enum NowLineMeal: Hashable, Identifiable, Sendable {
    case sameAs(Moment)
    case saved(SavedMeal)

    public var id: String {
        switch self {
        case .sameAs(let moment): "same-\(moment.start.timeIntervalSince1970)"
        case .saved(let meal): meal.id.uuidString
        }
    }
}

/// Saving foods as a meal, and changing one that's saved. What's to be saved goes through
/// ``stamped(_:at:)`` last.
public enum SavedMealEdits {
    /// What a change to a meal comes to.
    public enum Change: Hashable, Sendable {
        case save(SavedMeal)
        /// The meal as it was, for an Undo to bring back whole.
        case delete(SavedMeal)
        case nothing
    }

    public static func state(of entries: [FoodEntry], in meals: [SavedMeal]) -> MealSaveState {
        guard let meal = SavedMeals.meal(for: entries, in: meals) else { return .new }
        return meal.hasSameAmounts(as: entries) ? .saved(meal) : .changed(meal)
    }

    /// Foods eaten together as a new meal; a blank name takes the suggested one. It has no stamp yet.
    public static func made(named name: String, from entries: [FoodEntry]) -> SavedMeal {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return SavedMeal(name: trimmed.isEmpty ? SavedMeals.suggestedName(entries) : trimmed, from: entries, updatedAt: .distantPast)
    }

    /// The meal's foods as they were just eaten, under the same name.
    public static func updated(_ meal: SavedMeal, from entries: [FoodEntry]) -> SavedMeal {
        var meal = meal
        meal.foods = SavedMeal(name: meal.name, from: entries).foods
        return meal
    }

    /// A blank name, or the one it has, changes nothing.
    public static func renamed(_ meal: SavedMeal, to name: String) -> Change {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != meal.name else { return .nothing }
        var meal = meal
        meal.name = trimmed
        return .save(meal)
    }

    /// One food of a meal changed (its amount), or taken out for good. It's found by its id, so a
    /// meal changed meanwhile (synced in, or in another window) doesn't get the wrong food. The last
    /// food out deletes the meal.
    public static func replacing(food id: UUID, in meal: SavedMeal, with food: FoodEntry?) -> Change {
        guard let index = meal.foods.firstIndex(where: { $0.id == id }) else { return .nothing }
        var changed = meal
        if let food { changed.foods[index] = food } else { changed.foods.remove(at: index) }
        return changed.foods.isEmpty ? .delete(meal) : .save(changed)
    }

    /// A meal to save, stamped later than the copy it edits.
    public static func stamped(_ meal: SavedMeal, at now: Date) -> SavedMeal {
        var meal = meal
        meal.updatedAt = max(now, meal.updatedAt.addingTimeInterval(0.001))
        return meal
    }

    /// The meals worth a tap on the Log tab's now line at `now`: `usual`, what was eaten around then
    /// on a recent day, then up to three saved meals eaten around then, best first, as `suggestions`
    /// ranks them. The recent day's, when it is one of the saved meals, is offered once, by that name.
    public static func nowLine(at now: Date, usual: Moment?, suggestions: [MealSuggestion]) -> [NowLineMeal] {
        let meals = suggestions.filter(\.usualNow).prefix(3).map(\.meal)
        var chips: [NowLineMeal] = []
        if let usual, SavedMeals.meal(for: usual.entries, in: meals) == nil { chips.append(.sameAs(usual)) }
        return chips + meals.map { .saved($0) }
    }
}
