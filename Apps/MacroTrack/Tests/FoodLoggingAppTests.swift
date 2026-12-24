import FoodDatabase
import FoodLogging
import Foundation
import NutritionEngine
import SystemCore
import Testing

@testable import MacroTrack

/// What the app logs for a food and an amount, which foods it calls the person's own, and the amount
/// its panel opens with: rules FoodLogging holds, as the iPhone has always had them.
@MainActor
struct FoodLoggingAppTests {
    func model() -> AppModel {
        let model = TestEnvironment().model()
        model.onboard()
        return model
    }

    func food(_ name: String, basis: FoodBasis = .g, kcal: Double = 50, extras: [String: Double] = [:], portions: [Portion] = []) -> Food {
        Food(
            id: "off:\(name)", name: name, basis: basis, nutrients: Nutrients(kcal: kcal, protein: 2, carbs: 8, fat: 1), extras: extras,
            portions: portions, source: .off)
    }

    // MARK: Entries

    @Test func aDrinksEntryHasItsFluidAndCaffeine() throws {
        let model = model()
        let latte = food("Caffe latte", basis: .ml, extras: ["calcium": 120], portions: [Portion(label: "1 cup", amount: 240)])
        let cup = try model.requireUnit(latte, "cup")
        let entry = model.entry(for: latte, count: 2, unit: cup, source: .search)
        #expect(entry.fluid == 480 && entry.grams == 480 && entry.count == 2 && entry.unitID == "cup")
        #expect(entry.amountLabel == "2 cups · 480 ml")
        #expect(abs((entry.micros?["calcium"] ?? 0) - 576) < 0.01)
        #expect((entry.micros?["caffeine"] ?? 0) > 0, "worked out from its name, since the label doesn't say")
        #expect(entry.confidence == nil)

        // Sold by the millilitre and not drunk.
        let oil = food("Olive oil", basis: .ml, kcal: 800)
        let spoon = model.entry(for: oil, count: 15, unit: try model.requireUnit(oil, "ml"), source: .photo, confidence: 0.6)
        #expect(spoon.fluid == nil && spoon.micros == nil)
        #expect(spoon.amountLabel == "≈ 15 ml" && spoon.confidence == 0.6 && spoon.source == .photo)
    }

    @Test func anEntryIsAtTheLoggersTimeUnlessGivenOne() throws {
        let model = model()
        let oats = food("Oats")
        let grams = try model.requireUnit(oats, "g")
        let picked = Date().addingTimeInterval(-3600)
        model.loggerTime = picked
        #expect(model.entry(for: oats, count: 40, unit: grams, source: .search).date == picked)
        let given = Date().addingTimeInterval(-7200)
        #expect(model.entry(for: oats, count: 40, unit: grams, source: .search, date: given).date == given)
    }

    // MARK: The person's foods

    @Test func theirFoodsAreRankedByHowOftenAndHowLately() async throws {
        let model = model()
        let now = Date()
        // Coffee three times two months ago is a quarter each; a banana yesterday is nearly one.
        let old = try (0..<3).map { try model.entry(foodID: Foods.coffeeID, grams: 237, date: now.addingTimeInterval(-Double(60 + $0) * 86_400)) }
        let banana = try model.entry(foodID: Foods.bananaID, grams: 120, date: now.addingTimeInterval(-86_400))
        model.log(old + [banana])
        #expect(await eventually(timeout: .seconds(30)) { model.personal.count == 2 })
        #expect(model.personal.map(\.food.id) == [Foods.bananaID, Foods.coffeeID])
        let coffee = try #require(model.personalFood(Foods.coffeeID))
        #expect(coffee.lastCount == 237 && coffee.lastUnitID == "g" && coffee.lastAmount == 237 && !coffee.favorite)
        #expect(abs(coffee.score - 0.737) < 0.01, "a half for each thirty days, added up")

        model.toggleFavorite(Foods.coffeeID)
        #expect(await eventually(timeout: .seconds(30)) { model.personalFood(Foods.coffeeID)?.favorite == true })
        #expect(abs((model.personalFood(Foods.coffeeID)?.score ?? 0) - 2.737) < 0.01, "two more for a favourite")
    }

    // MARK: The amount panel

    @Test func theAmountOpensAtTheLastPortionLogged() async throws {
        let model = model()
        let banana = try model.requireFood(Foods.bananaID)
        let first = model.draft(for: .add(banana, source: .search))
        let usual = FoodUnits.suggested(for: banana)
        #expect(first.amount.unit == usual.unit && first.amount.base == usual.count && first.units.first == usual.unit)

        model.log([try model.entry(foodID: Foods.bananaID, grams: 85)])
        #expect(await eventually(timeout: .seconds(30)) { model.personalFood(Foods.bananaID) != nil })
        let next = model.draft(for: .add(banana, source: .search))
        #expect(next.amount.unit?.id == "g" && next.amount.count == 85 && next.units.first?.id == "g")
        #expect(next.isOpen && !next.amountChanged)
    }

    @Test func aFoodThatsGoneOpensAsAMultiple() throws {
        let model = model()
        let entry = FoodEntry(
            name: "Restaurant pasta", foodID: "off:gone", amountLabel: "1 plate", grams: 300,
            nutrients: Nutrients(kcal: 800, protein: 30, carbs: 90, fat: 30), source: .search)
        var draft = model.draft(for: .edit(entry))
        #expect(draft.food == nil && draft.units.isEmpty && draft.amount.unit == nil && draft.amount.count == 1)
        #expect(draft.nutrients == entry.nutrients)
        #expect(draft.foldAmount == nil)
        draft.amount.choose(1.5)
        #expect(draft.nutrients.kcal == 1200)
        let edited = try #require(model.edited(draft, at: entry.date))
        #expect(edited.nutrients.kcal == 1200 && edited.amountLabel == "1.5 × 1 plate" && edited.grams == 450)
        draft.amount.press(.delete)
        #expect(model.edited(draft, at: entry.date) == nil, "no amount, nothing to save")
    }
}
