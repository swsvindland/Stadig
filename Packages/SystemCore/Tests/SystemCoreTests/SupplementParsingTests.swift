import Foundation
import Testing

@testable import SystemCore

/// The label reading SystemCore ships to the apps. FoodDatabase's tests cover it against real
/// catalog rows; these pin the parsing rules themselves.
@Suite("Supplement labels")
struct SupplementParsingTests {
    func serving(_ text: String) -> String? { SupplementServing.parse(text).map { "\($0.count) \($0.unit)" } }

    @Test func spoonsAreNotTablets() {
        #expect(serving("Serving Size: 1 Tablespoon (15 mL)") == "1.0 tbsp")
        #expect(serving("2 Tablespoon(s)") == "2.0 tbsp")
        #expect(serving("1 Tbsp") == "1.0 tbsp")
        #expect(serving("1/2 Teaspoon(s)") == "0.5 tsp")
        #expect(serving("2 Tab(s)") == "2.0 tablet")
        #expect(serving("Serving Size: 1 Tablet") == "1.0 tablet")
        #expect(serving("2 Softgels") == "2.0 softgel")
        #expect(serving("10 Gram(s) [1 scoop]") == "1.0 scoop")
        #expect(SupplementForm(unit: SupplementServing.unit(words: "Tablespoons")) == .powder)
        #expect(SupplementServing.label(2, "tbsp") == "2 tbsp")
    }

    /// The amount is said in the locale it's asked for, whatever the phone's.
    @Test(arguments: [
        ("en_US", "1.5 capsules", "1,250 mg"), ("de_DE", "1,5 capsules", "1.250 mg"), ("ar_EG", "١٫٥ capsules", "١٬٢٥٠ mg"),
        ("en_US_POSIX", "1.5 capsules", "1250 mg"),
    ])
    func anAmountInALocale(id: String, some: String, many: String) {
        let locale = Locale(identifier: id)
        let facts = SupplementFacts(id: "custom:test", name: "Test", servingCount: 1, unit: "capsule", ingredients: [], source: .custom)
        #expect(facts.amountLabel(1.5, locale: locale) == some && SupplementServing.label(1.5, "capsule", locale: locale) == some)
        #expect(SupplementServing.label(1_250, "mg", locale: locale) == many)
    }

    @Test func aMacroLineWithNoUnitIsGrams() throws {
        let protein = try #require(SupplementIngredients.read(name: "Protein", amount: 25, unit: ""))
        #expect(protein.key == "protein" && protein.value == 25)
        let carbs = try #require(SupplementIngredients.read(name: "Total Carbohydrates", amount: 2, unit: ""))
        #expect(carbs.key == "carbs" && carbs.value == 2)
        #expect(SupplementIngredients.read(name: "Calories", amount: 120, unit: "")?.value == 120)
        // Only macros: a bare number for a vitamin could be anything.
        #expect(SupplementIngredients.read(name: "Vitamin C", amount: 100, unit: "") == nil)
        // A misread is still a misread.
        #expect(SupplementIngredients.read(name: "Total Fat", amount: 1250, unit: "") == nil)

        let facts = SupplementFacts(
            id: "dsld:1", name: "Whey", unit: "scoop",
            ingredients: [
                SupplementIngredient(name: "Calories", amount: 120, unit: ""),
                SupplementIngredient(name: "Protein", amount: 25, unit: ""),
                SupplementIngredient(name: "Total Carbohydrates", amount: 2, unit: ""),
            ], source: .dsld)
        let nutrients = try #require(facts.nutrients)
        #expect(nutrients.kcal == 120 && nutrients.protein == 25 && nutrients.carbs == 2)
        #expect(facts.tracked.ingredients.count == 3)
    }
}
