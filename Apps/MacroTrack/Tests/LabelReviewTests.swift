import FoodDatabase
import FoodIntelligence
import Foundation
import SystemCore
import Testing

@testable import MacroTrack

/// What the review of a food's label says above its fields and under them.
@MainActor
struct LabelReviewTests {
    private func view(_ reading: LabelReading?) -> LabelReviewView {
        LabelReviewView(result: LabelResult(reading: reading, lines: [], suggestedName: "Oat Crunch", brand: nil), barcode: nil) { _ in }
    }

    private func reading(
        label: String? = nil, grams: Double? = nil, milliliters: Double? = nil, estimated: Bool = false, warnings: [LabelReading.Warning] = [],
        missing: [String] = []
    ) -> LabelReading {
        LabelReading(
            servingLabel: label, servingGrams: grams, servingMilliliters: milliliters, nutrients: Nutrients(kcal: 230, protein: 3, carbs: 37, fat: 8),
            fieldsRead: 4, estimatedCalories: estimated, warnings: warnings, missing: missing)
    }

    private static let check = "Check the numbers against the label before saving."

    @Test func eachNote() {
        #expect(view(nil).checkNote == Self.check)
        #expect(view(reading()).checkNote == Self.check)
        #expect(view(reading(missing: ["fiber", "vitaminD"])).checkNote == Self.check, "only the four numbers with a field")
        #expect(view(reading(missing: ["kcal"])).checkNote == "Couldn't read calories; fill it in from the label. " + Self.check)
        #expect(
            view(reading(missing: ["protein", "fiber", "carbs"])).checkNote
                == "Couldn't read protein, carbs; fill them in from the label. " + Self.check)
        #expect(view(reading(estimated: true)).checkNote == "Calories were worked out from fat, carbs and protein. " + Self.check)
        #expect(
            view(reading(warnings: [.caloriesMismatch])).checkNote
                == "Calories don't add up from the macros: one number may be misread. " + Self.check)
        #expect(
            view(reading(warnings: [.partOverTotal])).checkNote
                == "A part is more than its total (like sugars over carbs): check those lines. " + Self.check)
    }

    @Test func allTheNotesInTheirOrder() {
        #expect(
            view(reading(estimated: true, warnings: [.partOverTotal, .caloriesMismatch], missing: ["kcal", "fat"])).checkNote
                == "Couldn't read calories, fat; fill them in from the label. Calories were worked out from fat, carbs and protein. "
                + "Calories don't add up from the macros: one number may be misread. "
                + "A part is more than its total (like sugars over carbs): check those lines. " + Self.check)
    }

    @Test func whatTheNumbersArePer() {
        #expect(view(nil).servingTitle == "Per serving")
        #expect(view(reading()).servingTitle == "Per serving")
        #expect(view(reading(label: "2/3 cup", grams: 55, milliliters: 60)).servingTitle == "Per serving (2/3 cup)")
        #expect(view(reading(grams: 55.5, milliliters: 60)).servingTitle == "Per \(Format.number(55.5)) g")
        #expect(view(reading(milliliters: 240)).servingTitle == "Per 240 ml")
        #expect(view(reading(grams: 0.25)).servingTitle == "Per \(Format.number(0.25, digits: 2)) g", "a spray's, as printed")
    }

    /// Calories to a tenth and every digit of a gram, in the phone's own way of writing numbers and with nothing between the thousands:
    /// what's typed is read back by `Format.parse`.
    @Test func theFieldsOpenAsNumbersAreTyped() {
        var read = reading()
        read.nutrients = Nutrients(kcal: 1230.4, protein: 3.04, carbs: 37.24, fat: 8)
        let fields = view(read).review.opened { Format.editable($0, digits: $1) }
        #expect(Format.parse(fields.kcal) == 1230.4 && fields.fat == "8")
        #expect(Format.parse(fields.carbs) == 37.24 && Format.parse(fields.protein) == 3.04)
    }

    /// Save is on when there's a name and the calories are a number. What isn't one beside them counts as none.
    @Test func whatSaveTakes() {
        let review = view(reading()).review
        func saved(name: String = "Oat Crunch", kcal: String = "230", fat: String = "8") -> Double? {
            let fields = LabelReviewView.counted(LabelReview.Fields(name: name, kcal: kcal, protein: "3", carbs: "37", fat: fat))
            let food = review.food(fields, id: "custom:mine") { Format.parse($0) }
            #expect(review.canSave(fields) { Format.parse($0) } == (food != nil))
            return food?.nutrients.fat
        }
        #expect(saved() == 8 && saved(fat: "lots") == 0 && saved(fat: "") == 0)
        #expect(saved(name: "\n") == nil && saved(name: " ") == nil && saved(kcal: "lots") == nil && saved(kcal: "") == nil)
    }
}
