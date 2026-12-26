import FoodDatabase
import Foundation
import NutritionEngine
import SystemCore
import Testing

@testable import FoodLogging

/// Today's one-tap foods for a short nutrient and for fermented foods: an ordinary portion that
/// covers enough, under 300 kcal, the person's own foods first. Over an empty catalog, so only the
/// person's foods are in play.
@Suite("A food for what the week is short of")
struct FoodFixesTests {
    let empty = FoodCatalog(usda: nil, off: nil)
    let potassium = Micronutrients.info("potassium")

    static let potato = Food(
        id: "custom:potato", name: "Baked potato", basis: .g, nutrients: Nutrients(kcal: 93, protein: 2.5, carbs: 21, fat: 0.1),
        extras: ["potassium": 535], portions: [Portion(label: "1 medium", amount: 173)], source: .custom, processing: .whole)
    static let banana = Food(
        id: "custom:banana", name: "Banana", basis: .g, nutrients: Nutrients(kcal: 89, protein: 1.1, carbs: 22.8, fat: 0.3),
        extras: ["potassium": 358], portions: [Portion(label: "1 medium", amount: 118)], source: .custom, processing: .whole)
    /// Sold by the tub: the usual portion is 700 kcal.
    static let potatoSalad = Food(
        id: "custom:salad", name: "Potato salad", basis: .g, nutrients: Nutrients(kcal: 140, protein: 3, carbs: 15, fat: 7.5),
        extras: ["potassium": 600], portions: [Portion(label: "1 tub", amount: 500)], source: .custom, processing: .processed)

    @Test func theFoodThatCoversASixthOfTheTargetWins() throws {
        let nutrient = try #require(potassium)
        let personal = [PersonalFood(food: Self.banana, score: 5), PersonalFood(food: Self.potato, score: 1)]
        let fix = try #require(MicroFix.find(for: nutrient, target: 3400, personal: personal, catalog: empty))
        // A medium banana has 422 mg, under a sixth of 3,400: it can't be the fix however often it's eaten.
        #expect(fix.food.id == Self.potato.id)
        #expect(fix.yours)
        #expect(fix.amount >= 3400 / 6)
        #expect(fix.kcal <= 300)
    }

    @Test func aWholeTubIsntAPortion() throws {
        let nutrient = try #require(potassium)
        let fix = try #require(MicroFix.find(for: nutrient, target: 3400, personal: [PersonalFood(food: Self.potatoSalad, score: 1)], catalog: empty))
        // 500 g is 700 kcal: the portion nearest a snack's 150 kcal instead.
        #expect(fix.unit.id == "g")
        #expect(fix.count == 100)
        #expect(fix.kcal == 140)
    }

    @Test func nothingEatenCoversIt() throws {
        let nutrient = try #require(potassium)
        #expect(MicroFix.find(for: nutrient, target: 3400, personal: [PersonalFood(food: Self.banana, score: 1)], catalog: empty) == nil)
    }

    @Test func aFermentedFoodTheyEatComesFirstUnlessUltraProcessed() throws {
        let kefir = Food(
            id: "custom:kefir", name: "Kefir", basis: .g, nutrients: Nutrients(kcal: 63, protein: 3.6, carbs: 4.5, fat: 3.3),
            portions: [Portion(label: "1 cup", amount: 243)], source: .custom, processing: .whole, fermented: true)
        let sweet = Food(
            id: "custom:yogurt", name: "Strawberry yogurt drink", basis: .g, nutrients: Nutrients(kcal: 90, protein: 3, carbs: 15, fat: 2),
            portions: [Portion(label: "1 bottle", amount: 200)], source: .custom, processing: .ultraProcessed, fermented: true)
        let fix = try #require(
            FermentedFix.find(personal: [PersonalFood(food: sweet, score: 9), PersonalFood(food: kefir, score: 1)], catalog: empty))
        #expect(fix.food.id == kefir.id)
        #expect(fix.yours)
        #expect(fix.kcal <= 300)
    }

    @Test func aQuartOfKefirComesDownToAGlass() throws {
        let quart = Food(
            id: "custom:kefir-quart", name: "Kefir", basis: .g, nutrients: Nutrients(kcal: 63, protein: 3.6, carbs: 4.5, fat: 3.3),
            portions: [Portion(label: "1 quart", amount: 976)], source: .custom, processing: .whole, fermented: true)
        let fix = try #require(FermentedFix.make(quart, lastUnitID: nil, lastCount: nil, lastAmount: nil, yours: true))
        #expect(fix.unit.id == "g")
        #expect(fix.count == 150)
    }

    @Test func aFoodThatCantBeIsntOffered() throws {
        // A label's numbers read wrong: 120 g of macros in 100 g. The same food as the person's own is theirs to say.
        let wrong = Nutrients(kcal: 280, protein: 60, carbs: 50, fat: 10)
        func kefir(_ source: FoodSource) -> PersonalFood {
            PersonalFood(
                food: Food(
                    id: "\(source.rawValue):kefir", name: "Kefir", basis: .g, nutrients: wrong, extras: ["potassium": 900],
                    portions: [Portion(label: "1 glass", amount: 100)], source: source, processing: .whole, fermented: true), score: 1)
        }
        let nutrient = try #require(potassium)
        #expect(MicroFix.find(for: nutrient, target: 3400, personal: [kefir(.custom)], catalog: empty) != nil)
        #expect(MicroFix.find(for: nutrient, target: 3400, personal: [kefir(.off)], catalog: empty) == nil)
        #expect(FermentedFix.find(personal: [kefir(.custom)], catalog: empty) != nil)
        #expect(FermentedFix.find(personal: [kefir(.off)], catalog: empty) == nil)
    }

    /// Over the catalog the apps carry, for somebody whose own foods don't help.
    @Test func anEverydayFoodWhenTheirOwnDontCoverIt() throws {
        let catalog = FoodCatalog.standard()
        let nutrient = try #require(potassium)
        let fix = try #require(MicroFix.find(for: nutrient, target: 3400, personal: [PersonalFood(food: Self.banana, score: 5)], catalog: catalog))
        #expect(!fix.yours && fix.food.source == .usda)
        #expect(FoodFix.covers(fix.amount, target: 3400) && FoodFix.fits(kcal: fix.kcal))
        let fermented = try #require(FermentedFix.find(personal: [PersonalFood(food: Self.banana, score: 5)], catalog: catalog))
        #expect(!fermented.yours && Fermented.isFermented(fermented.food.name) && FoodFix.fits(kcal: fermented.kcal))
    }

    /// A catalog food is offered only when it's the one meant, so every everyday food named for a fix has to be found. Skyr is a
    /// packaged food, which this catalog hasn't.
    @Test func everyEverydayFoodIsInTheCatalog() {
        let catalog = FoodCatalog.standard()
        for name in Set(FoodFix.nutrientStaples.values.joined()).union(FoodFix.fermentedStaples).subtracting(["skyr"]).sorted() {
            let score = catalog.candidates(name: name, brand: nil, limit: 3).first?.score ?? 0
            #expect(score >= FoodFix.minimumMatchScore, "\(name)")
        }
    }

    /// Two of the USDA catalog's foods in a file of their own, where nothing better comes first: a spinach salad for "spinach", and a
    /// soy yogurt for the yogurts. (Their rows of `foods` copied from `usda.db` to an empty file with its tables, `terms` filled from
    /// their names, and the search index rebuilt.)
    @Test func aPoorMatchIsntOffered() throws {
        let file = try #require(Bundle.module.url(forResource: "two-foods", withExtension: "db", subdirectory: "Fixtures"))
        let catalog = FoodCatalog(usda: file, off: nil, region: "us")
        func best(_ name: String) throws -> FoodMatch { try #require(catalog.candidates(name: name, brand: nil, limit: 3).first) }

        let salad = try best("spinach")
        let folate = try #require(Micronutrients.info("folate"))
        #expect(salad.food.id == "usda:2709831" && salad.score < FoodFix.minimumMatchScore)
        #expect(MicroFix.find(for: folate, target: 400, personal: [], catalog: catalog) == nil)
        // Only the name keeps it out: somebody who eats it is offered it.
        #expect(MicroFix.find(for: folate, target: 400, personal: [PersonalFood(food: salad.food, score: 1)], catalog: empty) != nil)

        let soy = try best("plain yogurt")
        #expect(soy.food.id == "usda:175227" && soy.score < FoodFix.minimumMatchScore)
        #expect(FermentedFix.find(personal: [], catalog: catalog) == nil)
        #expect(FermentedFix.find(personal: [PersonalFood(food: soy.food, score: 1)], catalog: empty) != nil)
    }

    @Test func theFermentedFoodTheyLogMostIsTheOne() throws {
        func fermented(_ name: String, score: Double) -> PersonalFood {
            PersonalFood(
                food: Food(
                    id: "custom:\(name)", name: name, basis: .g, nutrients: Nutrients(kcal: 63, protein: 3.6, carbs: 4.5, fat: 3.3),
                    portions: [Portion(label: "1 cup", amount: 243)], source: .custom, processing: .whole, fermented: true), score: score)
        }
        let fix = try #require(FermentedFix.find(personal: [fermented("Kefir", score: 1), fermented("Filmjolk", score: 9)], catalog: empty))
        #expect(fix.food.name == "Filmjolk")
    }

    @Test func aSupersededSearchStops() throws {
        let catalog = FoodCatalog.standard()
        // Nothing everyday is named for zinc, so only the person's own foods are looked at.
        let zinc = try #require(Micronutrients.info("zinc"))
        #expect(FoodFix.nutrientStaples["zinc"] == nil)
        var potato = Self.potato
        potato.extras["zinc"] = 5
        let own = [PersonalFood(food: potato, score: 1)]
        #expect(MicroFix.find(for: zinc, target: 11, personal: own, catalog: empty) != nil)
        #expect(MicroFix.find(for: zinc, target: 11, personal: own, catalog: empty, isCancelled: { true }) == nil, "over their own")
        let potassium = try #require(potassium)
        #expect(MicroFix.find(for: potassium, target: 3400, personal: [], catalog: catalog) != nil)
        #expect(MicroFix.find(for: potassium, target: 3400, personal: [], catalog: catalog, isCancelled: { true }) == nil, "over the everyday ones")

        potato.fermented = true
        let fermented = [PersonalFood(food: potato, score: 1)]
        #expect(FermentedFix.find(personal: fermented, catalog: empty) != nil)
        #expect(FermentedFix.find(personal: fermented, catalog: empty, isCancelled: { true }) == nil)
        #expect(FermentedFix.find(personal: [], catalog: catalog) != nil)
        #expect(FermentedFix.find(personal: [], catalog: catalog, isCancelled: { true }) == nil)
    }
}
