import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// Saving foods as a meal and changing one that's saved, and the meals on the Log tab's now line.
@Suite("Saved meal edits")
struct SavedMealEditsTests {
    let monday = Day(year: 2026, month: 3, day: 2)

    func food(_ name: String, _ minute: Int = 0, kcal: Double = 200, in zone: TestZone) -> FoodEntry {
        zone.food(name, zone.at(monday, 8, minute), kcal: kcal)
    }

    @Test(arguments: TestZone.both) func aMealIsNewSavedOrChanged(in zone: TestZone) {
        let foods = [food("Oats", in: zone), food("Milk", 1, in: zone)]
        let meal = SavedMealEdits.made(named: "Breakfast", from: foods)
        #expect(SavedMealEdits.state(of: foods, in: []) == .new)
        #expect(SavedMealEdits.state(of: foods, in: [meal]) == .saved(meal))
        var bigger = foods
        bigger[0].nutrients.kcal = 400
        #expect(SavedMealEdits.state(of: bigger, in: [meal]) == .changed(meal))
        let updated = SavedMealEdits.updated(meal, from: bigger)
        #expect(SavedMealEdits.state(of: bigger, in: [updated]) == .saved(updated))
        #expect(SavedMealEdits.state(of: [foods[0]], in: [meal]) == .new)
    }

    @Test(arguments: TestZone.both) func aBlankNameTakesTheSuggestedOne(in zone: TestZone) {
        let foods = [food("Milk", 1, in: zone), food("Oats, rolled", in: zone)]
        #expect(SavedMealEdits.made(named: " \n", from: foods).name == SavedMeals.suggestedName(foods))
        let named = SavedMealEdits.made(named: "  Breakfast ", from: foods)
        #expect(named.name == "Breakfast")
        #expect(named.foods.map(\.name) == ["Oats, rolled", "Milk"], "in the order eaten")
    }

    @Test(arguments: TestZone.both) func anUpdateKeepsTheMealAndItsName(in zone: TestZone) {
        let meal = SavedMealEdits.made(named: "Breakfast", from: [food("Oats", in: zone), food("Milk", 1, in: zone)])
        let updated = SavedMealEdits.updated(meal, from: [food("Milk", 1, kcal: 90, in: zone), food("Oats", kcal: 400, in: zone)])
        #expect(updated.id == meal.id && updated.name == "Breakfast")
        #expect(updated.foods.map(\.nutrients.kcal) == [400, 90])
    }

    @Test(arguments: TestZone.both) func aRenameToTheSameNameIsNothing(in zone: TestZone) throws {
        let meal = SavedMealEdits.made(named: "Breakfast", from: [food("Oats", in: zone)])
        #expect(SavedMealEdits.renamed(meal, to: "Breakfast") == .nothing)
        #expect(SavedMealEdits.renamed(meal, to: " Breakfast ") == .nothing)
        #expect(SavedMealEdits.renamed(meal, to: "  ") == .nothing)
        var brunch = meal
        brunch.name = "Brunch"
        #expect(SavedMealEdits.renamed(meal, to: " Brunch ") == .save(brunch))
    }

    @Test(arguments: TestZone.both) func lastFoodOutDeletesTheMeal(in zone: TestZone) {
        let oats = food("Oats", in: zone)
        let milk = food("Milk", 1, in: zone)
        let meal = SavedMealEdits.made(named: "Breakfast", from: [oats, milk])
        var half = milk
        half.nutrients.kcal = 100
        var changed = meal
        changed.foods = [oats, half]
        #expect(SavedMealEdits.replacing(food: milk.id, in: meal, with: half) == .save(changed))
        var alone = meal
        alone.foods = [oats]
        #expect(SavedMealEdits.replacing(food: milk.id, in: meal, with: nil) == .save(alone))
        #expect(SavedMealEdits.replacing(food: oats.id, in: alone, with: nil) == .delete(alone), "whole, for its Undo")
        #expect(SavedMealEdits.replacing(food: milk.id, in: alone, with: half) == .nothing, "taken out on another device")
    }

    @Test(arguments: TestZone.both) func aMealIsStampedPastItsCopy(in zone: TestZone) {
        let now = zone.at(monday, 8)
        var meal = SavedMealEdits.made(named: "Breakfast", from: [food("Oats", in: zone)])
        #expect(SavedMealEdits.stamped(meal, at: now).updatedAt == now, "a new one at the moment it's saved")
        meal.updatedAt = now.addingTimeInterval(3600)
        #expect(SavedMealEdits.stamped(meal, at: now).updatedAt == now.addingTimeInterval(3600.001))
    }

    @Test(arguments: TestZone.both) func theNowLineLeadsWithTheRecentDaysMeal(in zone: TestZone) {
        let foods = [food("Oats", in: zone), food("Milk", 1, in: zone)]
        let usual = Moment(entries: foods)
        func suggested(_ name: String, _ foods: [FoodEntry], usualNow: Bool = true) -> MealSuggestion {
            MealSuggestion(meal: SavedMealEdits.made(named: name, from: foods), score: 1, usualNow: usualNow)
        }
        let singles = ["Eggs", "Toast", "Juice", "Tea"].map { suggested($0, [food($0, in: zone)]) }
        #expect(SavedMealEdits.nowLine(usual: nil, suggestions: []).isEmpty)
        #expect(
            SavedMealEdits.nowLine(usual: usual, suggestions: singles) == [.sameAs(usual)] + singles.prefix(3).map { .saved($0.meal) },
            "three saved meals at most")

        // Saved, it's offered once, by its name.
        let breakfast = suggested("Breakfast", foods)
        #expect(SavedMealEdits.nowLine(usual: usual, suggestions: [breakfast]) == [.saved(breakfast.meal)])
        // Saved but not usual at this hour, it isn't on the line itself, so the recent day's is.
        let elsewhen = suggested("Breakfast", foods, usualNow: false)
        #expect(SavedMealEdits.nowLine(usual: usual, suggestions: [elsewhen]) == [.sameAs(usual)])
    }
}
