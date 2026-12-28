import FoodDatabase
import FoodLogging
import Foundation
import NutritionEngine

// The person's own foods, the catalog's they starred and the ones whose numbers they corrected. Which food an id is and what a correction
// comes to are FoodLogging's (`OwnFoods`, `FoodEntries`); here is what a change to one of them leaves out of date.

extension MacroApp {
    /// The one place that hears of a change to the person's own foods, their stars or their corrections, whichever it was, and whether this
    /// handle wrote it or found it in the store.
    func ownFoodsChanged(from before: OwnFoods) {
        guard let own = records?.own, own != before else { return }
        search.logChanged()
        // A star changes which foods are listed, and not what any of them comes to.
        guard own.foods != before.foods || own.corrections != before.corrections else { return }
        // What's on offer says the numbers from before, and a tap logs the ones there are now, which nobody has read: it's too late for it.
        // What couldn't be saved can still be tried again as it was.
        nowChips.forget()
        usualOffers.forget()
        tileOffers.forget()
        matchOffers.forget()
        fitsOffers.forget()
        loggerOffers.forget()
        // As from another time of day, so that it's ranked again when it's next asked for.
        analysed?.ranking.at = .distantPast
    }

    // MARK: - The log as suggestions read it

    /// The log that suggestions were made of, and what it was made from.
    struct SuggestedLog {
        var eaten: [FoodEntry]
        var corrections: [String: Food]
        var foods: [FoodEntry]
    }

    /// What's been eaten, as everything that offers it again reads it: the entries of a food the person has corrected since say their
    /// numbers (`OwnFoods.asSuggested`), which are what a tap logs. While nothing's corrected it's the log itself. Years of entries are gone
    /// through for it, so it's kept until the log or a correction changes.
    func suggested(_ records: MacroRecords) -> [FoodEntry] {
        let (eaten, corrections) = (records.foodLog.eaten, records.own.corrections)
        guard !corrections.isEmpty else {
            suggestedLog = nil
            return eaten
        }
        // Two that are one array are equal at once, however long.
        if let made = suggestedLog, made.eaten == eaten, made.corrections == corrections { return made.foods }
        let foods = records.own.asSuggested(eaten)
        suggestedLog = SuggestedLog(eaten: eaten, corrections: corrections, foods: foods)
        return foods
    }
}

extension OwnFoods {
    /// A saved meal with its foods as a tap logs them: at the person's numbers, where they've corrected one since it was saved.
    func asLogged(_ meal: SavedMeal) -> SavedMeal {
        var meal = meal
        meal.foods = asSuggested(meal.foods)
        return meal
    }
}
