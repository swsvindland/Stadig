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

    /// Whole calories and every digit of a gram, in the phone's own way of writing numbers and with nothing between the thousands:
    /// what's typed is read back by `Format.parse`.
    @Test func theFieldsOpenAsNumbersAreTyped() {
        var read = reading()
        read.nutrients = Nutrients(kcal: 1230.4, protein: 3.04, carbs: 37.24, fat: 8)
        let fields = view(read).review.opened { Format.editable($0, digits: $1) }
        #expect(Format.parse(fields.kcal) == 1230.4 && fields.fat == "8")
        #expect(Format.parse(fields.carbs) == 37.24 && Format.parse(fields.protein) == 3.04)
    }
}
