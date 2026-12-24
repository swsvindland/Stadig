import FoodDatabase
import Foundation
import NutritionEngine
import SystemCore

/// What's typed in the logger's search, read as the composer reads it, one food at a time.
public struct LoggerWords: Sendable {
    /// All that's typed, trimmed.
    public var text: String
    /// What to search for: "chick" of "chick 200", since the amount is for logging it, not for finding
    /// it. Without an amount it's all that's typed.
    public var query: String
    /// What's typed when it names an amount: "chick 200", "2 eggs", "oats 1 cup".
    public var part: AddFoodPart?
    /// What's typed when it's calories: "300 kcal", "coffee 120 cal".
    public var quickAdd: (part: AddFoodPart, kcal: Double)?

    public init(_ text: String) {
        self.text = text.trimmingCharacters(in: .whitespaces)
        let parts = AddFoodText.parse(text)
        if parts.count == 1, parts[0].kind == .food, parts[0].amount != nil, !parts[0].words.isEmpty { part = parts[0] }
        if parts.count == 1, case .quickAdd(let kcal) = parts[0].kind, kcal > 0 { quickAdd = (parts[0], kcal) }
        query = part?.query ?? self.text
    }

    /// A found food's portion as + and Return log it: the amount typed, as the composer reads it for
    /// that food, else the suggested one.
    public func portion(of food: Food, personal: [PersonalFood]) -> (unit: PortionUnit, count: Double) {
        let usual = PersonalFoods.portion(of: food, in: personal)
        guard let amount = part?.amount else { return usual }
        return ComposerReading.portion(amount, food: food, usual: usual)
    }

    /// What the best of what's typed would log, for the header's "→": the quick add typed, else
    /// `first`, the first food found, at the portion + would log. Nil with nothing typed.
    public func adding(_ first: Food?, personal: [PersonalFood]) -> Nutrients? {
        guard !text.isEmpty else { return nil }
        if let quickAdd { return Nutrients(kcal: quickAdd.kcal, protein: 0, carbs: 0, fat: 0) }
        guard let first else { return nil }
        let suggestion = portion(of: first, personal: personal)
        return FoodUnits.nutrients(first, count: suggestion.count, unit: suggestion.unit)
    }

    /// What's typed might be heading for these, as a person would say the foods.
    public static func completions(for text: String, in matches: [FoodMatch]) -> [String] {
        FoodCompletions.suggest(text, from: matches) { FoodLabel.parts(of: $0.name).title }
    }
}
