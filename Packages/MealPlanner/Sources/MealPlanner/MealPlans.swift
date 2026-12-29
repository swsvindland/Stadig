import Foundation
import NutritionEngine
import SystemCore

/// Which week of meals is on, making the next one, and what's logged from one: the same wherever the plan is read. Every list of plans is
/// given in `inOrder`'s order.
public enum MealPlans {
    // MARK: Which week

    /// The one that starts first, first. Two from the same day, planned on two devices before they synced, go by which was changed last.
    public static func inOrder(_ plans: [MealPlan]) -> [MealPlan] {
        plans.sorted { a, b in
            if a.start != b.start { return a.start < b.start }
            return a.updatedAt != b.updatedAt ? a.updatedAt < b.updatedAt : a.id.uuidString < b.id.uuidString
        }
    }

    /// The plan being eaten from, or the next one when it's waiting for its prep day.
    public static func current(_ plans: [MealPlan], today: Day) -> MealPlan? { plans.last { $0.end >= today } }

    /// The plan with meals on a day.
    public static func covering(_ day: Day, in plans: [MealPlan]) -> MealPlan? { plans.last { $0.covers(day) } }

    // MARK: Making one

    /// The targets most days of a meal plan from `start` share, for planning (`DailyTargets.mostShared`):
    /// a week planned on Sunday starts Monday, on the numbers that day's check-in, made that Sunday,
    /// sets, and one whose Monday and Tuesday are still a deload's, at maintenance, is sized to the cut
    /// the other five run on. While the assessment runs (no calorie target yet), maintenance.
    public static func targets(
        from start: Day, maintenanceKcal: Double?, referenceKg: Double?, phase: PhaseKind?, on targets: (Day) -> DailyTargets?
    ) -> PlanTargets {
        let shared = DailyTargets.mostShared((0..<MealPlan.length).compactMap { targets(start.adding(days: $0)) })
        let kcal = shared?.kcal ?? maintenanceKcal ?? 2200
        let macros = Targets.macros(kcal: kcal, referenceKg: referenceKg ?? 75, phase: phase)
        return PlanTargets(
            kcal: kcal, protein: shared?.protein ?? macros.protein, carbs: shared?.carbs ?? macros.carbs, fat: shared?.fat ?? macros.fat)
    }

    /// The Monday after today, prepped on Sunday; or tomorrow, prepped today.
    public static func start(tomorrow: Bool, today: Day) -> Day {
        if tomorrow { return today.adding(days: 1) }
        return today.startOfWeek.adding(days: 7)
    }

    /// What the last plan asked for, to start the next one from. Wishes are for one week; what's left out carries over.
    public static func setup(after plans: [MealPlan]) -> PlanPreferences {
        var preferences = plans.last?.preferences ?? PlanPreferences()
        preferences.want = []
        return preferences
    }

    /// A new week, and the plans it takes the place of: those that haven't started. One being eaten from ends where this begins.
    /// A week replaced from the same day keeps its id, so a screen showing it shows the new one; otherwise it's `id`.
    public static func make(
        with planner: MealPlanner, preferences: PlanPreferences, start: Day, targets: PlanTargets, plans: [MealPlan], id: UUID, today: Day, now: Date
    ) -> (plan: MealPlan, replaces: [UUID]) {
        let recent = Set(plans.last?.recipes.map(\.id) ?? [])
        var plan = planner.plan(start: start, targets: targets, preferences: preferences, recent: recent, now: now)
        plan.id = id
        if let replaced = plans.first(where: { $0.start == start && $0.start > today }) {
            plan.id = replaced.id
            plan.createdAt = replaced.createdAt
        }
        let replaces = plans.filter { $0.id != plan.id && ($0.start >= start || ($0.covers(start) && $0.start > today)) }
        return (plan, replaces.map(\.id))
    }

    // MARK: Eating from one

    /// Logged, as long as what was logged is still there (Undo or a delete un-logs it). `entries` are the log, oldest first, looked
    /// through from the newest back, where a meal logged from the plan is: years of history aren't walked for each meal on screen.
    public static func isLogged(_ meal: PlannedMeal, in plan: MealPlan, entries: [FoodEntry]) -> Bool {
        guard let ids = plan.logged[meal.id] else { return false }
        return entries.reversed().contains { ids.contains($0.id) }
    }

    /// The plan's meals logged and still in the log, by meal id: `isLogged` for a whole week at once,
    /// looking only at the plan's own days, where a meal from it is logged.
    public static func loggedMeals(in plan: MealPlan, entries: [FoodEntry]) -> Set<String> {
        guard !plan.logged.isEmpty else { return [] }
        let present = Set(entries.filter { plan.covers($0.day) }.map(\.id))
        return Set(plan.logged.filter { !present.isDisjoint(with: $0.value) }.keys)
    }

    /// When a meal logged from the plan was eaten: today, when it's logged; a day being caught up, or one ahead, at the meal's usual time.
    public static func logTime(_ meal: PlannedMeal, today: Day, now: Date, calendar: Calendar) -> Date {
        meal.day == today ? now : meal.time(calendar: calendar)
    }

    /// A planned dish as one entry: its numbers summed, its processing the group most of its
    /// calories come from (of two with the same, the more processed), fermented if anything in it is.
    public static func entry(for recipe: PlannedRecipe, id: UUID = UUID(), date: Date, calendar: Calendar, now: Date) -> FoodEntry {
        let n = recipe.nutrients
        var micros: [String: Double] = [:]
        for item in recipe.items { for (key, value) in item.micros { micros[key, default: 0] += value } }
        var byGroup: [Processing: Double] = [:]
        for item in recipe.items { if let p = item.processing { byGroup[p, default: 0] += item.nutrients.kcal } }
        let processing = byGroup.max { ($0.value, $0.key) < ($1.value, $1.key) }?.key
        let fermented = recipe.items.contains { $0.fermented == true }
        let label = recipe.kind == .bowl ? "1 container" : "1 serving"
        return FoodEntry(
            id: id, date: date, day: Day(date, calendar: calendar), name: recipe.title, amountLabel: label,
            grams: recipe.items.map(\.grams).reduce(0, +), nutrients: n, micros: micros, processing: processing,
            fermented: fermented, source: .plan, updatedAt: now)
    }

    // MARK: Where it's offered

    /// The plan's meals in an hour of a day's log: the hour their usual time falls in.
    public static func meals(
        on day: Day, atHour hour: Int, in plans: [MealPlan]
    ) -> [(meal: PlannedMeal, recipe: PlannedRecipe, plan: MealPlan)] {
        guard let plan = covering(day, in: plans) else { return [] }
        return plan.meals(on: day).compactMap { meal in
            guard Int(meal.slot.hour) == hour, let recipe = plan.recipe(meal.recipeID) else { return nil }
            return (meal, recipe, plan)
        }
    }

    /// The plan's meals on a day for Up next, at their slots' usual times. Only that day's: just after midnight
    /// last night's dinner is gone, not next.
    public static func upNext(on day: Day, in plans: [MealPlan], entries: [FoodEntry], calendar: Calendar) -> [UpNext.PlanMeal] {
        guard let plan = covering(day, in: plans) else { return [] }
        return plan.meals(on: day).compactMap { meal in
            guard let recipe = plan.recipe(meal.recipeID) else { return nil }
            return UpNext.PlanMeal(
                id: meal.id, name: recipe.title, time: meal.time(calendar: calendar), nutrients: recipe.nutrients,
                logged: isLogged(meal, in: plan, entries: entries))
        }
    }
}

extension PlannedMeal {
    /// When it's usually eaten: its slot's time, on its day.
    public func time(calendar: Calendar) -> Date { day.at(minutes: Int((slot.hour * 60).rounded()), calendar: calendar) }
}
