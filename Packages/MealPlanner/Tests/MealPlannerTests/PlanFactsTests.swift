import Foundation
import NutritionEngine
import SystemCore
import Testing

@testable import MealPlanner

/// What the pages of a meal plan say of it, before either app has put it in words.
@Suite("Plan facts")
struct PlanFactsTests {
    @Test func daysInARow() {
        // Monday 19 to Tuesday 27.
        let days = (0..<9).map { monday.adding(days: $0) }
        #expect(DayRun([]) == .none)
        #expect(DayRun([days[0]]) == .each([days[0]]) && DayRun([days[0], days[0]]) == .each([days[0]]))
        #expect(DayRun([days[0], days[1]]) == .row(first: days[0], last: days[1]))
        #expect(DayRun([days[8], days[6], days[7]]) == .row(first: days[6], last: days[8]), "in any order, over a Sunday")
        #expect(DayRun([days[2], days[0]]) == .each([days[0], days[2]]))
        #expect(DayRun([days[6], days[0], days[1], days[0]]) == .each([days[0], days[1], days[6]]))
        // The same weekday a week on is another day.
        #expect(DayRun([days[0], days[7]]) == .each([days[0], days[7]]))
    }

    @Test func whichWeekItIs() {
        let plan = planner.plan(start: monday, targets: cut, preferences: PlanPreferences(slots: [.dinner]), now: prepMorning)
        #expect([-1, 0, 6, 7].map { plan.when(today: monday.adding(days: $0)) } == [.nextWeek, .thisWeek, .thisWeek, .over])
    }

    @Test func aContainersAmountIsInWholeGrams() {
        func said(_ grams: Double, _ unit: WeightUnit) -> [Double?] {
            let amount = PackedAmount(grams: grams, unit: unit)
            return [Double(amount.grams), amount.ounces.map { ($0 * 10).rounded() / 10 }]
        }
        #expect(said(29.9, .kg) == [29, nil] && said(29.9, .lb) == [29, nil], "too little to weigh in ounces")
        #expect(said(30, .kg) == [30, nil] && said(30, .lb) == [30, 1.1])
        #expect(said(182.7, .kg) == [182, nil] && said(182.7, .lb) == [182, 6.4])
        #expect(said(38.9, .lb) == [38, 1.4], "the ounces are the amount's, not the whole grams'")
        #expect(said(1_500, .lb) == [1_500, 52.9])
    }

    @Test func whatAPlannedMealSaysOfItself() throws {
        let plan = planner.plan(start: monday, targets: cut, preferences: PlanPreferences(slots: Set(MealSlot.allCases)), now: prepMorning)
        var meal = try #require(plan.meals.first { $0.slot == .lunch })
        func dish(_ slot: MealSlot, add: [String]) throws -> PlannedRecipe {
            let planned = try #require(plan.meals.first { $0.slot == slot })
            var recipe = try #require(plan.recipe(planned.recipeID))
            for index in recipe.items.indices {
                recipe.items[index].onTheDay = index < add.count
                if index < add.count { recipe.items[index].name = add[index] }
            }
            return recipe
        }
        func facts(_ storage: PlannedMeal.Storage, _ recipe: PlannedRecipe) -> [String] {
            meal.storage = storage
            let note = ServingNote(meal: meal, recipe: recipe)
            return (note.thawed ? ["thawed"] : []) + (note.together ? ["together"] : []) + note.add
        }
        var bowl = try dish(.lunch, add: [])
        #expect(facts(.fridge, bowl) == [] && facts(.freezer, bowl) == ["thawed"])
        bowl = try dish(.lunch, add: ["Kimchi", "Sesame seeds"])
        bowl.keeps = 0
        #expect(facts(.fridge, bowl) == ["kimchi", "sesame seeds"] && facts(.freezer, bowl) == ["thawed", "kimchi", "sesame seeds"])
        #expect(facts(.onTheDay, bowl) == ["kimchi", "sesame seeds"], "a bowl is never put together on the day")

        var snack = try dish(.snack, add: ["Banana"])
        snack.keeps = 0
        #expect(facts(.onTheDay, snack) == ["together", "banana"] && facts(.fridge, snack) == ["banana"])
        // Made ahead, and past the days it keeps.
        snack.keeps = 4
        #expect(facts(.onTheDay, snack) == ["banana"])
    }

    /// A chip that says "Peanuts" and leaves nothing out would be believed, and somebody allergic to them looks for one.
    @Test func whatCanBeLeftOutIsLeftOut() {
        #expect(
            PlanPreferences.leaveOut.map(\.word) == ["fish", "shellfish", "pork", "beef", "dairy", "eggs", "gluten", "nuts", "peanuts", "soy"])
        for (word, label) in PlanPreferences.leaveOut {
            let tags = PlanPreferences(avoid: [word]).excludedTags
            #expect(!tags.isEmpty && label.lowercased() == word, "\(word)")
            #expect(Library.ingredients.contains { !PlanPreferences(avoid: [word]).allows($0) }, "\(word) is in something")
        }
    }

    @Test func theBowlsAreLunchAndDinner() {
        #expect(PlanPreferences(slots: Set(MealSlot.allCases)).bowlSlots == [.lunch, .dinner])
        #expect(PlanPreferences(slots: [.dinner, .snack]).bowlSlots == [.dinner] && PlanPreferences(slots: [.breakfast, .snack]).bowlSlots.isEmpty)
    }
}
