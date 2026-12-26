import FoodLogging
import Foundation
import HealthBridge
import NutritionEngine
import SystemCore
import SystemStore

extension AppModel {
    var tracksDrinks: Bool { settings.drinks }

    /// Imperial people drink in fluid ounces.
    var fluidOunces: Bool { units.weight == .lb }

    func addWater(ml: Double) {
        guard selectedDay <= today else { return }
        let log = WaterLog(date: drinkDate(), ml: ml)
        store.save(log)
        reload()
        toast = Toast(message: "Water · \(Format.volume(ml, ounces: fluidOunces))", undoWater: [log.id])
        if savesToHealth { Task { await HealthBridge.shared.saveFoods([Self.healthFood(log)]) } }
    }

    func delete(water ids: [UUID]) {
        for id in ids { store.delete(WaterLog.self, id: id) }
        reload()
        removeFromHealth(foods: ids)
    }

    /// Now, or this time of day on a day being caught up. The logger's picked time isn't used:
    /// a drink tapped on Today is drunk now.
    private func drinkDate() -> Date {
        let now = Date()
        guard selectedDay != today else { return now }
        return selectedDay.at(sameTimeAs: now)
    }

    /// One tap on a standard drink: logged as food, so its calories and caffeine count.
    func log(_ drink: QuickDrink) {
        guard let food = food(id: drink.foodID) else { return }
        log([drink.entry(for: food, at: drinkDate(), calendar: .current)])
    }

    /// The person's own drinks, most logged first: one tap logs the same again.
    var usualDrinks: [FoodEntry] { UsualDrinks.of(entries, now: Date()) }

    func logAgain(drink entry: FoodEntry) {
        log([LogAgain.copy(entry, to: drinkDate(), source: .drink)])
    }

    // MARK: Caffeine

    /// Starts a cut-back from the week's average to a goal, a step a week.
    func startCutBack(from: Double, goal: Double) {
        let today = today
        updateSettings { $0 = $0.startingCutBack(from: from, goal: goal, today: today) }
    }

    /// Stops a cut-back; a goal that's been reached stays as the daily limit.
    func endCutBack() {
        let today = today
        updateSettings { $0 = $0.endingCutBack(today: today) }
    }

    func setTracksDrinks(_ on: Bool) {
        updateSettings { $0.tracksDrinks = on }
        // Water is a new kind of sample for Health to allow.
        if on { Task { await askHealth() } }
    }
}

extension Format {
    /// "1.2 L", "350 ml", "40 fl oz".
    static func volume(_ ml: Double, ounces: Bool) -> String {
        let volume = Volume(ml: ml, ounces: ounces)
        return "\(number(volume)) \(volume.unit.rawValue)"
    }

    /// "1.2", "350", "40": a volume without its unit.
    static func number(_ volume: Volume) -> String {
        volume.digits == 0 ? "\(Int(volume.value))" : number(volume.value, digits: volume.digits)
    }

    /// "245 mg".
    static func mg(_ value: Double) -> String { "\(Int(value.rounded())) mg" }
}
