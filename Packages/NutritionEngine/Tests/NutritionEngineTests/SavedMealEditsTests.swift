import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// Saving foods as a meal and changing one that's saved, and the meals on the Log tab's now line.
@Suite("Saved meal edits")
struct SavedMealEditsTests {
    static let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/New_York")!
        return c
    }()
    let calendar = Self.calendar
    let monday = Day(year: 2026, month: 3, day: 2)
    var now: Date { at(8) }

    func at(_ hour: Int, _ minute: Int = 0) -> Date { monday.at(hour: hour, minute: minute, calendar: calendar) }

    func food(_ name: String, _ minute: Int = 0, kcal: Double = 200) -> FoodEntry {
        FoodEntry(
            date: at(8, minute), day: monday, name: name, amountLabel: "1 serving",
            nutrients: Nutrients(kcal: kcal, protein: 10, carbs: 20, fat: 5), source: .search, updatedAt: at(8, minute))
    }

    @Test func aMealIsNewSavedOrChanged() {
        let foods = [food("Oats"), food("Milk", 1)]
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

    @Test func aBlankNameTakesTheSuggestedOne() {
        let foods = [food("Milk", 1), food("Oats, rolled")]
        #expect(SavedMealEdits.made(named: " \n", from: foods).name == SavedMeals.suggestedName(foods))
        let named = SavedMealEdits.made(named: "  Breakfast ", from: foods)
        #expect(named.name == "Breakfast")
        #expect(named.foods.map(\.name) == ["Oats, rolled", "Milk"], "in the order eaten")
    }

    @Test func anUpdateKeepsTheMealAndItsName() {
        let meal = SavedMealEdits.made(named: "Breakfast", from: [food("Oats"), food("Milk", 1)])
        let updated = SavedMealEdits.updated(meal, from: [food("Milk", 1, kcal: 90), food("Oats", kcal: 400)])
        #expect(updated.id == meal.id && updated.name == "Breakfast")
        #expect(updated.foods.map(\.nutrients.kcal) == [400, 90])
    }

    @Test func aRenameToTheSameNameIsNothing() throws {
        let meal = SavedMealEdits.made(named: "Breakfast", from: [food("Oats")])
        #expect(SavedMealEdits.renamed(meal, to: "Breakfast") == .nothing)
        #expect(SavedMealEdits.renamed(meal, to: " Breakfast ") == .nothing)
        #expect(SavedMealEdits.renamed(meal, to: "  ") == .nothing)
        var brunch = meal
        brunch.name = "Brunch"
        #expect(SavedMealEdits.renamed(meal, to: " Brunch ") == .save(brunch))
    }

    @Test func lastFoodOutDeletesTheMeal() {
        let oats = food("Oats")
        let milk = food("Milk", 1)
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

    @Test func aMealIsStampedPastItsCopy() {
        var meal = SavedMealEdits.made(named: "Breakfast", from: [food("Oats")])
        #expect(SavedMealEdits.stamped(meal, at: now).updatedAt == now, "a new one at the moment it's saved")
        meal.updatedAt = now.addingTimeInterval(3600)
        #expect(SavedMealEdits.stamped(meal, at: now).updatedAt == now.addingTimeInterval(3600.001))
    }

    @Test func theNowLineLeadsWithTheRecentDaysMeal() {
        let foods = [food("Oats"), food("Milk", 1)]
        let usual = Moment(entries: foods)
        func suggested(_ name: String, _ foods: [FoodEntry], usualNow: Bool = true) -> MealSuggestion {
            MealSuggestion(meal: SavedMealEdits.made(named: name, from: foods), score: 1, usualNow: usualNow)
        }
        let singles = ["Eggs", "Toast", "Juice", "Tea"].map { suggested($0, [food($0)]) }
        #expect(SavedMealEdits.nowLine(at: now, usual: nil, suggestions: []).isEmpty)
        #expect(
            SavedMealEdits.nowLine(at: now, usual: usual, suggestions: singles) == [.sameAs(usual)] + singles.prefix(3).map { .saved($0.meal) },
            "three saved meals at most")

        // Saved, it's offered once, by its name.
        let breakfast = suggested("Breakfast", foods)
        #expect(SavedMealEdits.nowLine(at: now, usual: usual, suggestions: [breakfast]) == [.saved(breakfast.meal)])
        // Saved but not usual at this hour, it isn't on the line itself, so the recent day's is.
        let elsewhen = suggested("Breakfast", foods, usualNow: false)
        #expect(SavedMealEdits.nowLine(at: now, usual: usual, suggestions: [elsewhen]) == [.sameAs(usual)])
    }
}
