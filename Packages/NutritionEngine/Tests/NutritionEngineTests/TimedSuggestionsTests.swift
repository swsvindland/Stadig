import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// What the logger offers for a time picked, or on a day being caught up, rather than for the clock.
@Suite("Suggestions for a time")
struct TimedSuggestionsTests {
    let today = Day(year: 2026, month: 3, day: 26)

    /// Oats and coffee at 8, soup and bread at 1, for a week to the day before yesterday.
    func week(in zone: TestZone) -> [FoodEntry] {
        (2...8).flatMap { back in
            let day = today.adding(days: -back)
            return [
                zone.food("Oats", zone.at(day, 8)), zone.food("Coffee", zone.at(day, 8, 2), kcal: 5), zone.food("Soup", zone.at(day, 13)),
                zone.food("Bread", zone.at(day, 13, 5)),
            ]
        }
    }

    func meals(in zone: TestZone) -> [SavedMeal] {
        let entries = week(in: zone)
        return [
            SavedMeal(name: "Breakfast", from: Array(entries[0...1]), updatedAt: zone.at(today, 7)),
            SavedMeal(name: "Lunch", from: Array(entries[2...3]), updatedAt: zone.at(today, 7)),
        ]
    }

    func suggestions(at time: Date, eaten: [FoodEntry], asLogged: [FoodEntry], in zone: TestZone) -> TimedSuggestions {
        TimedSuggestions(
            at: time, now: zone.at(today, 21), today: today, entries: eaten, asLogged: asLogged, meals: meals(in: zone), calendar: zone.calendar)
    }

    @Test(arguments: TestZone.both) func theyFollowTheTimeNotTheClock(in zone: TestZone) {
        let week = week(in: zone)
        let yesterday = today.adding(days: -1)
        let lunch = suggestions(at: zone.at(yesterday, 13), eaten: week, asLogged: week, in: zone)
        #expect(lunch.time == zone.at(yesterday, 13))
        #expect(Set(lunch.logAgain.prefix(2).map(\.template.name)) == ["Soup", "Bread"])
        #expect(lunch.meals.map(\.meal.name) == ["Lunch", "Breakfast"])
        #expect(lunch.meals.filter(\.usualNow).map(\.meal.name) == ["Lunch"])
        #expect(lunch.usual?.entries.map(\.name) == ["Soup", "Bread"])

        let morning = suggestions(at: zone.at(yesterday, 8), eaten: week, asLogged: week, in: zone)
        #expect(Set(morning.logAgain.prefix(2).map(\.template.name)) == ["Oats", "Coffee"])
        #expect(morning.usual?.entries.map(\.name) == ["Oats", "Coffee"])
    }

    /// Tomorrow's breakfast is planned: it isn't offered for then, and isn't what's offered for the day after.
    @Test(arguments: TestZone.both) func whatsPlannedThenIsntOfferedAgain(in zone: TestZone) {
        let week = week(in: zone)
        let tomorrow = today.adding(days: 1)
        let planned = [zone.food("Oats", zone.at(tomorrow, 8)), zone.food("Coffee", zone.at(tomorrow, 8, 2), kcal: 5)]
        let then = suggestions(at: zone.at(tomorrow, 8), eaten: week, asLogged: week + planned, in: zone)
        #expect(then.usual == nil)
        #expect(then.meals.allSatisfy { !$0.usualNow })
        #expect(then.logAgain.first?.timesLogged == 7, "food for later isn't a habit")

        let after = suggestions(at: zone.at(tomorrow.adding(days: 1), 8), eaten: week, asLogged: week + planned, in: zone)
        #expect(after.usual.map { Day($0.start, calendar: zone.calendar) } == today.adding(days: -2))
        #expect(after.meals.first { $0.meal.name == "Breakfast" }?.usualNow == true)
    }

    /// The meal just before midnight is still just eaten at a quarter past, on the next day's page.
    @Test(arguments: TestZone.both) func theDaysBesideItCountToo(in zone: TestZone) {
        let yesterday = today.adding(days: -1)
        let late = [zone.food("Oats", zone.at(yesterday, 23, 30)), zone.food("Coffee", zone.at(yesterday, 23, 32), kcal: 5)]
        let usual = (2...4).flatMap { back in
            [zone.food("Oats", zone.at(today.adding(days: -back), 0, 15)), zone.food("Coffee", zone.at(today.adding(days: -back), 0, 17), kcal: 5)]
        }
        let fresh = suggestions(at: zone.at(today, 0, 15), eaten: usual, asLogged: usual, in: zone)
        #expect(fresh.meals.first?.usualNow == true)
        let eaten = suggestions(at: zone.at(today, 0, 15), eaten: usual + late, asLogged: usual + late, in: zone)
        #expect(eaten.meals.first?.usualNow == false)
    }

    /// A food corrected since says what a tap would log.
    @Test(arguments: TestZone.both) func theTemplatesAreTheEntriesGiven(in zone: TestZone) {
        let week = week(in: zone)
        let corrected = week.map { entry in
            var entry = entry
            if entry.name == "Soup" { entry.nutrients.kcal = 450 }
            return entry
        }
        let lunch = suggestions(at: zone.at(today, 13), eaten: corrected, asLogged: week, in: zone)
        #expect(lunch.logAgain.first { $0.template.name == "Soup" }?.template.nutrients.kcal == 450)
        #expect(lunch.usual?.entries.first?.nutrients.kcal == 450)
    }
}
