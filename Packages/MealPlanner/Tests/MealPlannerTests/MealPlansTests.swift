import FoodDatabase
import Foundation
import NutritionEngine
import SystemCore
import Testing

@testable import MealPlanner

/// Which week of meals is on, making the next one, and what's logged from one.
@Suite("Meal plans")
struct MealPlansTests {
    /// A Wednesday.
    static let wednesday = Day(year: 2026, month: 10, day: 21)

    static func calendar(_ zone: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone) ?? .gmt
        return calendar
    }

    func week(from start: Day, slots: Set<MealSlot> = Set(MealSlot.allCases)) -> MealPlan {
        planner.plan(start: start, targets: cut, preferences: PlanPreferences(slots: slots), now: start.date())
    }

    func made(from start: Day, after plans: [MealPlan], today: Day, id: UUID = UUID(), now: Date = prepMorning) -> (plan: MealPlan, replaces: [UUID])
    {
        MealPlans.make(
            with: planner, preferences: PlanPreferences(slots: [.dinner]), start: start, targets: cut, plans: plans, id: id, today: today, now: now)
    }

    // MARK: Which week

    @Test func theCardsPlanIsTheLastThatIsntOver() {
        let today = Self.wednesday
        let over = week(from: today.adding(days: -9), slots: [.dinner])
        let eaten = week(from: today.adding(days: -2), slots: [.dinner])
        let next = week(from: today.adding(days: 5), slots: [.dinner])
        let plans = MealPlans.inOrder([next, over, eaten])
        #expect(plans == [over, eaten, next])
        #expect(MealPlans.current(plans, today: today) == next, "the one that's waiting for its prep day")
        #expect(MealPlans.current([over, eaten], today: today) == eaten)
        #expect(
            MealPlans.current([over, eaten], today: eaten.end) == eaten && MealPlans.current([over, eaten], today: eaten.end.adding(days: 1)) == nil)
        #expect(MealPlans.current([], today: today) == nil)

        #expect(MealPlans.covering(today, in: plans) == eaten)
        #expect(MealPlans.covering(next.start.adding(days: -1), in: plans) == eaten && MealPlans.covering(next.start, in: plans) == next)
        #expect(MealPlans.covering(over.start.adding(days: -1), in: plans) == nil && MealPlans.covering(next.end.adding(days: 1), in: plans) == nil)
        // Two weeks that share a day: the later one is eaten from.
        let early = week(from: today, slots: [.dinner])
        #expect(MealPlans.covering(today, in: MealPlans.inOrder([early, eaten])) == early)
    }

    /// Made on two devices before they synced: whichever way they're read, the same one is on.
    @Test func twoWeeksFromOneDayAreInOneOrder() {
        var older = week(from: monday, slots: [.dinner])
        var newer = older
        older.id = UUID(uuidString: "FFFFFFFF-0000-0000-0000-000000000000") ?? UUID()
        newer.id = UUID(uuidString: "00000000-0000-0000-0000-000000000000") ?? UUID()
        newer.updatedAt = older.updatedAt.addingTimeInterval(60)
        #expect(MealPlans.inOrder([older, newer]) == [older, newer] && MealPlans.inOrder([newer, older]) == [older, newer])
        newer.updatedAt = older.updatedAt
        #expect(MealPlans.inOrder([older, newer]) == [newer, older] && MealPlans.inOrder([newer, older]) == [newer, older])
    }

    // MARK: Making one

    @Test func aWeekIsSizedToWhatMostOfItsDaysShare() {
        let deload = DailyTargets(mode: .dietBreak, kcal: 2_700, protein: 170, carbs: 330, fat: 80, note: "Deload")
        let cut = DailyTargets(mode: .phase, kcal: 2_200, protein: 175, carbs: 200, fat: 65, note: "")
        var asked: [Day] = []
        let targets = MealPlans.targets(from: monday, maintenanceKcal: 2_600, referenceKg: 80, phase: .cut) { day in
            asked.append(day)
            return day < monday.adding(days: 2) ? deload : cut
        }
        #expect(targets == PlanTargets(kcal: 2_200, protein: 175, carbs: 200, fat: 65))
        #expect(asked == (0..<7).map { monday.adding(days: $0) }, "the week's own days")
    }

    @Test func aWeekWithNoTargetsYetIsSizedToMaintenance() {
        let assessment = DailyTargets(mode: .assessment, kcal: nil, protein: 150, carbs: nil, fat: nil, note: "")
        let macros = Targets.macros(kcal: 2_600, referenceKg: 80, phase: .leanBulk)
        #expect(
            MealPlans.targets(from: monday, maintenanceKcal: 2_600, referenceKg: 80, phase: .leanBulk) { _ in assessment }
                == PlanTargets(kcal: 2_600, protein: 150, carbs: macros.carbs, fat: macros.fat))
        // Before there's an analysis at all.
        let plain = Targets.macros(kcal: 2_200, referenceKg: 75, phase: nil)
        #expect(
            MealPlans.targets(from: monday, maintenanceKcal: nil, referenceKg: nil, phase: nil) { _ in nil }
                == PlanTargets(kcal: 2_200, protein: plain.protein, carbs: plain.carbs, fat: plain.fat))
    }

    @Test func aWeekStartsOnMondayOrTomorrow() {
        // Wednesday, Sunday and Monday.
        #expect(MealPlans.start(tomorrow: false, today: Self.wednesday) == Day(year: 2026, month: 10, day: 26))
        #expect(MealPlans.start(tomorrow: false, today: monday.adding(days: -1)) == monday)
        #expect(MealPlans.start(tomorrow: false, today: monday) == monday.adding(days: 7))
        #expect(MealPlans.start(tomorrow: true, today: Self.wednesday) == Self.wednesday.adding(days: 1))
    }

    @Test func wishesDontCarryOver() {
        #expect(MealPlans.setup(after: []) == PlanPreferences())
        var first = week(from: monday.adding(days: -7))
        first.preferences.diet = .vegetarian
        var last = week(from: monday)
        last.preferences = PlanPreferences(
            slots: [.dinner], diet: .pescatarian, avoid: ["shellfish", "peanuts"], want: ["japanese-curry"], cheaper: true, quicker: true,
            oneDish: true)
        #expect(
            MealPlans.setup(after: [first, last])
                == PlanPreferences(
                    slots: [.dinner], diet: .pescatarian, avoid: ["shellfish", "peanuts"], cheaper: true, quicker: true, oneDish: true),
            "what's left out stays left out")
    }

    @Test func aWeekInUseIsKept() {
        let today = Self.wednesday
        let eaten = week(from: today.adding(days: -2), slots: [.dinner])
        // The next one begins while it's being eaten: it isn't replaced, the later one takes over from its first day.
        for start in [today.adding(days: 1), eaten.end.adding(days: 1)] {
            let (plan, replaces) = made(from: start, after: [eaten], today: today)
            #expect(replaces.isEmpty && plan.id != eaten.id && plan.start == start, "\(start)")
            #expect(MealPlans.covering(today, in: MealPlans.inOrder([eaten, plan])) == eaten)
            #expect(MealPlans.covering(start, in: MealPlans.inOrder([eaten, plan])) == plan)
        }
        // One that began today is in use too.
        let begun = week(from: today, slots: [.dinner])
        #expect(made(from: today.adding(days: 1), after: [begun], today: today).replaces.isEmpty)
        // And one that's over stays in the history.
        let over = week(from: today.adding(days: -9), slots: [.dinner])
        #expect(made(from: today.adding(days: 1), after: [over], today: today).replaces.isEmpty)
    }

    @Test func aWeekThatHasntBegunIsReplaced() {
        let today = Self.wednesday
        let next = week(from: today.adding(days: 5), slots: [.dinner])
        let later = week(from: today.adding(days: 12), slots: [.dinner])
        // From tomorrow, which both come after; and from a day into the next.
        #expect(made(from: today.adding(days: 1), after: [next, later], today: today).replaces == [next.id, later.id])
        #expect(made(from: next.start.adding(days: 2), after: [next, later], today: today).replaces == [next.id, later.id])
        #expect(made(from: next.end, after: [next], today: today).replaces == [next.id])
        #expect(made(from: next.end.adding(days: 1), after: [next], today: today).replaces.isEmpty)
    }

    @Test func theSameMondayKeepsItsID() {
        let today = Self.wednesday
        let start = today.adding(days: 5)
        let id = UUID()
        let now = today.date().addingTimeInterval(3_600)
        let first = made(from: start, after: [], today: today, id: id, now: now).plan
        #expect(first.id == id && first.createdAt == now && first.updatedAt == now)
        let (second, replaces) = made(from: start, after: [first], today: today, now: now.addingTimeInterval(60))
        #expect(second.id == id && second.createdAt == now && replaces.isEmpty, "a screen showing the week shows the new one")
        #expect(second.updatedAt == now.addingTimeInterval(60))

        // One that starts today is being eaten from: another from the same day is another plan, and this one goes.
        let (third, gone) = made(from: start, after: [first], today: start, now: now)
        #expect(third.id != id && gone == [id])
    }

    /// The last week's dishes are the last to come round again.
    @Test func theLastWeeksDishesArentTheNextOnes() {
        let first = made(from: monday, after: [], today: monday).plan
        let second = made(from: monday.adding(days: 7), after: [first], today: monday).plan
        #expect(!first.recipes.isEmpty && Set(second.recipes.map(\.id)).isDisjoint(with: first.recipes.map(\.id)))
    }

    // MARK: When

    @Test func planningOverTheClocksChange() throws {
        let oslo = Self.calendar("Europe/Oslo")
        // Weeks that end on the Sundays the clocks change, 25 October 2026 and 28 March 2027.
        for (start, before, after) in [(Day(year: 2026, month: 10, day: 19), -2, -1), (Day(year: 2027, month: 3, day: 22), -1, -2)] {
            let plan = week(from: start)
            #expect(plan.days.count == 7 && Set(plan.meals.map(\.day)) == Set(plan.days))
            for (day, offset) in [(plan.end.adding(days: -1), before), (plan.end, after)] {
                let times = plan.meals(on: day).map { $0.time(calendar: oslo) }
                #expect(
                    times
                        == [8.0, 12.5, 15.5, 18.5].map { day.date(calendar: Self.calendar("UTC")).addingTimeInterval(($0 + Double(offset)) * 3_600) },
                    "\(day)")
            }
            #expect(MealPlans.start(tomorrow: false, today: plan.end) == plan.end.adding(days: 1))
        }
    }

    @Test func aMealAheadIsAtItsTime() throws {
        let zone = Self.calendar("Asia/Tokyo")
        let today = Self.wednesday
        let now = today.at(hour: 21, minute: 14, second: 9, calendar: zone)
        let plan = week(from: today.adding(days: -1))
        for meal in plan.meals {
            let time = MealPlans.logTime(meal, today: today, now: now, calendar: zone)
            #expect(meal.day == today ? time == now : time == meal.time(calendar: zone), "\(meal.id)")
        }
        let snack = try #require(plan.meals(on: today.adding(days: 1)).first { $0.slot == .snack })
        #expect(MealPlans.logTime(snack, today: today, now: now, calendar: zone) == today.adding(days: 1).at(hour: 15, minute: 30, calendar: zone))
    }

    // MARK: What's logged

    func item(
        _ name: String, grams: Double = 100, kcal: Double, iron: Double? = nil, _ processing: Processing? = nil, fermented: Bool? = nil
    ) -> PlannedItem {
        PlannedItem(
            ingredientID: name, foodID: "usda:1", name: name, grams: grams, nutrients: Nutrients(kcal: kcal, protein: 10, carbs: 20, fat: 5),
            micros: iron.map { ["iron": $0, "zinc": 1] } ?? [:], processing: processing, fermented: fermented, onTheDay: false)
    }

    func dish(_ slot: MealSlot, _ items: [PlannedItem]) throws -> PlannedRecipe {
        let plan = week(from: monday)
        let meal = try #require(plan.meals.first { $0.slot == slot })
        var recipe = try #require(plan.recipe(meal.recipeID))
        recipe.items = items
        return recipe
    }

    @Test func anEntryIsTheSumOfItsParts() throws {
        // More of it is whole, though the largest part isn't.
        let bowl = try dish(
            .lunch,
            [
                item("a", kcal: 150, iron: 2, .whole), item("b", grams: 50.5, kcal: 250, iron: 0.5, .processed),
                item("c", grams: 200, kcal: 140, .whole),
                item("d", grams: 10, kcal: 300, fermented: true),
            ])
        let zone = Self.calendar("UTC")
        let (id, date, now) = (UUID(), monday.at(hour: 12, minute: 30, calendar: zone), monday.at(hour: 20, minute: 0, calendar: zone))
        #expect(
            MealPlans.entry(for: bowl, id: id, date: date, calendar: zone, now: now)
                == FoodEntry(
                    id: id, date: date, day: monday, name: bowl.title, amountLabel: "1 container", grams: 360.5,
                    nutrients: Nutrients(kcal: 840, protein: 40, carbs: 80, fat: 20), micros: ["iron": 2.5, "zinc": 2], processing: .whole,
                    fermented: true,
                    source: .plan, updatedAt: now))

        let breakfast = MealPlans.entry(for: try dish(.breakfast, [item("a", kcal: 300)]), date: date, calendar: zone, now: now)
        #expect(breakfast.amountLabel == "1 serving" && breakfast.processing == nil && breakfast.fermented == false && breakfast.micros == nil)
    }

    /// Which came out first was left to the order of a dictionary, another on every launch.
    @Test func ofTwoGroupsWithTheSameCaloriesTheMoreProcessedIsSaid() throws {
        let zone = Self.calendar("UTC")
        for a in Processing.allCases {
            for b in Processing.allCases {
                let recipe = try dish(.lunch, [item("a", kcal: 120, a), item("b", kcal: 120, b), item("c", kcal: 500)])
                #expect(MealPlans.entry(for: recipe, date: prepMorning, calendar: zone, now: prepMorning).processing == max(a, b), "\(a) and \(b)")
            }
        }
    }

    /// Dinner at half past six in Tokyo is that day's, wherever the device's own calendar is.
    @Test func anEntrysDayIsTheCallersZone() throws {
        let plan = week(from: monday)
        for zone in ["Asia/Tokyo", "Pacific/Kiritimati", "America/Los_Angeles", "Pacific/Pago_Pago"].map(Self.calendar) {
            for meal in plan.meals(on: monday.adding(days: 1)) {
                let recipe = try #require(plan.recipe(meal.recipeID))
                let date = MealPlans.logTime(meal, today: monday, now: prepMorning, calendar: zone)
                #expect(MealPlans.entry(for: recipe, date: date, calendar: zone, now: prepMorning).day == meal.day, "\(zone.timeZone.identifier)")
            }
        }
    }

    @Test func aMealIsLoggedWhileItsEntryIsThere() throws {
        let zone = Self.calendar("UTC")
        var plan = week(from: monday)
        let (lunch, dinner) = (plan.meals(on: monday)[1], plan.meals(on: monday)[3])
        func entry(_ meal: PlannedMeal) throws -> FoodEntry {
            MealPlans.entry(for: try #require(plan.recipe(meal.recipeID)), date: meal.time(calendar: zone), calendar: zone, now: prepMorning)
        }
        let entries = [try entry(lunch), try entry(dinner)]
        #expect(!MealPlans.isLogged(lunch, in: plan, entries: entries) && MealPlans.loggedMeals(in: plan, entries: entries).isEmpty)

        plan.logged = [lunch.id: [UUID(), entries[0].id], dinner.id: [entries[1].id]]
        #expect(MealPlans.isLogged(lunch, in: plan, entries: entries) && MealPlans.isLogged(dinner, in: plan, entries: entries))
        #expect(MealPlans.loggedMeals(in: plan, entries: entries) == [lunch.id, dinner.id])
        // One deleted.
        #expect(!MealPlans.isLogged(lunch, in: plan, entries: [entries[1]]) && MealPlans.loggedMeals(in: plan, entries: [entries[1]]) == [dinner.id])
        #expect(!MealPlans.isLogged(plan.meals(on: monday)[0], in: plan, entries: entries))
        // The week at a glance looks at its own days: one moved off them isn't found there.
        var moved = entries[0]
        moved.day = monday.adding(days: -1)
        #expect(MealPlans.loggedMeals(in: plan, entries: [moved, entries[1]]) == [dinner.id])
    }

    // MARK: Where it's offered

    @Test func aMealIsInTheHourItsTimeFallsIn() {
        let plan = week(from: Self.wednesday)
        func slots(_ hour: Int, on day: Day = Self.wednesday) -> [MealSlot] {
            MealPlans.meals(on: day, atHour: hour, in: [plan]).map(\.meal.slot)
        }
        let expected: [Int: [MealSlot]] = [8: [.breakfast], 12: [.lunch], 15: [.snack], 18: [.dinner]]
        for hour in 0..<24 { #expect(slots(hour) == expected[hour] ?? [], "\(hour):00") }
        #expect((0..<24).flatMap { slots($0, on: plan.end) } == [.breakfast, .lunch, .snack, .dinner])
        #expect((0..<24).allSatisfy { slots($0, on: plan.start.adding(days: -1)).isEmpty && slots($0, on: plan.end.adding(days: 1)).isEmpty })
        for (meal, recipe, from) in MealPlans.meals(on: Self.wednesday, atHour: 12, in: [plan]) {
            #expect(recipe.id == meal.recipeID && from == plan && meal.day == Self.wednesday)
        }
    }

    @Test func aMealWhoseDishIsGoneIsntOffered() {
        var plan = week(from: monday)
        plan.recipes = []
        #expect((0..<24).allSatisfy { MealPlans.meals(on: monday, atHour: $0, in: [plan]).isEmpty })
        #expect(MealPlans.upNext(on: monday, in: [plan], entries: [], calendar: Self.calendar("UTC")).isEmpty)
    }

    @Test func upNextHasTheDaysMealsAndNoOther() throws {
        let zone = Self.calendar("Asia/Tokyo")
        var plan = week(from: monday)
        let breakfast = plan.meals(on: monday)[0]
        let entry = MealPlans.entry(
            for: try #require(plan.recipe(breakfast.recipeID)), date: breakfast.time(calendar: zone), calendar: zone, now: prepMorning)
        plan.logged = [breakfast.id: [entry.id]]
        let next = MealPlans.upNext(on: monday, in: [plan], entries: [entry], calendar: zone)
        #expect(next.map(\.id) == plan.meals(on: monday).map(\.id) && next.map(\.logged) == [true, false, false, false])
        let clock = [(8, 0), (12, 30), (15, 30), (18, 30)].map { monday.at(hour: $0.0, minute: $0.1, calendar: zone) }
        #expect(next.map(\.time) == clock)
        for (meal, shown) in zip(plan.meals(on: monday), next) {
            let recipe = try #require(plan.recipe(meal.recipeID))
            #expect(shown.name == recipe.title && shown.nutrients == recipe.nutrients)
        }
        #expect(MealPlans.upNext(on: monday.adding(days: -1), in: [plan], entries: [entry], calendar: zone).isEmpty)
        // Its entry deleted, breakfast is still to come.
        let deleted = MealPlans.upNext(on: monday, in: [plan], entries: [], calendar: zone)
        #expect(deleted.map(\.id) == next.map(\.id) && deleted.map(\.logged) == [false, false, false, false])
    }
}
