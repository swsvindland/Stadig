import Foundation
import NutritionEngine
import SystemCore
import SystemStore

extension AppModel {
    func savedMeal(_ id: UUID) -> SavedMeal? { savedMeals.first { $0.id == id } }

    /// The foods a food logged at `date` (else at the open logger's time) would join: the meal the
    /// logger is adding to, so what's gone in so far stays in sight.
    func mealBeingLogged(at date: Date? = nil) -> Moment? {
        let date = date ?? logDate()
        return Timeline.moment(joining: date, in: allEntries(on: Day(date)))
    }

    /// Saved meals worth a chip on the Log tab's now line: eaten around this time of day in the last
    /// month.
    var usualMeals: [SavedMeal] {
        SavedMealEdits.nowLine(at: Date(), usual: nil, suggestions: mealSuggestions).compactMap { chip in
            guard case .saved(let meal) = chip else { return nil }
            return meal
        }
    }

    /// The meals worth a tap on the Log tab's now line at `now`: what was eaten around then on a
    /// recent day, then the saved meals eaten around then. The recent day's, when it is one of the
    /// saved meals, is offered once, by that name. For today whichever day the Log tab is on, since
    /// only today's now line shows them; the model takes them once a visit (`nowLineMeals`).
    func workOutNowLineMeals(now: Date) -> [NowLineMeal] {
        SavedMealEdits.nowLine(at: now, usual: usualMoment(at: now), suggestions: mealSuggestions)
    }

    /// A meal chip's tap: the meal logged now, with the toast's Undo. The chip stays for the visit,
    /// as a food chip does, so another tap logs it again.
    func log(_ chip: NowLineMeal) {
        switch chip {
        case .sameAs(let moment): logAgain(moment)
        case .saved(let meal): log(meal)
        }
    }

    func saveState(of entries: [FoodEntry]) -> MealSaveState { SavedMealEdits.state(of: entries, in: savedMeals) }

    /// Saves foods eaten together as a meal; a blank name takes the suggested one. Returns it as
    /// stored (stamped, its times to the millisecond).
    @discardableResult
    func saveMeal(named name: String, from entries: [FoodEntry]) -> SavedMeal {
        let meal = SavedMealEdits.made(named: name, from: entries)
        save(meal, message: "Saved \(meal.name) · \(meal.foods.count) foods")
        return savedMeal(meal.id) ?? meal
    }

    /// The meal's foods as they were just eaten, under the same name.
    func update(_ meal: SavedMeal, from entries: [FoodEntry]) {
        save(SavedMealEdits.updated(meal, from: entries), message: "Updated \(meal.name)")
    }

    func rename(_ meal: SavedMeal, to name: String) { apply(SavedMealEdits.renamed(meal, to: name)) }

    /// One food of a meal changed (its amount), or taken out for good. The last food out deletes the
    /// meal, and its Undo brings the meal back as it was.
    func replace(food id: UUID, in meal: SavedMeal, with food: FoodEntry?) { apply(SavedMealEdits.replacing(food: id, in: meal, with: food)) }

    private func apply(_ change: SavedMealEdits.Change) {
        switch change {
        case .save(let meal): save(meal)
        case .delete(let meal): delete(meal: meal)
        case .nothing: break
        }
    }

    /// Saves a meal, stamped later than the copy it edits (see `save(settings:)`).
    func save(_ meal: SavedMeal, message: String? = nil) {
        store.save(SavedMealEdits.stamped(meal, at: Date()))
        reload()
        if let message { toast = Toast(message: message) }
    }

    func delete(meal: SavedMeal) {
        store.delete(SavedMeal.self, id: meal.id)
        reload()
        toast = Toast(message: "Deleted \(meal.name)", deletedMeal: meal)
    }

    /// A saved meal eaten at the logger's time (or `date`), leaving out the foods in `skipping`.
    func log(_ meal: SavedMeal, skipping: Set<UUID> = [], at date: Date? = nil) {
        let entries = meal.entries(at: date ?? logDate(), skipping: skipping)
        log(entries, message: skipping.isEmpty ? "Logged \(meal.name)" : "Logged \(meal.name), \(entries.count) of \(meal.foods.count)")
    }
}
