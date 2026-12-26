import Foundation

// Food taken to another time or day, and saved meals, as Kotlin asks for them. `MacroContract.swift` says how the contract is kept;
// Kotlin's mirror of these is `:macro:shared`'s `MealContract.kt`. What any of it did is said by a `MacroReceipt`.

// MARK: - Moving and copying

/// The foods picked out, and where they go: to `now`, to a time or to `days`, one of the three.
struct MacroPlaceRequest: Codable, Equatable {
    /// A UUID of the tap's own, as in `MacroAgainRequest`.
    var action: String
    /// The foods logged (`MacroFoodRow.id`), of whichever days. Those that have been deleted since are left out.
    var ids: [String]
    /// "move" or "copy", a `FoodMove.Intent` raw value.
    var intent: String
    /// As a meal just eaten: a second apart, the last of them now.
    var now: Bool
    /// A + on the page: the earliest food goes to this time, and the others follow as far apart as they were.
    var toMillis: Int64?
    /// Each food at its own time of day. A move to several goes to the first of them, and leaves copies on the others.
    var days: [String]
}

// MARK: - A meal

/// Which meal a page shows: a saved one, or what food logged at a time would join.
struct MacroMealRequest: Codable, Equatable {
    /// The saved meal; nil for the foods logged.
    var saved: String?
    /// The day on screen and the time the person picked, as in `MacroLoggerRequest`, both.
    var day: String?
    var pickedMillis: Int64?
    /// The foods of a saved meal that are left out this time (`MacroMealFood.food`'s ids).
    var skipping: [String]
}

struct MacroMealScreen: Codable, Equatable {
    /// Nil when nothing's logged around then, or the saved meal has been deleted.
    var meal: MacroMeal?
}

struct MacroMeal: Codable, Equatable {
    /// The saved meal it is, whether or not an amount of it is another. Nil for any other, which is said by its time and how many foods
    /// it has.
    var name: String?
    /// When its first food was eaten. Nil for a saved meal's page, whose foods have no time.
    var startMillis: Int64?
    /// In the order eaten.
    var foods: [MacroMealFood]
    /// How many of them aren't left out, and what those come to.
    var kept: Int
    var kcal: Int
    var protein: Int
    var carbs: Int
    var fat: Int
    /// What foods logged are to the saved meals. Nil for a saved meal's page.
    var save: MacroMealSave?
    /// When a saved meal is logged at. Nil for foods logged.
    var time: MacroLoggerTime?
}

struct MacroMealFood: Codable, Equatable {
    /// Its `caption` has the brand too: "Corner Dairy · 170 g". In a saved meal its time means nothing.
    var food: MacroFoodRow
    /// Whether it's logged with the meal this time. Always, for one that's logged.
    var kept: Bool
}

/// What foods eaten together are to the saved meals, for the button that saves them as one.
struct MacroMealSave: Codable, Equatable {
    /// A `MacroMealState` raw value.
    var state: String
    /// The saved meal they are, for "saved" and "changed".
    var meal: String?
    var name: String?
    /// What a new meal of them is called when its name is left blank.
    var suggestedName: String
}

enum MacroMealState: String, CaseIterable {
    /// One food, which isn't a meal to save.
    case alone
    /// None of the saved meals.
    case new
    /// A saved meal, as it was saved.
    case saved
    /// A saved meal with an amount changed: it can be updated, or saved as a new one.
    case changed
}

// MARK: - Changing a meal

/// Something done to a saved meal, or with it.
struct MacroMealChange: Codable, Equatable {
    /// A UUID of the tap's own, as in `MacroAgainRequest`.
    var action: String
    /// A `MacroMealChangeKind` raw value.
    var kind: String
    /// The saved meal. Nil for `save`, which makes one.
    var meal: String?
    /// The id of the meal that `save` makes, a UUID made as its name is asked for: another tap, when the answer to the one before was lost,
    /// takes the place of what that one saved.
    var record: String?
    /// Which foods, by `kind`.
    var foods: [String]
    /// As typed, for `save` and `rename`.
    var name: String?
    /// When `log` logs it, as in `MacroMealRequest`, both.
    var day: String?
    var pickedMillis: Int64?
    /// The amount on screen, of a food of this `meal`, for `replace`.
    var amount: MacroAmountRequest?
}

/// What a `MacroMealChange` does. Kotlin's names for them are `MacroMealChanges`, and `macro-meal-changes.json` holds the two to one list.
enum MacroMealChangeKind: String, CaseIterable {
    /// `foods`, which are logged, as a new meal under `name`; a blank one takes the suggested name.
    case save
    /// `foods`, which are logged, as the meal's own, in place of those it had.
    case update
    /// `name`. A blank one, or the one it has, changes nothing.
    case rename
    /// The food of `amount` at that amount from now on.
    case replace
    /// The one of `foods` out of it from now on. With the last one the meal is deleted.
    case remove
    case delete
    /// The meal logged, without the `foods` of it that are left out this time.
    case log
}
