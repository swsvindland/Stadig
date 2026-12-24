import FoodDatabase
import FoodLogging
import Foundation
import NutritionEngine
import SystemCore
import Testing

/// Log entries from foods: at an amount, at a new one, and at the person's own numbers.
@Suite("Food entries")
struct FoodEntriesTests {
    func entry(_ food: Food, _ count: Double, _ unit: String, source: EntrySource = .search, confidence: Double? = nil) throws -> FoodEntry {
        FoodEntries.entry(for: food, count: count, unit: try Foods.unit(unit, of: food), source: source, confidence: confidence, date: noon)
    }

    // MARK: A food at an amount

    @Test func anEntryCarriesItsAmount() throws {
        let portion = try #require(FoodUnits.units(for: Foods.banana).first { $0.kind == .portion })
        let entry = FoodEntries.entry(for: Foods.banana, count: 2, unit: portion, source: .recent, date: noon)
        #expect(entry.name == "Bananas, raw" && entry.brand == nil && entry.foodID == "usda:173944")
        #expect(entry.count == 2 && entry.unitID == portion.id && entry.grams == 236)
        #expect(entry.amountLabel == FoodUnits.entryLabel(for: Foods.banana, count: 2, unit: portion) && entry.amountLabel.hasSuffix("236 g"))
        #expect(entry.nutrients.isAbout(kcal: 89 * 2.36))
        #expect(abs((entry.micros?["potassium"] ?? 0) - 358 * 2.36) < 0.01)
        #expect(entry.processing == .whole && entry.fermented == nil)
        #expect(entry.date == noon && entry.source == .recent && !entry.isEstimate)
        #expect(entry.fluid == nil && entry.micros?["caffeine"] == nil, "not a drink")
    }

    @Test func aLatteKeepsItsFluidAndCaffeine() throws {
        let latte = try entry(Foods.latte, 2, "cup")
        #expect(latte.fluid == 480 && latte.grams == 480)
        #expect(latte.brand == "Corner Cafe")
        #expect(latte.micros?["caffeine"] == Caffeine.estimate(name: "Caffe latte", brand: "Corner Cafe", grams: 480))
        #expect((latte.micros?["caffeine"] ?? 0) > 100)
        // What the catalog says stands, none included.
        var decaf = Foods.latte
        decaf.extras["caffeine"] = 0
        #expect(try entry(decaf, 2, "cup").micros?["caffeine"] == 0)
    }

    @Test func oilByTheMillilitreIsntADrink() throws {
        #expect(try entry(Foods.oil, 15, "ml").fluid == nil)
        // Something else by the millilitre is, whatever its name.
        var tonic = Foods.oil
        tonic.name = "Mystery bottle"
        #expect(try entry(tonic, 330, "ml").fluid == 330)
    }

    @Test func anEstimateSaysAbout() throws {
        let guess = try entry(Foods.banana, 120, "g", source: .photo, confidence: 0.7)
        #expect(guess.amountLabel == "≈ 120 g")
        #expect(guess.confidence == 0.7 && guess.isEstimate && guess.source == .photo)
    }

    // MARK: A new amount

    @Test func aNewAmountIsPricedFromTheFood() throws {
        var logged = try entry(Foods.banana, 100, "g")
        // As a catalog update might leave it: not what the food would give now.
        logged.nutrients.kcal = 1
        let bigger = FoodEntries.rescaled(logged, food: Foods.banana, unit: try Foods.unit("oz", of: Foods.banana), count: 8)
        #expect(bigger.nutrients.isAbout(kcal: 89 * 8 * 28.3495 / 100))
        #expect(bigger.count == 8 && bigger.unitID == "oz" && abs((bigger.grams ?? 0) - 226.796) < 0.001)
        #expect(bigger.amountLabel == "8 oz · 227 g")
        #expect(bigger.id == logged.id && bigger.date == logged.date && bigger.updatedAt == logged.updatedAt, "stamped when it's saved")
    }

    @Test func rescaledCaffeineFollowsTheAmount() throws {
        let latte = try entry(Foods.latte, 1, "cup")
        let caffeine = try #require(latte.micros?["caffeine"])
        let large = FoodEntries.rescaled(latte, food: Foods.latte, unit: try Foods.unit("ml", of: Foods.latte), count: 480)
        #expect(large.fluid == 480)
        #expect(abs((large.micros?["caffeine"] ?? 0) - caffeine * 2) < 0.001)
        #expect(abs((large.micros?["calcium"] ?? 0) - 576) < 0.001)
        // The catalog's own is read again, not scaled.
        var listed = Foods.latte
        listed.extras["caffeine"] = 10
        let read = FoodEntries.rescaled(latte, food: listed, unit: try Foods.unit("ml", of: listed), count: 480)
        #expect(read.micros?["caffeine"] == 48)
        // Logged without an amount there's nothing to scale by.
        var unknown = latte
        unknown.grams = nil
        let kept = FoodEntries.rescaled(unknown, food: Foods.latte, unit: try Foods.unit("ml", of: Foods.latte), count: 480)
        #expect(kept.fluid == 240 && kept.micros?["caffeine"] == nil)
    }

    @Test func aFoodThatsGoneScalesByItsCount() {
        let plate = FoodEntry(
            date: noon, name: "Restaurant pasta", amountLabel: "1 serving", grams: 300, count: 1,
            nutrients: Nutrients(kcal: 800, protein: 30, carbs: 90, fat: 30), micros: ["sodium": 900], fluid: 10, source: .quickAdd, updatedAt: noon)
        let two = FoodEntries.rescaled(plate, food: nil, unit: nil, count: 2)
        #expect(two.amountLabel == "2 × 1 serving")
        #expect(two.nutrients.kcal == 1600 && two.micros?["sodium"] == 1800 && two.fluid == 20 && two.grams == 600)
        #expect(FoodEntries.rescaled(plate, food: nil, unit: nil, count: 1) == plate)
        func half(_ locale: String) -> String {
            FoodEntries.rescaled(plate, food: nil, unit: nil, count: 0.5, locale: Locale(identifier: locale)).amountLabel
        }
        #expect(half("en_US") == "0.5 × 1 serving" && half("nb_NO") == "0,5 × 1 serving")
    }

    // MARK: Corrected numbers

    @Test func searchResultsTakeTheCorrection() throws {
        let corrected = try Foods.banana(kcal: 120)
        let matches = [FoodMatch(food: Foods.oil, score: 2, personal: false), FoodMatch(food: Foods.banana, score: 1, personal: true)]
        let found = FoodEntries.corrected(matches, by: [Foods.banana.id: corrected])
        #expect(found.map(\.food) == [Foods.oil, corrected])
        #expect(found.map(\.score) == [2, 1] && found.map(\.personal) == [false, true])
        #expect(FoodEntries.corrected(matches, by: [:]) == matches)
    }

    @Test func aCorrectedFoodIsLoggedAtItsNumbers() throws {
        let corrected = [Foods.banana.id: try Foods.banana(kcal: 120)]
        var logged = try entry(Foods.banana, 150, "g", source: .copied, confidence: 0.8)
        logged.day = Day(year: 2026, month: 3, day: 20)
        logged.loggedAt = noon.addingTimeInterval(-600)
        logged.updatedAt = noon.addingTimeInterval(-60)
        let fresh = FoodEntries.withCorrection(logged, from: corrected)
        #expect(fresh.nutrients.isAbout(kcal: 180) && fresh.grams == 150)
        #expect(fresh.id == logged.id && fresh.day == logged.day && fresh.date == logged.date)
        #expect(fresh.loggedAt == logged.loggedAt && fresh.updatedAt == logged.updatedAt)
        #expect(fresh.source == .copied && fresh.confidence == 0.8 && fresh.amountLabel == "≈ 150 g")
        // At those numbers already, another food, or none: as it was.
        #expect(FoodEntries.withCorrection(fresh, from: corrected) == fresh)
        let oil = try entry(Foods.oil, 15, "ml")
        #expect(FoodEntries.withCorrection(oil, from: corrected) == oil)
        #expect(FoodEntries.withCorrection(logged, from: [:]) == logged)
    }

    @Test func anEntryWithNoAmountKeepsItsNumbers() throws {
        var logged = try entry(Foods.banana, 150, "g")
        logged.grams = nil
        logged.count = nil
        logged.unitID = nil
        #expect(FoodEntries.withCorrection(logged, from: [Foods.banana.id: try Foods.banana(kcal: 120)]) == logged)
    }
}
