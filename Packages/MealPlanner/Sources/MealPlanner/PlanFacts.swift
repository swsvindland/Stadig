import Foundation
import SystemCore

// What the pages of a meal plan say of it, as facts: each app has its own words for them.

/// The days something is for: a row of them, said by its ends, or each on its own.
public enum DayRun: Hashable, Sendable {
    case none
    /// Monday to Wednesday.
    case row(first: Day, last: Day)
    /// Monday and Wednesday, or one day alone. In order, each once.
    case each([Day])

    public init(_ days: [Day]) {
        let sorted = Array(Set(days)).sorted()
        guard let first = sorted.first, let last = sorted.last else {
            self = .none
            return
        }
        self = first != last && first.days(until: last) == sorted.count - 1 ? .row(first: first, last: last) : .each(sorted)
    }
}

extension MealPlan {
    public enum When: String, Sendable {
        case thisWeek, nextWeek, over
    }

    /// Whether it's this week's, one still to come, or done with.
    public func when(today: Day) -> When {
        if covers(today) { return .thisWeek }
        return start > today ? .nextWeek : .over
    }
}

/// One container's worth of a part: whole grams, with ounces beside them for someone in pounds, from 30 g.
public struct PackedAmount: Hashable, Sendable {
    public var grams: Int
    /// As they come out, to be said with a decimal at most.
    public var ounces: Double?

    public init(grams: Double, unit: WeightUnit) {
        self.grams = Int(grams)
        ounces = unit == .lb && grams >= 30 ? grams / 28.35 : nil
    }
}

/// Where a planned serving is, and what to add when eating it.
public struct ServingNote: Hashable, Sendable {
    /// It was in the freezer.
    public var thawed: Bool
    /// A breakfast or snack that isn't made ahead: it's put together when it's eaten.
    public var together: Bool
    /// What isn't packed with the rest: kimchi, a spoon of yogurt.
    public var add: [String]

    public init(meal: PlannedMeal, recipe: PlannedRecipe) {
        thawed = meal.storage == .freezer
        together = meal.storage == .onTheDay && recipe.kind == .template && recipe.keeps == 0
        add = recipe.items.filter(\.onTheDay).map { $0.name.lowercased() }
    }
}

extension PlanPreferences {
    /// What people commonly leave out, as the words the planner reads and what to call each.
    public static let leaveOut: [(word: String, label: String)] = [
        ("fish", "Fish"), ("shellfish", "Shellfish"), ("pork", "Pork"), ("beef", "Beef"), ("dairy", "Dairy"), ("eggs", "Eggs"),
        ("gluten", "Gluten"), ("nuts", "Nuts"), ("peanuts", "Peanuts"), ("soy", "Soy"),
    ]

    /// The meals that come from the bowls, in the day's order: the ones "One dish all week" is about.
    public var bowlSlots: [MealSlot] { [.lunch, .dinner].filter(slots.contains) }
}
