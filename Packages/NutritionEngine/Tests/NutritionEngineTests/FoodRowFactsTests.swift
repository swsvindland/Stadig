import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// What a food's row says beside its name, and what a toast counts of the foods just logged.
@Suite("Food rows")
struct FoodRowFactsTests {
    func food(_ name: String, brand: String? = nil, amount: String = "1 serving", kcal: Double = 0, caffeine: Double? = nil) -> FoodEntry {
        let date = Date(timeIntervalSince1970: 1_772_000_000)
        return FoodEntry(
            date: date, day: Day(year: 2026, month: 2, day: 25), name: name, brand: brand, amountLabel: amount,
            nutrients: Nutrients(kcal: kcal, protein: 0, carbs: 0, fat: 0), micros: caffeine.map { ["caffeine": $0] }, source: .search,
            updatedAt: date)
    }

    @Test func aRowHasTheBrandAndTheAmount() {
        #expect(FoodRowFacts.caption(food("Yogurt", brand: "Dairyland", amount: "170 g"), estimate: false) == "Dairyland · 170 g")
        #expect(FoodRowFacts.caption(food("Oats", amount: "1 cup"), estimate: false) == "1 cup")
        #expect(FoodRowFacts.caption(food("Oats", brand: "", amount: ""), estimate: false).isEmpty)
    }

    @Test func anEstimateSaysSoInPlaceOfItsSign() {
        let rice = food("Rice", amount: "≈ 1 cup · 158 g")
        #expect(FoodRowFacts.caption(rice, estimate: true) == "1 cup · 158 g · estimate")
        #expect(FoodRowFacts.caption(rice, estimate: false) == "≈ 1 cup · 158 g")
    }

    @Test func theLeadIsTheMacroWithMostOfTheCalories() throws {
        let chicken = try #require(FoodRowFacts.lead(Nutrients(kcal: 280, protein: 54, carbs: 0, fat: 6)))
        #expect(chicken.macro == .protein && chicken.grams == 54)
        let rice = try #require(FoodRowFacts.lead(Nutrients(kcal: 270, protein: 5, carbs: 60, fat: 1)))
        #expect(rice.macro == .carbs && rice.grams == 60)
        // Fewer grams of fat than of protein, and more of the calories.
        let salmon = try #require(FoodRowFacts.lead(Nutrients(kcal: 208, protein: 20, carbs: 0, fat: 13)))
        #expect(salmon.macro == .fat && salmon.grams == 13)
        #expect(FoodRowFacts.lead(.zero) == nil)
    }

    @Test func aDrinkWithNextToNoCaloriesCountsItsCaffeine() {
        let espresso = food("Espresso", kcal: 2, caffeine: 63)
        #expect(LoggedAmount([espresso]) == .caffeine(63))
        #expect(LoggedAmount([espresso, espresso]) == .caffeine(126))
        #expect(LoggedAmount([food("Latte", kcal: 15, caffeine: 63)]) == .kcal(15))
        #expect(LoggedAmount([espresso, food("Biscuit", kcal: 70)]) == .kcal(72), "with food it's the calories")
        #expect(LoggedAmount([food("Decaf", kcal: 2, caffeine: 0.5)]) == .kcal(2))
        #expect(LoggedAmount([]) == .kcal(0))
    }
}
