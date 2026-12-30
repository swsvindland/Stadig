import Foundation
import NutritionEngine
import SystemCore

@testable import MacroCore

// What shows outside the window and which reminders there are, for `MacroContractTests`' golden files.

extension MacroOutside {
    /// Seven on a Monday morning, with doses at three times of it and one on Tuesday, a fast of 36 hours in its 14th, dinner logged for later,
    /// and a coach's targets: `macro-outside.json`, and Kotlin's fixture too. As the app itself says it.
    static func contractMorning() throws -> MacroOutside {
        let fishOil = supplement(1, "Fish oil", "softgel", [dose(11, .morning, 2, [.monday]), dose(12, .evening, 1, [.monday])])
        let vitaminD = supplement(2, "Vitamin D 2.5", "tablet", [dose(21, .midday, 0.5, [.monday]), dose(22, .morning, 0.5, [.tuesday])])
        let dinner = FoodEntry(
            id: contractID(30), date: date(HandLog.at(19)), day: HandTrackers.today, name: "Dinner", amountLabel: "1 serving",
            nutrients: Nutrients(kcal: 1_050, protein: 45, carbs: 105, fat: 15), source: .search, updatedAt: date(HandLog.at(6)))
        let app = try HandTrackers.app(
            [fishOil, vitaminD], entries: [HandLog.food("Dinner", 700, at: HandLog.at(17, daysAgo: 1)), dinner],
            fasts: [Fast(id: contractID(40), start: date(HandLog.at(17, daysAgo: 1)), goalHours: 36, updatedAt: date(HandLog.at(17, daysAgo: 1)))]
        ) { $0.supplementReminders = true }
        try app.database.save([HandPlan.own(-6, plan: nil)])
        var outside = try HandOutside.page(app, at: HandLog.at(7))
        outside.revision = 3
        return outside
    }

    private static func date(_ millis: Int64) -> Date { MacroCoreSuites.MacroAppTests.date(millis) }

    private static func dose(_ number: Int, _ time: DoseTime, _ count: Double, _ days: [Weekday]) -> Dose {
        Dose(id: contractID(number), time: time, count: count, days: .weekdays(days))
    }

    private static func supplement(_ number: Int, _ name: String, _ unit: String, _ doses: [Dose]) -> Supplement {
        var made = HandTrackers.supplement(name, doses, unit: unit)
        made.id = contractID(number)
        return made
    }
}

extension MacroFastReading {
    /// The last of a fast with no meal before it to count from after, so that a file names every field: `macro-fast-reading-last.json`, and
    /// Kotlin's fixture too.
    static let contractLast = MacroFastReading(
        fromMillis: HandLog.at(17), untilMillis: HandLog.at(41), kind: "fasting", countsFromMillis: HandLog.at(17, daysAgo: 1),
        towardMillis: HandLog.at(29), goalHours: 36, phase: "Ketosis", symbol: "bolt.heart")
}

extension MacroReminderSettings {
    /// Reminded of doses at two times of day and not of fasts: `macro-reminder-settings.json`, and Kotlin's fixture too.
    static let contractDoses = MacroReminderSettings(
        revision: 3, on: true,
        times: [
            MacroReminderTime(time: "morning", label: "Morning", symbol: "sunrise", minutes: 480),
            MacroReminderTime(time: "bedtime", label: "Bedtime", symbol: "moon.zzz", minutes: 1_410),
        ], fastAlerts: false, tracksMealTiming: true)
}

/// What Settings asks for of the reminders: `macro-reminder-requests.json`, and Kotlin's fixture too.
struct MacroReminderRequests: Codable, Equatable {
    var doses: MacroReminderChange
    var fast: MacroReminderChange
    var time: MacroReminderChange

    static let contractEach = MacroReminderRequests(
        doses: MacroReminderChange(action: contractAction, kind: "reminders", on: true),
        fast: MacroReminderChange(action: contractAction, kind: "fastAlerts", on: false),
        time: MacroReminderChange(action: contractAction, kind: "doseTime", time: "bedtime", minutes: 1_410))
}
