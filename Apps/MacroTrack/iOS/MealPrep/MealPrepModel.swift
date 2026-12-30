import FoodDatabase
import Foundation
import HealthBridge
import MealPlanner
import NutritionEngine
import SystemCore
import SystemStore

extension AppModel {
    /// The plan being eaten from, or the next one when it's waiting for its prep day.
    var mealPlan: MealPlan? { MealPlans.current(mealPlans, today: today) }

    /// The plan with meals on a day.
    func mealPlan(covering day: Day) -> MealPlan? { MealPlans.covering(day, in: mealPlans) }

    /// The targets a week from `start` is sized to (`MealPlans.targets`).
    func planTargets(from start: Day) -> PlanTargets {
        let analysis = analysis
        return MealPlans.targets(
            from: start, maintenanceKcal: analysis?.maintenance.kcal, referenceKg: analysis?.referenceKg, phase: analysis?.phase?.kind
        ) { targets(on: $0) }
    }

    /// The Monday after today, prepped on Sunday; or tomorrow, prepped today.
    func planStart(tomorrow: Bool) -> Day { MealPlans.start(tomorrow: tomorrow, today: today) }

    /// What the next plan's setup starts from.
    var nextPlanPreferences: PlanPreferences { MealPlans.setup(after: mealPlans) }

    /// A new week. It replaces a plan that hasn't started; one being eaten from ends where this begins.
    /// A week replaced from the same day keeps its id, so a screen showing it shows the new one.
    @discardableResult
    func makeMealPlan(preferences: PlanPreferences, start: Day) -> MealPlan {
        planVariation = 0
        let (plan, replaces) = MealPlans.make(
            with: planner, preferences: preferences, start: start, targets: planTargets(from: start), plans: mealPlans, id: UUID(), today: today,
            now: Date())
        for id in replaces { store.delete(MealPlan.self, id: id) }
        save(plan)
        return plan
    }

    /// Dishes still to come, in the plan's order: only these can be swapped; the others stay on the
    /// days they were eaten.
    func swappableRecipes(in plan: MealPlan) -> [String] { planner.swappable(plan, today: today) }

    /// The same preferences, another set of dishes for every one still to come; the days already
    /// eaten and the meals logged keep theirs, as a single swap does.
    func shuffleMealPlan(_ plan: MealPlan) {
        guard !swappableRecipes(in: plan).isEmpty else { return }
        planVariation += 1
        save(planner.shuffle(plan, variation: planVariation))
    }

    func swap(_ recipeID: String, in plan: MealPlan) {
        planVariation += 1
        save(planner.swap(recipeID, in: plan, variation: planVariation))
    }

    /// Reads a request ("no fish, more spicy") and replans the week with it. Returns what changed,
    /// in words, or nil when nothing in it applied.
    func applyRequest(_ text: String, to plan: MealPlan) async -> String? {
        let change = await PlanAssistant().read(text, allowCloud: settings.allowCloudAI)
        // A plan deleted while the model was reading stays deleted.
        guard !change.isEmpty, let current = mealPlans.first(where: { $0.id == plan.id }) else { return nil }
        save(planner.replan(current, preferences: change.applied(to: current.preferences), targets: planTargets(from: current.start)))
        return change.summary
    }

    func deleteMealPlan(_ plan: MealPlan) {
        store.delete(MealPlan.self, id: plan.id)
        reloadMealPlans()
    }

    func toggleGrocery(_ id: String, in plan: MealPlan) {
        guard var plan = mealPlans.first(where: { $0.id == plan.id }) else { return }
        if plan.checked.contains(id) { plan.checked.remove(id) } else { plan.checked.insert(id) }
        save(plan)
    }

    // MARK: Prep day at the counter

    /// Counter mode for a plan's prep day: the run under way for it, or a new one.
    func startPrep(_ plan: MealPlan) {
        if prepRun?.planID != plan.id { prepRun = PrepRun(plan: plan, now: Date()) }
        showPrepCounter = true
    }

    /// The scale's readings into the plan, so the containers logged from it are what was cooked. Only
    /// a dish as it was when prep started, or as these readings last left it: one swapped or replanned
    /// since keeps what it has now.
    func saveReadings(_ run: PrepRun) {
        guard var plan = mealPlans.first(where: { $0.id == run.planID }) else { return }
        let weighed = Dictionary(run.weighed.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let planned = Dictionary(run.planned.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let recipes = plan.recipes.map { recipe in
            guard let new = weighed[recipe.id], recipe == planned[recipe.id] || recipe == run.saved[recipe.id] else { return recipe }
            return new
        }
        guard recipes != plan.recipes else { return }
        plan.recipes = recipes
        run.saved = Dictionary(recipes.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        save(plan)
    }

    /// The last step done: the readings kept, counter mode closed and the run over.
    func finishPrep() {
        if let prepRun { saveReadings(prepRun) }
        showPrepCounter = false
        prepRun = nil
    }

    private func save(_ plan: MealPlan) {
        var plan = plan
        plan.updatedAt = Date()
        store.save(plan)
        reloadMealPlans()
    }

    // MARK: Eating from the plan

    /// Logged, as long as what was logged is still there (Undo or a delete un-logs it).
    func isLogged(_ meal: PlannedMeal, in plan: MealPlan) -> Bool { MealPlans.isLogged(meal, in: plan, entries: foodLog.all) }

    /// The plan's meals logged and still in the log, by meal id: `isLogged` for a whole week at once.
    func loggedMeals(in plan: MealPlan) -> Set<String> { MealPlans.loggedMeals(in: plan, entries: plan.days.flatMap { allEntries(on: $0) }) }

    /// One tap: the container (and what goes with it) as one entry, at the time it's logged.
    func logPlanned(_ meal: PlannedMeal, in plan: MealPlan) {
        guard let recipe = plan.recipe(meal.recipeID) else { return }
        let date = MealPlans.logTime(meal, today: today, now: logDate(), calendar: .current)
        let entry = MealPlans.entry(for: recipe, date: date, calendar: .current, now: Date())
        guard log([entry], message: "Logged \(recipe.title)"), var plan = mealPlans.first(where: { $0.id == plan.id }) else { return }
        plan.logged[meal.id] = [entry.id]
        save(plan)
    }
}
