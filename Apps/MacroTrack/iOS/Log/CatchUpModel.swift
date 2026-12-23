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
    func catchUp(_ usual: UsualMeal) {
        let copies = LogAgain.copy(usual.latest, to: usual.time)
        log(copies, message: copies.count == 1 ? nil : "Logged \(name(of: usual.latest))")
    }

    /// Every usual time still to catch up, at once and with one Undo: a typical day.
    func catchUpAll() {
        let missing = catchUp
        guard missing.count > 1 else {
            if let only = missing.first { catchUp(only) }
            return
        }
        log(missing.flatMap { LogAgain.copy($0.latest, to: $0.time) }, message: "Logged \(missing.count) meals")
    }
}
