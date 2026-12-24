import Foundation
import NutritionEngine
import SystemCore

extension AppModel {
    /// Log Again in the logger, for the time it logs at.
    var loggerLogAgain: [LogAgainItem] { timedSuggestions?.logAgain ?? logAgain }

    /// Saved meals in the logger, best first for the time it logs at.
    var loggerMeals: [MealSuggestion] { timedSuggestions?.meals ?? mealSuggestions }

    /// "Same as yesterday" in the logger, for the time it logs at.
    var loggerUsual: Moment? {
        guard let timedSuggestions else { return usualNow }
        return timedSuggestions.usual
    }

    /// The selected past day's usual times with nothing logged near them yet, each a tap from what
    /// was last eaten then. None once the day is marked complete or fasted: it's been caught up.
    var catchUp: [UsualMeal] { UsualMeals.missing(usualTimes, on: selectedDay, today: today, state: state(of: selectedDay)) }

    /// Usual times to pick in the logger: all of another day's, and today's up to now.
    func usualLogTimes(now: Date = Date()) -> [Date] { UsualMeals.times(usualTimes, on: selectedDay, today: today, now: now) }

    /// A meal by name: its own when it's a saved one, else its foods'.
    func name(of moment: Moment) -> String { SavedMeals.name(of: moment, in: savedMeals) }

    /// What was last eaten at a usual time, logged at that time on the day being caught up.
    func catchUp(_ usual: UsualMeal) { log(CatchUp([usual], savedMeals: savedMeals)) }

    /// Every usual time still to catch up, at once and with one Undo: a typical day.
    func catchUpAll() { log(CatchUp(catchUp, savedMeals: savedMeals)) }

    private func log(_ caughtUp: CatchUp?) {
        guard let caughtUp else { return }
        let message: String? =
            switch caughtUp.said {
            case .food: nil
            case .meal(let name): "Logged \(name)"
            case .meals(let count): "Logged \(count) meals"
            }
        log(caughtUp.entries, message: message)
    }
}
