import Foundation

// Food quality on Progress as Kotlin receives it: the mirror of `:macro:shared`'s `NutrientsContract.kt`, held to it as
// `MacroContract.swift` is. What it says is NutritionEngine's (`QualityFacts`). A percent is a whole one, and a share goes from 0 to 1.

/// How processed the week's food was, the days with something fermented, and fiber.
struct MacroQualityCard: Codable, Equatable {
    /// Complete days read, and whether they're enough to say anything.
    var days: Int
    var ready: Bool
    /// The percent of the calories that were ultra-processed. Nil when too little of the food says how processed it is.
    var ultra: Int?
    /// The percent to stay under.
    var aim: Int
    /// A `QualityReport.Status`: "good", "fair", "off" or "unknown".
    var ultraStatus: String
    /// Whole foods first.
    var groups: [MacroFoodGroup]
    /// The one or two foods that gave the most of it, while there's something to do about it.
    var mostFrom: [MacroUltraSource]
    /// Whether it's past the aim, and what a trial found is said.
    var trial: Bool
    /// The percent of the calories whose group is known, and whether that's little enough to say.
    var known: Int
    var partly: Bool
    var fermentedDays: Int
    var fermentedStatus: String
    /// The one or two fermented foods eaten most often.
    var fermentedFoods: [String]
    /// Nil until it's known.
    var fiber: MacroNutrient?
}

/// One group of the bar.
struct MacroFoodGroup: Codable, Equatable {
    /// "whole", "culinary", "processed" or "ultraProcessed".
    var kind: String
    var label: String
    /// Of the calories whose group is known. 0 for one eaten without a calorie, which is said and not drawn.
    var share: Double
    var percent: Int
    /// Whether it has a name under the bar.
    var listed: Bool
}

struct MacroUltraSource: Codable, Equatable {
    var name: String
    var percent: Int
}
