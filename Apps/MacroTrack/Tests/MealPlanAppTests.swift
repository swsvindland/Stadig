import FoodDatabase
import Foundation
import MealPlanner
import NutritionEngine
import SystemCore
import SystemStore
import Testing

@testable import MacroTrack

/// What Stadig Macro shows of a meal plan and logs from one: which week is on, where its meals are offered, what a shopping list and a
/// container say, and the entry a tap leaves.
@MainActor
struct MealPlanAppTests {
    /// A Wednesday.
    static let wednesday = Day(year: 2026, month: 10, day: 21)

    /// A week of every meal from `start`, its dishes the planner's own.
    func week(from start: Day, slots: Set<MealSlot> = Set(MealSlot.allCases)) -> MealPlan {
        MealPlanner(catalog: Catalogs.food).plan(
            start: start, targets: PlanTargets(kcal: 2_300, protein: 180, carbs: 230, fat: 70), preferences: PlanPreferences(slots: slots),
            now: start.date())
    }

    // MARK: Which week

    @Test func theCardsPlanIsTheLastThatIsntOver() {
        let environment = TestEnvironment()
        let today = Self.wednesday
        let over = week(from: today.adding(days: -9), slots: [.dinner])
        let eaten = week(from: today.adding(days: -2), slots: [.dinner])
        let next = week(from: today.adding(days: 5), slots: [.dinner])
        for plan in [next, over, eaten] { environment.store.save(plan) }
        let model = environment.model(on: today)

        #expect(model.mealPlans.map(\.id) == [over.id, eaten.id, next.id])
        #expect(model.mealPlan?.id == next.id, "the one that's waiting for its prep day")
        #expect(model.mealPlan(covering: today)?.id == eaten.id)
        #expect(model.mealPlan(covering: today.adding(days: 4))?.id == eaten.id && model.mealPlan(covering: today.adding(days: 5))?.id == next.id)
        #expect(model.mealPlan(covering: today.adding(days: -3))?.id == over.id)
        #expect(model.mealPlan(covering: today.adding(days: -10)) == nil && model.mealPlan(covering: today.adding(days: 12)) == nil)

        model.deleteMealPlan(next)
        #expect(model.mealPlan?.id == eaten.id)
        model.deleteMealPlan(eaten)
        #expect(model.mealPlan == nil, "a week that's over isn't on the card")
    }

    @Test func aWeekIsSizedToMaintenanceWhileTheAssessmentRuns() throws {
        let environment = TestEnvironment()
        let today = Self.wednesday
        environment.seedSteadyEater(since: today.adding(days: -5), today: today)
        let model = environment.model(on: today)
        let analysis = try #require(model.analysis)
        #expect(analysis.targets.mode == .assessment && analysis.targets.kcal == nil)

        let plan = model.makeMealPlan(preferences: PlanPreferences(slots: [.dinner]), start: model.planStart(tomorrow: false))
        let macros = Targets.macros(kcal: analysis.maintenance.kcal, referenceKg: analysis.referenceKg, phase: nil)
        #expect(plan.start == Day(year: 2026, month: 10, day: 26))
        #expect(plan.targets.kcal == analysis.maintenance.kcal)
        #expect(plan.targets.protein == analysis.targets.protein ?? macros.protein)
        #expect(plan.targets.carbs == analysis.targets.carbs ?? macros.carbs && plan.targets.fat == analysis.targets.fat ?? macros.fat)
    }

    // MARK: Where its meals are

    @Test func aMealIsInTheHourItsTimeFallsIn() {
        let environment = TestEnvironment()
        let today = Self.wednesday
        let plan = week(from: today)
        environment.store.save(plan)
        let model = environment.model(on: today)
        func slots(_ hour: Int) -> [MealSlot] {
            let start = model.selectedDay.at(hour: hour, minute: 0)
            return model.plannedMeals(in: HourGroup(start: start, end: start.addingTimeInterval(3_600), hour: hour)).map(\.meal.slot)
        }
        let expected: [Int: [MealSlot]] = [8: [.breakfast], 12: [.lunch], 15: [.snack], 18: [.dinner]]
        for hour in 0..<24 { #expect(slots(hour) == expected[hour] ?? [], "\(hour):00") }

        // A day ahead has its own, and one the week doesn't cover none.
        model.selectedDay = today.adding(days: 6)
        #expect((0..<24).flatMap(slots) == [.breakfast, .lunch, .snack, .dinner])
        model.selectedDay = today.adding(days: -1)
        #expect((0..<24).flatMap(slots).isEmpty)
    }

    @Test func whatAPlannedMealSaysOfItself() throws {
        let plan = week(from: Self.wednesday)
        var meal = try #require(plan.meals.first { $0.slot == .lunch })
        var bowl = try #require(plan.recipe(meal.recipeID))
        for index in bowl.items.indices { bowl.items[index].onTheDay = false }
        meal.storage = .fridge
        #expect(PlannedMealRow.note(meal, recipe: bowl) == "")
        meal.storage = .freezer
        #expect(PlannedMealRow.note(meal, recipe: bowl) == " · thawed from the freezer")

        bowl.items[0].onTheDay = true
        bowl.items[0].name = "Kimchi"
        #expect(PlannedMealRow.note(meal, recipe: bowl) == " · thawed from the freezer · add kimchi")
        bowl.items[1].onTheDay = true
        bowl.items[1].name = "Sesame seeds"
        meal.storage = .fridge
        #expect(PlannedMealRow.note(meal, recipe: bowl) == " · add kimchi, sesame seeds")
        // A bowl is never put together on the day, whatever its row says.
        meal.storage = .onTheDay
        bowl.keeps = 0
        #expect(PlannedMealRow.note(meal, recipe: bowl) == " · add kimchi, sesame seeds")

        let afternoon = try #require(plan.meals.first { $0.slot == .snack })
        var snack = try #require(plan.recipe(afternoon.recipeID))
        for index in snack.items.indices { snack.items[index].onTheDay = false }
        snack.keeps = 0
        #expect(PlannedMealRow.note(meal, recipe: snack) == " · put together now")
        snack.items[0].onTheDay = true
        snack.items[0].name = "Banana"
        #expect(PlannedMealRow.note(meal, recipe: snack) == " · put together now · add banana")
        // Made ahead, and past the days it keeps.
        snack.keeps = 4
        #expect(PlannedMealRow.note(meal, recipe: snack) == " · add banana")
    }

    // MARK: Shopping, and what's in a container

    @Test func amountsAreSaidAsBefore() throws {
        var item = try #require(Groceries.list(for: week(from: Self.wednesday)).first { !$0.pantry })
        func said(_ grams: Double, liquid: Bool = false, count: Int? = nil, unit: String? = nil, size: String? = nil) -> [String] {
            (item.grams, item.liquid, item.count, item.unit, item.size) = (grams, liquid, count, unit, size)
            return [GroceryPage.amount(item, unit: .kg), GroceryPage.amount(item, unit: .lb)]
        }
        #expect(said(0) == ["", ""])
        #expect(said(10) == ["10 g", "0 oz"])
        #expect(said(250) == ["250 g", "9 oz"])
        #expect(said(450) == ["450 g", "16 oz"])
        #expect(said(500) == ["500 g", "1.1 lb"])
        #expect(said(999.9) == ["999 g", "2.2 lb"])
        #expect(said(1_000) == ["1 kg", "2.2 lb"])
        #expect(said(1_250) == ["1.2 kg", "2.8 lb"], "a tie goes to the even tenth")
        #expect(said(1_350) == ["1.4 kg", "3 lb"])
        #expect(said(12_000) == ["12 kg", "26.5 lb"])
        #expect(said(50, liquid: true) == ["50 ml", "0 cups"])
        #expect(said(100, liquid: true) == ["100 ml", "0.5 cups"])
        #expect(said(240, liquid: true) == ["240 ml", "1 cups"])
        #expect(said(300, liquid: true) == ["300 ml", "1.5 cups"])
        #expect(said(850, liquid: true) == ["850 ml", "3.5 cups"])
        #expect(said(1_500, liquid: true) == ["1.5 L", "6.5 cups"])
        #expect(said(1_200, count: 4, unit: "heads") == ["4 heads · 1.2 kg", "4 heads · 2.6 lb"])
        #expect(said(1_000, count: 2, unit: "tubs", size: "500 g") == ["2 tubs (500 g)", "2 tubs (500 g)"])
        #expect(said(0, count: 1, unit: "jar", size: "500 g") == ["", ""])
        #expect(said(300, count: 3) == ["300 g", "11 oz"])

        func packed(_ grams: Double) -> [String] { [Format.portion(grams, unit: .kg), Format.portion(grams, unit: .lb)] }
        #expect(packed(29.9) == ["29 g", "29 g"])
        #expect(packed(30) == ["30 g", "30 g (1.1 oz)"])
        #expect(packed(182.7) == ["182 g", "182 g (6.4 oz)"])
        #expect(packed(38.9) == ["38 g", "38 g (1.4 oz)"])
        #expect(packed(1_500) == ["1500 g", "1500 g (52.9 oz)"])
    }

    @Test func theSharedListIsByAisleThenWhatToCheckFor() throws {
        let plan = week(from: Self.wednesday)
        let items = Groceries.list(for: plan)
        let parts = GroceryPage.text(plan, unit: .kg).components(separatedBy: "\n\n")
        #expect(parts.first == "Groceries for the week of \(Format.day(Self.wednesday))")
        let aisles = Aisle.allCases.filter { aisle in items.contains { $0.aisle == aisle && !$0.pantry } }
        #expect(
            aisles.count > 2 && parts.dropFirst().compactMap { $0.components(separatedBy: "\n").first } == aisles.map(\.label) + ["Check you have"])
        #expect(try #require(parts.last).components(separatedBy: "\n").dropFirst() == items.filter(\.pantry).map { "- \($0.name)" }[...])
        let first = try #require(items.first)
        #expect(parts[1].contains("\n- \(first.name): \(GroceryPage.amount(first, unit: .kg))"))
    }

    @Test func daysInARow() {
        // Wednesday 21 to Monday 26.
        let days = (0..<6).map { Self.wednesday.adding(days: $0) }
        #expect(Format.span([]) == "")
        #expect(Format.span([days[0]]) == "Wed" && Format.span([days[0], days[0]]) == "Wed")
        #expect(Format.span([days[0], days[1]]) == "Wed–Thu")
        #expect(Format.span([days[5], days[3], days[4]]) == "Sat–Mon", "in any order, over a Sunday")
        #expect(Format.span([days[2], days[0]]) == "Wed, Fri")
        #expect(Format.span([days[4], days[0], days[1], days[0]]) == "Wed, Thu, Sun")
    }

    // MARK: Logging one

    /// Yesterday's, so at its usual time and not now.
    @Test func anEntryIsTheSumOfItsParts() throws {
        let environment = TestEnvironment()
        let today = Self.wednesday
        var plan = week(from: today.adding(days: -1))
        let meal = try #require(plan.meals.first { $0.slot == .lunch })
        let index = try #require(plan.recipes.firstIndex { $0.id == meal.recipeID })
        func part(_ name: String, _ grams: Double, _ kcal: Double, _ iron: Double?, _ processing: Processing?, fermented: Bool? = nil) -> PlannedItem
        {
            PlannedItem(
                ingredientID: name, foodID: "usda:1", name: name, grams: grams, nutrients: Nutrients(kcal: kcal, protein: 10, carbs: 20, fat: 5),
                micros: iron.map { ["iron": $0, "zinc": 1] } ?? [:], processing: processing, fermented: fermented, onTheDay: false)
        }
        // More of it is whole, though the largest part isn't.
        plan.recipes[index].items = [
            part("a", 100, 150, 2, .whole), part("b", 50.5, 250, 0.5, .processed), part("c", 200, 140, nil, .whole),
            part("d", 10, 300, nil, nil, fermented: true),
        ]
        environment.store.save(plan)
        let model = environment.model(on: today)
        model.logPlanned(meal, in: plan)

        let entry = try #require(model.entries.last)
        #expect(entry.name == plan.recipes[index].title && entry.amountLabel == "1 container" && entry.source == .plan)
        #expect(entry.grams == 360.5 && entry.nutrients == Nutrients(kcal: 840, protein: 40, carbs: 80, fat: 20))
        #expect(entry.micros == ["iron": 2.5, "zinc": 2] && entry.processing == .whole && entry.fermented == true)
        #expect(entry.day == meal.day && entry.date == meal.day.at(hour: 12, minute: 30))
        #expect(entry.foodID == nil && entry.count == nil && entry.unitID == nil)
        let saved = try #require(model.mealPlan(covering: today))
        #expect(saved.logged == [meal.id: [entry.id]])
        #expect(model.isLogged(meal, in: saved) && model.loggedMeals(in: saved) == [meal.id])

        let breakfast = try #require(plan.meals.first { $0.slot == .breakfast })
        model.logPlanned(breakfast, in: saved)
        let second = try #require(model.entries.first { $0.date == breakfast.day.at(hour: 8, minute: 0) })
        #expect(second.amountLabel == "1 serving" && second.name == plan.recipe(breakfast.recipeID)?.title)
    }
}
