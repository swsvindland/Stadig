import Foundation

@testable import MacroCore

// What Progress's nutrients and food quality and Today's week of food send, for `MacroContractTests`' golden files.

extension MacroNutrient {
    /// Worked out in part, short, and from two foods.
    static let contractShort = MacroNutrient(
        key: "magnesium", label: "Magnesium", why: "Muscles, sleep and blood sugar.", amount: MacroQuantity(value: 210, unit: "mg"), estimated: true,
        target: MacroQuantity(value: 420, unit: "mg"), share: 0.25, mark: 0.5, standing: "low", listed: 72, sources: ["Oats", "Banana"])

    /// Past its safe limit, mostly by a supplement.
    static let contractPastLimit = MacroNutrient(
        key: "zinc", label: "Zinc", why: "Immunity and healing.", amount: MacroQuantity(value: 58.5, unit: "mg"), estimated: false,
        target: MacroQuantity(value: 11, unit: "mg"), share: 2.5, mark: 0.5, standing: "overLimit", upper: MacroQuantity(value: 40, unit: "mg"),
        supplements: MacroQuantity(value: 50, unit: "mg"), sources: ["Zinc 50"])

    static let contractFine = MacroNutrient(
        key: "fiber", label: "Fiber", why: "Keeps you full.", amount: MacroQuantity(value: 31, unit: "g"), estimated: false,
        target: MacroQuantity(value: 38, unit: "g"), share: 0.375, mark: 0.5, standing: "fine", sources: [])

    /// Too little of the food lists it.
    static let contractUnknown = MacroNutrient(
        key: "omega3", label: "Omega-3", why: "Heart and brain.", estimated: false, share: 0, mark: 0.5, standing: "unknown", sources: [])
}

extension MacroNutrientsCard {
    static let contractReady = MacroNutrientsCard(days: 7, ready: true, count: 27, rows: [.contractShort, .contractPastLimit])
    /// After two days.
    static let contractWaiting = MacroNutrientsCard(days: 2, ready: false, count: 27, rows: [])
}

extension MacroNutrientsScreen {
    /// `macro-nutrients.json`.
    static let contractAll = MacroNutrientsScreen(
        revision: 12, analysis: 7, today: "2026-12-14", days: 7,
        bands: [
            MacroNutrientBand(status: "low", rows: [.contractShort]), MacroNutrientBand(status: "high", rows: [.contractPastLimit]),
            MacroNutrientBand(status: "ok", rows: [.contractFine]), MacroNutrientBand(status: "unknown", rows: [.contractUnknown]),
        ])
}

extension MacroQualityCard {
    /// Past the aim, and known for most of the food.
    static let contractOver = MacroQualityCard(
        days: 7, ready: true, ultra: 22, aim: 20, ultraStatus: "fair",
        groups: [
            MacroFoodGroup(kind: "whole", label: "Whole", share: 0.5, percent: 50, listed: true),
            MacroFoodGroup(kind: "culinary", label: "Cooking", share: 0.03125, percent: 3, listed: false),
            MacroFoodGroup(kind: "processed", label: "Processed", share: 0.25, percent: 25, listed: true),
            MacroFoodGroup(kind: "ultraProcessed", label: "Ultra-processed", share: 0.21875, percent: 22, listed: true),
        ], mostFrom: [MacroUltraSource(name: "Protein bar", percent: 9), MacroUltraSource(name: "Frozen pizza", percent: 6)], trial: true, known: 81,
        partly: true, fermentedDays: 3, fermentedStatus: "fair", fermentedFoods: ["Greek yogurt", "Kefir"], fiber: .contractFine)

    /// Quick adds, for the most part.
    static let contractUnknown = MacroQualityCard(
        days: 3, ready: true, aim: 20, ultraStatus: "unknown", groups: [], mostFrom: [], trial: false, known: 41, partly: true, fermentedDays: 0,
        fermentedStatus: "off", fermentedFoods: [])

    static let contractWaiting = MacroQualityCard(
        days: 0, ready: false, aim: 20, ultraStatus: "unknown", groups: [], mostFrom: [], trial: false, known: 0, partly: false, fermentedDays: 0,
        fermentedStatus: "unknown", fermentedFoods: [])
}

extension MacroWeekNumbers {
    static let contractSeven = MacroWeekNumbers(
        days: 7, ultra: MacroWeekUltra(percent: 22, aim: 20, share: 0.21875, mark: 0.2, status: "fair"), fermentedDays: 3, fermentedShare: 0.375,
        fermentedStatus: "fair",
        fiber: MacroWeekFiber(
            label: "Fiber", shown: 31, amount: MacroQuantity(value: 31, unit: "g"), target: MacroQuantity(value: 38, unit: "g"), share: 0.8125))
}

extension MacroWeekFood {
    /// Short of a nutrient, with the food that has it: `macro-week-food.json`.
    static let contractShort = MacroWeekFood(
        revision: 12, analysis: 7, today: "2026-12-14", numbers: .contractSeven,
        fix: MacroWeekFix(
            kind: "low", key: "magnesium", nutrient: "magnesium",
            food: MacroFixFood(
                id: "usda:170556|oz|1.0", name: "Pumpkin seeds", yours: true, portion: MacroPortion(text: "1", unit: "oz"),
                adds: MacroQuantity(value: 156, unit: "mg")), sources: [], says: "Muscles, sleep and blood sugar."),
        finding: false)

    /// The same before its food has been looked for, with little known of the week: `macro-week-food-finding.json`.
    static let contractFinding = MacroWeekFood(
        revision: 12, analysis: 7, today: "2026-12-14",
        numbers: MacroWeekNumbers(days: 3, fermentedDays: 0, fermentedShare: 0, fermentedStatus: "off"),
        fix: MacroWeekFix(kind: "low", key: "magnesium", nutrient: "magnesium", sources: [], says: "Muscles, sleep and blood sugar."), finding: true)

    /// A food to swap: `macro-week-food-swap.json`.
    static let contractSwap = MacroWeekFood(
        revision: 12, analysis: 7, today: "2026-12-14", numbers: .contractSeven,
        fix: MacroWeekFix(kind: "ultra", key: "quality.ultra", sources: ["Frozen pizza"], says: "A homemade one has fewer additives."),
        finding: false)
}
