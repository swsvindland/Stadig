import Foundation
import SystemCore
import Testing

@testable import FoodDatabase

/// A label's numbers on the way to being a person's own food.
struct LabelReviewTests {
    private func reading(
        label: String? = "2/3 cup", grams: Double? = 50, milliliters: Double? = nil, estimated: Bool = false,
        warnings: [LabelReading.Warning] = [], missing: [String] = []
    ) -> LabelReading {
        LabelReading(
            servingLabel: label, servingGrams: grams, servingMilliliters: milliliters,
            nutrients: Nutrients(kcal: 230.4, protein: 3.04, carbs: 37.25, fat: 8, fiber: 4), extras: ["calcium": 260], fieldsRead: 6,
            estimatedCalories: estimated, warnings: warnings, missing: missing)
    }

    private func review(_ reading: LabelReading?, name: String? = "Oat Crunch", brand: String? = nil, barcode: String? = nil) -> LabelReview {
        LabelReview(ScannedLabel(reading: reading, lines: [], suggestedName: name, brand: brand), barcode: barcode)
    }

    private let typed = LabelReview.Fields(name: "Oat Crunch", brand: "", kcal: "230", protein: "3", carbs: "37.3", fat: "8")

    // MARK: Opening

    @Test func eachNoteAndTheirOrder() {
        #expect(review(nil).notes == [.check])
        #expect(review(reading()).notes == [.check])
        #expect(review(reading(missing: ["fiber", "vitaminD", "sodium"])).notes == [.check], "only the four with a field")
        #expect(review(reading(missing: ["fat", "fiber", "kcal"])).notes == [.unread(["fat", "kcal"]), .check])
        #expect(review(reading(estimated: true)).notes == [.estimated, .check])
        #expect(review(reading(warnings: [.caloriesMismatch])).notes == [.dontAddUp, .check])
        #expect(review(reading(warnings: [.partOverTotal])).notes == [.partOverTotal, .check])
        let all = reading(estimated: true, warnings: [.partOverTotal, .caloriesMismatch], missing: ["protein"])
        #expect(review(all).notes == [.unread(["protein"]), .estimated, .dontAddUp, .partOverTotal, .check])
    }

    @Test func whatTheNumbersArePer() {
        #expect(review(nil).serving == .serving)
        #expect(review(reading(label: nil, grams: nil)).serving == .serving)
        #expect(review(reading(milliliters: 60)).serving == .named("2/3 cup"))
        #expect(review(reading(label: nil, milliliters: 60)).serving == .grams(50))
        #expect(review(reading(label: nil, grams: nil, milliliters: 240)).serving == .milliliters(240))
    }

    @Test func theFieldsOpenAsPrinted() {
        var asked: [String: Int] = [:]
        let fields = review(reading(), brand: "Made Up").opened { value, digits in
            asked["\(value)"] = digits
            return "<\(value)>"
        }
        #expect(
            fields == LabelReview.Fields(name: "Oat Crunch", brand: "Made Up", kcal: "<230.4>", protein: "<3.04>", carbs: "<37.25>", fat: "<8.0>"))
        #expect(asked == ["230.4": 1, "3.04": 3, "37.25": 3, "8.0": 3], "calories to a tenth, and every digit of a gram")
        #expect(review(nil, name: nil).opened { _, _ in "0" } == LabelReview.Fields(), "nothing read, nothing filled in")
    }

    // MARK: Saving

    @Test func theFoodOfWhatWasTyped() throws {
        let food = try #require(
            review(reading(), barcode: "036000291452").food(
                LabelReview.Fields(name: " Oat Crunch ", brand: " Made Up ", kcal: "240", protein: "4", carbs: "36", fat: ""), id: "custom:mine",
                number: Double.init))
        #expect(food.id == "custom:mine" && food.name == "Oat Crunch" && food.brand == "Made Up" && food.source == .label)
        #expect(food.barcode == "00036000291452")
        // Per 100 g of a 50 g serving: what was typed, and the rest of the label as it was read. An empty field is none.
        #expect(food.basis == .g && food.portions == [Portion(label: "1 serving (2/3 cup)", amount: 50)])
        #expect(food.nutrients == Nutrients(kcal: 480, protein: 8, carbs: 72, fat: 0, fiber: 8) && food.extras == ["calcium": 520])
        #expect(review(reading()).food(typed, id: "custom:mine", number: Double.init)?.brand == nil)
        #expect(review(reading()).food(typed, id: "custom:mine", number: Double.init)?.barcode == nil)
    }

    @Test func savedAgainWithTheSameID() throws {
        let review = review(reading())
        let first = try #require(review.food(typed, id: "custom:mine", number: Double.init))
        #expect(review.food(typed, id: "custom:mine", number: Double.init) == first)
        var changed = typed
        changed.kcal = "250"
        let second = try #require(review.food(changed, id: "custom:mine", number: Double.init))
        #expect(second.id == first.id && second.nutrients.kcal == 500 && first.nutrients.kcal == 460)
    }

    /// Save is there for what it makes a food of, and for nothing else.
    @Test func whatCantBeSaved() {
        func food(_ change: (inout LabelReview.Fields) -> Void) -> Food? {
            var fields = typed
            change(&fields)
            let food = review(reading()).food(fields, id: "custom:mine", number: Double.init)
            #expect(review(reading()).canSave(fields, number: Double.init) == (food != nil), "\(fields)")
            return food
        }
        #expect(food { _ in } != nil)
        #expect(food { $0.name = "  " } == nil && food { $0.kcal = " " } == nil, "a name and calories are asked for")
        #expect(food { $0.name = "\n" } == nil, "a new line is no name")
        #expect(food { $0.kcal = "lots" } == nil && food { $0.fat = "8 g" } == nil)
        #expect(food { ($0.protein, $0.carbs, $0.fat) = ("", " ", "") } != nil)
        #expect(review(nil).food(typed, id: "custom:mine", number: Double.init) == nil && !review(nil).canSave(typed, number: Double.init))
    }

    @Test func whatIsRefused() {
        let review = review(reading())
        #expect(review.refused(typed, number: Double.init).isEmpty)
        let wrong = LabelReview.Fields(name: "?", brand: "?", kcal: "lots", protein: "", carbs: "1,000", fat: "8 g")
        #expect(review.refused(wrong, number: Double.init) == ["kcal", "carbs", "fat"])
        #expect(review.refused(wrong) { Double($0) ?? 0 }.isEmpty, "a reader that takes anything refuses nothing")
        #expect(review.food(wrong, id: "custom:mine") { Double($0) ?? 0 }?.nutrients.kcal == 0)
    }
}
