import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// What the logger offers for a time picked, or on a day being caught up, rather than for the clock.
@Suite("Suggestions for a time")
struct TimedSuggestionsTests {
    static let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/New_York")!
        return c
    }()
    let calendar = Self.calendar
    let today = Day(year: 2026, month: 3, day: 26)
    var now: Date { at(today, 21) }

    func at(_ day: Day, _ hour: Int, _ minute: Int = 0) -> Date { day.at(hour: hour, minute: minute, calendar: calendar) }

    func food(_ name: String, _ date: Date, kcal: Double = 300) -> FoodEntry {
        FoodEntry(
            date: date, day: Day(date, calendar: calendar), name: name, foodID: "usda:\(name)", amountLabel: "1 serving",
            nutrients: Nutrients(kcal: kcal, protein: kcal / 20, carbs: kcal / 8, fat: kcal / 30), source: .search, updatedAt: date)
    }

    /// Oats and coffee at 8, soup and bread at 1, for a week to the day before yesterday.
    var week: [FoodEntry] {
        (2...8).flatMap { back in
            let day = today.adding(days: -back)
            return [
                food("Oats", at(day, 8)), food("Coffee", at(day, 8, 2), kcal: 5), food("Soup", at(day, 13)), food("Bread", at(day, 13, 5)),
            ]
        }
    }

    func meals(from entries: [FoodEntry]) -> [SavedMeal] {
        [
            SavedMeal(name: "Breakfast", from: Array(entries[0...1]), updatedAt: at(today, 7)),
            SavedMeal(name: "Lunch", from: Array(entries[2...3]), updatedAt: at(today, 7)),
        ]
    }

    func suggestions(at time: Date, eaten: [FoodEntry], asLogged: [FoodEntry]) -> TimedSuggestions {
        TimedSuggestions(at: time, now: now, today: today, entries: eaten, asLogged: asLogged, meals: meals(from: week), calendar: calendar)
    }

    @Test func theyFollowTheTimeNotTheClock() {
        let yesterday = today.adding(days: -1)
        let lunch = suggestions(at: at(yesterday, 13), eaten: week, asLogged: week)
        #expect(lunch.time == at(yesterday, 13))
        #expect(Set(lunch.logAgain.prefix(2).map(\.template.name)) == ["Soup", "Bread"])
        #expect(lunch.meals.map(\.meal.name) == ["Lunch", "Breakfast"])
        #expect(lunch.meals.filter(\.usualNow).map(\.meal.name) == ["Lunch"])
        #expect(lunch.usual?.entries.map(\.name) == ["Soup", "Bread"])

        let morning = suggestions(at: at(yesterday, 8), eaten: week, asLogged: week)
        #expect(Set(morning.logAgain.prefix(2).map(\.template.name)) == ["Oats", "Coffee"])
        #expect(morning.usual?.entries.map(\.name) == ["Oats", "Coffee"])
    }

    /// Tomorrow's breakfast is planned: it isn't offered for then, and isn't what's offered for the day after.
    @Test func whatsPlannedThenIsntOfferedAgain() {
        let tomorrow = today.adding(days: 1)
        let planned = [food("Oats", at(tomorrow, 8)), food("Coffee", at(tomorrow, 8, 2), kcal: 5)]
        let then = suggestions(at: at(tomorrow, 8), eaten: week, asLogged: week + planned)
        #expect(then.usual == nil)
        #expect(then.meals.allSatisfy { !$0.usualNow })
        #expect(then.logAgain.first?.timesLogged == 7, "food for later isn't a habit")

        let after = suggestions(at: at(tomorrow.adding(days: 1), 8), eaten: week, asLogged: week + planned)
        #expect(after.usual.map { Day($0.start, calendar: calendar) } == today.adding(days: -2))
        #expect(after.meals.first { $0.meal.name == "Breakfast" }?.usualNow == true)
    }

    /// The meal just before midnight is still just eaten at a quarter past, on the next day's page.
    @Test func theDaysBesideItCountToo() {
        let yesterday = today.adding(days: -1)
        let late = [food("Oats", at(yesterday, 23, 30)), food("Coffee", at(yesterday, 23, 32), kcal: 5)]
        let usual = (2...4).flatMap { back in
            [food("Oats", at(today.adding(days: -back), 0, 15)), food("Coffee", at(today.adding(days: -back), 0, 17), kcal: 5)]
        }
        let fresh = suggestions(at: at(today, 0, 15), eaten: usual, asLogged: usual)
        #expect(fresh.meals.first?.usualNow == true)
        let eaten = suggestions(at: at(today, 0, 15), eaten: usual + late, asLogged: usual + late)
        #expect(eaten.meals.first?.usualNow == false)
    }

    /// A food corrected since says what a tap would log.
    @Test func theTemplatesAreTheEntriesGiven() {
        let corrected = week.map { entry in
            var entry = entry
            if entry.name == "Soup" { entry.nutrients.kcal = 450 }
            return entry
        }
        let lunch = suggestions(at: at(today, 13), eaten: corrected, asLogged: week)
        #expect(lunch.logAgain.first { $0.template.name == "Soup" }?.template.nutrients.kcal == 450)
        #expect(lunch.usual?.entries.first?.nutrients.kcal == 450)
    }
}
