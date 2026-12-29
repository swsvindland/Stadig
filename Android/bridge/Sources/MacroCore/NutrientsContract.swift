import Foundation

// Vitamins and minerals as Kotlin receives them: the mirror of `:macro:shared`'s `NutrientsContract.kt`, held to it as
// `MacroContract.swift` is, by the same rules. What a row says is NutritionEngine's (`NutrientFacts.swift`), which the iPhone's rows are
// drawn from too. An amount is a number, and Kotlin writes it as the phone does; a percent is a whole one.

/// An amount as it's shown, to as many decimals as it needs (`NutrientAmount`): 2150 mg, 3.2 µg.
struct MacroQuantity: Codable, Equatable {
    var value: Double
    var unit: String
}

/// A nutrient a day over the week's complete days, against its target.
struct MacroNutrient: Codable, Equatable {
    var key: String
    var label: String
    /// Why it matters.
    var why: String
    /// Nil when too little of the food says.
    var amount: MacroQuantity?
    /// Whether that's worked out for the foods that don't list it, and is said as "about".
    var estimated: Bool
    var target: MacroQuantity?
    /// Where the amount and the target are on the row's ruler, from 0 to 1 and past it.
    var share: Double
    var mark: Double
    /// A `NutrientReading.Standing`: "low", "overLimit", "over", "fine" or "unknown".
    var standing: String
    /// The safe upper limit, for one that's over it.
    var upper: MacroQuantity?
    /// The percent of the calories eaten that listed it, when that's some and not all.
    var listed: Int?
    /// How much a day of it came from supplements.
    var supplements: MacroQuantity?
    /// The one or two foods most of it came from, while it's off its target.
    var sources: [String]
}

/// The nutrients watched, on Progress.
struct MacroNutrientsCard: Codable, Equatable {
    /// Complete days read, and whether they're enough to say anything.
    var days: Int
    var ready: Bool
    /// How many the page of all of them has.
    var count: Int
    /// None until it's ready. Fiber is under food quality.
    var rows: [MacroNutrient]
}

/// Every nutrient followed.
struct MacroNutrientsScreen: Codable, Equatable {
    /// What the store's writes and the finished analyses had come to (`MacroAppStatus`) when this was made.
    var revision: Int
    var analysis: Int
    var today: String
    /// Complete days read.
    var days: Int
    /// In the order they matter, and none that's empty.
    var bands: [MacroNutrientBand]
}

/// A portion's vitamins and minerals, in the amount sheet.
struct MacroPortionNutrients: Codable, Equatable {
    /// Each that the food lists, in the order they're followed.
    var rows: [MacroPortionNutrient]
    var sugar: MacroQuantity?
}

struct MacroPortionNutrient: Codable, Equatable {
    var key: String
    var label: String
    var value: MacroQuantity
    /// Of the day's target. Nil for a nutrient without one.
    var percent: Int?
}

struct MacroNutrientBand: Codable, Equatable {
    /// A `NutrientReading.Status`: "low", "high", "ok" or "unknown".
    var status: String
    var rows: [MacroNutrient]
}
