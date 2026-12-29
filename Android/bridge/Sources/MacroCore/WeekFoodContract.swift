import Foundation

// This week's food on Today as Kotlin receives it, and what's put away: the mirror of `:macro:shared`'s `WeekFoodContract.kt`, held to it
// as `MacroContract.swift` is. What's on it is NutritionEngine's (`WeekFoodFacts`), and the food for its fix FoodLogging's (`MicroFix`,
// `FermentedFix`). What's put away is a `MacroPutAway` each, by a nutrient's key or a food-quality action's.

// MARK: - Put away

/// "Not now" on `key`, with what's been put away already. Kotlin keeps the list, and Swift only for the length of a call.
struct MacroPutAwayRequest: Codable, Equatable {
    var key: String
    var hidden: [MacroPutAway]
}

/// The whole list to keep: `key` in it, and what has come back left out.
struct MacroPutAwayList: Codable, Equatable {
    var hidden: [MacroPutAway]
}

// MARK: - The week's food

struct MacroWeekFoodRequest: Codable, Equatable {
    var hidden: [MacroPutAway]
    /// Whether to look for the fix's food when it hasn't been looked for: that reads the catalog.
    var search: Bool
}

/// The week's food on Today: its numbers, once there are days enough, and the one fix it calls for. Nothing is shown with neither.
struct MacroWeekFood: Codable, Equatable {
    /// What the store's writes and the finished analyses had come to (`MacroAppStatus`) when this was made.
    var revision: Int
    var analysis: Int
    var today: String
    var numbers: MacroWeekNumbers?
    var fix: MacroWeekFix?
    /// Whether the fix's food hasn't been looked for since the person's own foods last changed: ask again with `search`. The one found
    /// before is there meanwhile.
    var finding: Bool
}

struct MacroWeekNumbers: Codable, Equatable {
    /// Complete days read.
    var days: Int
    /// Nil when too little of the food says how processed it is.
    var ultra: MacroWeekUltra?
    var fermentedDays: Int
    /// Of those days, from 0 to 1.
    var fermentedShare: Double
    /// A `QualityReport.Status`: "good", "fair", "off" or "unknown".
    var fermentedStatus: String
    /// Nil until it's known.
    var fiber: MacroWeekFiber?
}

struct MacroWeekUltra: Codable, Equatable {
    var percent: Int
    /// The percent to stay under.
    var aim: Int
    /// The two on the ruler, from 0 to 1.
    var share: Double
    var mark: Double
    /// A `QualityReport.Status`.
    var status: String
}

struct MacroWeekFiber: Codable, Equatable {
    var label: String
    /// A day, whole, as the row shows it, and as it's said aloud.
    var shown: Int
    var amount: MacroQuantity
    var target: MacroQuantity
    /// Of the target, on the ruler.
    var share: Double
}

/// The one thing the week's food calls for.
struct MacroWeekFix: Codable, Equatable {
    /// "low" or "high" for a nutrient, "ultra" or "fermented".
    var kind: String
    /// What "Not now" puts away.
    var key: String
    /// The nutrient's name: as it's said in a sentence for "low", "magnesium", and on its own for "high", "Sodium".
    var nutrient: String?
    /// The food to log.
    var food: MacroFixFood?
    /// The foods most of it came from: two at most for "high", and the one to swap for "ultra".
    var sources: [String]
    /// Why the nutrient matters, or what to have instead of the food to swap: the engine's own words, for a row with no food.
    var says: String?
}

/// A food at the portion that a tap logs.
struct MacroFixFood: Codable, Equatable {
    /// What a tap on it sends back.
    var id: String
    var name: String
    /// Whether it's one the person already eats.
    var yours: Bool
    var portion: MacroPortion
    /// How much of the nutrient that has. Nil for a fermented food, which counts for the day.
    var adds: MacroQuantity?
}

/// "1½" and "cups", with a point for its mark.
struct MacroPortion: Codable, Equatable {
    var text: String
    var unit: String
}

/// The tap that logs a fix's food.
struct MacroFixRequest: Codable, Equatable {
    /// A UUID of the tap's own: the same tap tried again has the same one.
    var action: String
    /// The food's, `MacroFixFood.id`.
    var id: String
}
