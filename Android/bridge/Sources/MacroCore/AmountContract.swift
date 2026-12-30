import Foundation

// A food's amount and a quick add, as their sheets have them. `MacroContract.swift` says how the contract is kept; Kotlin's mirror of
// these is `:macro:shared`'s `AmountContract.kt`.
//
// Every number here has a point for its mark, whatever the phone writes: Kotlin puts the phone's own in its place (`MacroNumbers.marked`).

// MARK: - A food's amount

/// The amount of one food, and the key pressed on it. With neither `state` nor `key` the sheet opens.
struct MacroAmountRequest: Codable, Equatable {
    /// The food logged whose amount it is (`MacroFoodRow.id`), or the food of `meal`; nil for one to log.
    var entry: String?
    /// The catalog's food to log ("usda:170903"); nil for one that's logged.
    var food: String?
    /// The saved meal `entry` is a food of, whose amount is saved with a `MacroMealChange` and not with a `MacroAmountSave`.
    var meal: String?
    /// The amount as the answer before had it (`MacroAmount.state`). Swift keeps nothing between two keys, so that a sheet goes on where
    /// it was after the app has been ended.
    var state: MacroAmountState?
    var key: MacroAmountKey?
}

/// The amount being set, as it goes there and back. Kotlin reads only `selected`, for the mark on the numeral.
struct MacroAmountState: Codable, Equatable {
    /// What the keys have made, with a point: "1½", "0.", or empty.
    var text: String
    /// The unit's id; nil for a multiple of what was logged.
    var unit: String?
    /// Whether the next key replaces it.
    var selected: Bool
    /// Whether the person entered it, which a change of unit then keeps.
    var typed: Bool
    /// What the choices are multiples of.
    var base: Double
    /// The unit and the count it opened at, which tell whether it's been changed.
    var openedUnit: String?
    var openedCount: Double
    /// The logged food as it was when the sheet opened: its id with the time it was last changed. Of a food to log it's the numbers that
    /// `text` was shown at: the person's own by when they were written, and nil for the catalog's.
    var copy: String?
    /// The sheet itself, as two can be opened on the same copy: an id made as it opens, and another when what was sent is let go of. Nil for
    /// a food to log.
    var sheet: String?
}

struct MacroAmountKey: Codable, Equatable {
    /// A `MacroAmountKeyKind` raw value.
    var kind: String
    /// The digit "5", the fraction "½" or the unit's id. Nil for any other key.
    var value: String?
    /// The choice's `value`, or the place on the ruler. Nil for any other key.
    var number: Double?
}

/// What a key does. Kotlin's names for them are `MacroAmountKeys`, and `macro-amount-keys.json` holds the two to one list.
enum MacroAmountKeyKind: String, CaseIterable {
    /// Does nothing while the unit is one nobody halves (`MacroAmount.fractions`).
    case fraction
    case digit, point, delete
    /// − and +, a step at a time.
    case less, more
    /// One of the `choices`.
    case choose
    /// A place on the ruler: the amount is the step nearest it. A screen reader goes a step at a time, past `most` too.
    case ruler
    /// One of the `units`.
    case unit
}

/// The amount sheet.
struct MacroAmountScreen: Codable, Equatable {
    /// Nil when the food has gone: the sheet closes.
    var amount: MacroAmount?
    /// Whether the state that was sent has been let go of, and the key with it: something else has changed the food since, or it isn't
    /// counted that way any more. `amount` is then the food as it opens now.
    var letGo: Bool
}

struct MacroAmount: Codable, Equatable {
    var state: MacroAmountState
    /// As the catalog has it: "Yogurt, Greek, plain, nonfat".
    var name: String
    /// The catalog's, or for a logged food that isn't in one, the brand it was logged with. Nil when there's none, and when the catalog's
    /// only says the name again.
    var brand: String?
    var marker: String
    /// Where its numbers are from, a `FoodSource` raw value: "usda". Nil for a food that isn't in a catalog, or not any more.
    var source: String?
    /// Whether its numbers are the person's own in place of the `source`'s: "Your numbers, corrected from USDA FoodData Central".
    var corrected: Bool
    /// Whether the person has starred the food. Nil where there's no star to tap: a food that's logged, or a saved meal's.
    var favorite: Bool?
    /// The amount in big numerals: "1½", "0.5", and "0" for nothing.
    var shown: String
    /// What it's counted in: "g", "slice". Nil for a multiple of what was logged, which `times` says.
    var unitLabel: String?
    /// The amount that was logged, as in "2 × 1 serving". Nil for a food counted in units.
    var times: String?
    /// The units to choose from, the one it opened in first. Empty when there's no other.
    var units: [MacroChoice]
    /// The id of the one it's in.
    var unit: String?
    /// Half to twice the usual amount.
    var choices: [MacroAmountChoice]
    /// Nil for a multiple of what was logged.
    var ruler: MacroAmountRuler?
    /// What it comes to.
    var kcal: Int
    var protein: Int
    var carbs: Int
    var fat: Int
    /// What that has of vitamins and minerals. Nil without a food behind it, and for one that lists none.
    var nutrients: MacroPortionNutrients?
    /// Whether there's an amount to save.
    var canSave: Bool
    /// Whether the food's own numbers can be put right from here (`MacroFoodEditorRequest`): not a saved meal's, nor a food that's in no
    /// catalog.
    var canEdit: Bool
    /// Whether the fraction keys do anything: nobody halves a gram.
    var fractions: Bool
    /// Whether the amount is another than it opened at.
    var changed: Bool
    /// When it was eaten. Nil for a food to log, and for one of a saved meal.
    var timeMillis: Int64?
}

/// One of half to twice the usual amount.
struct MacroAmountChoice: Codable, Equatable {
    /// What a tap on it sends back.
    var value: Double
    /// "0.5", "1½", "150".
    var text: String
    /// "lb", "cups". Nil for a count on its own, which iOS writes with its thousands apart, and in a multiple of what was logged is said
    /// as "1.5×".
    var unit: String?
    /// Whether the amount is this one.
    var chosen: Bool
}

/// The ruler under the amount, from nothing to `most`.
struct MacroAmountRuler: Codable, Equatable {
    /// Where its thumb is; past `most` for a larger amount, whose thumb stands at the end.
    var value: Double
    var most: Double
    /// From one place it stops at to the next.
    var step: Double
    /// The amount for a screen reader: "1½" and "cups".
    var text: String
    var unit: String
}

/// Save, or Add for a food to log.
struct MacroAmountSave: Codable, Equatable {
    /// A UUID of the tap's own: the same tap tried again has the same one, and another tap on the same sheet another.
    var action: String
    /// The amount on screen.
    var request: MacroAmountRequest
    /// The id of the food to log, a UUID made as its sheet opened and kept for as long as it's open: another tap, when the answer to the one
    /// before was lost, takes the place of what that one logged. Nil for a food that's logged, which has its own.
    var record: String?
    /// When it was eaten, if the person has picked a time. Nil keeps a logged food's own, and for one to log is now, or this time on
    /// another `day`.
    var toMillis: Int64?
    /// The day on screen, for a food to log; nil is today.
    var day: String?
    /// How a food to log was found, an `EntrySource` raw value: "search", "recent". Nil for one that's logged.
    var source: String?
}

// MARK: - Quick add

/// Calories and macros as they're typed, for food that isn't worth finding.
struct MacroQuickAdd: Codable, Equatable {
    /// As typed, each.
    var kcal: String
    var protein: String
    var carbs: String
    var fat: String
    /// Empty for "Quick add".
    var name: String
    /// The phone's decimal mark, which the numbers are read by: "1,000" is a thousand where that's a point, and one where it's a comma.
    var mark: String
    /// The day on screen; nil is today.
    var day: String?
    /// When it was eaten, if the person has picked a time. Nil is now, or this time on another `day`.
    var toMillis: Int64?
}

/// What a quick add comes to.
struct MacroQuickAddScreen: Codable, Equatable {
    /// The calories typed, or those of the grams when there are none.
    var kcal: Int
    var canAdd: Bool
    /// The day it lands on, for "Quick adds count toward today".
    var day: MacroRelativeDay
}

/// Add, in quick add.
struct MacroQuickAddSave: Codable, Equatable {
    /// As in `MacroAmountSave`, both.
    var action: String
    var record: String
    var typed: MacroQuickAdd
}
