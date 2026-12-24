import FoodDatabase
import Foundation
import NutritionEngine
import SystemCore

/// What the logger lists, in groups, the likeliest in each first. The app puts words to the titles, and
/// lays the groups out down from the top or up from the field.
public enum LoggerList {
    public enum Item: Hashable, Sendable {
        /// Calories typed as calories.
        case quickAdd(Double)
        case usual(Moment)
        case meal(SavedMeal)
        /// `best` is the one Return logs.
        case food(Food, best: Bool)
        case again(LogAgainItem)
        case favorite(PersonalFood)
        case mine(Food)
    }

    public enum Title: Hashable, Sendable {
        /// What was eaten around this time on that day.
        case sameAs(Day)
        case myMeals
        case logAgain
        /// For a time picked, or another day's.
        case logAgainFor(Date)
        case favorites
        case myFoods
        case foods
    }

    /// Rows under a title, or without one where there's nothing to tell them from.
    public struct Group: Hashable, Sendable {
        public var title: Title?
        public var items: [Item]

        public init(title: Title?, items: [Item]) {
            self.title = title
            self.items = items
        }
    }

    /// The most foods found that are listed, and so the most to search for.
    public static let mostFoods = 60

    /// Something typed: calories typed as calories, the foods found (the first is what Return logs)
    /// and those of `meals`, the person's saved ones, that match all that's typed. Where the best sits
    /// on the field, as on a phone, the foods come before the meals.
    public static func typed(_ words: LoggerWords, results: [FoodMatch], meals: [SavedMeal], bestNearField: Bool) -> [Group] {
        var groups: [Group] = []
        let quick = words.quickAdd
        if let quick { groups.append(Group(title: nil, items: [.quickAdd(quick.kcal)])) }
        let meals = SavedMeals.matching(words.text, in: meals)
        let foods = Group(
            title: meals.isEmpty || results.isEmpty ? nil : .foods,
            items: results.prefix(mostFoods).enumerated().map { index, match in .food(match.food, best: index == 0 && quick == nil) })
        let mealGroup = Group(title: .myMeals, items: meals.map(Item.meal))
        if bestNearField {
            if !foods.items.isEmpty { groups.append(foods) }
            if !meals.isEmpty { groups.append(mealGroup) }
        } else {
            if !meals.isEmpty { groups.append(mealGroup) }
            if !foods.items.isEmpty { groups.append(foods) }
        }
        return groups
    }

    /// Nothing typed: what's usual for the time being logged at. `meals` and `again` are ranked for that
    /// time, which `time` says where it isn't now. A `usual` moment that's one of the `saved` meals is in
    /// My meals, and isn't offered as well; the day it's named for is `calendar`'s. `favorites` come
    /// already filtered to the person's favourites: `PersonalFood.favorite` isn't looked at here.
    public static func suggested(
        usual: Moment?, meals: [SavedMeal], again: [LogAgainItem], at time: Date?, favorites: [PersonalFood], own: [Food], saved: [SavedMeal],
        calendar: Calendar
    ) -> [Group] {
        var groups: [Group] = []
        if let usual, SavedMeals.meal(for: usual.entries, in: saved) == nil {
            groups.append(Group(title: .sameAs(Day(usual.start, calendar: calendar)), items: [.usual(usual)]))
        }
        if !meals.isEmpty { groups.append(Group(title: .myMeals, items: meals.prefix(20).map(Item.meal))) }
        if !again.isEmpty {
            groups.append(Group(title: time.map(Title.logAgainFor) ?? .logAgain, items: again.prefix(12).map(Item.again)))
        }
        if !favorites.isEmpty { groups.append(Group(title: .favorites, items: favorites.prefix(20).map(Item.favorite))) }
        if !own.isEmpty { groups.append(Group(title: .myFoods, items: own.prefix(30).map(Item.mine))) }
        return groups
    }
}
