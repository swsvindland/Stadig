import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// What catching up a day logs, at which times, and how it's said.
@Suite("Catching up a day")
struct CatchUpTests {
    let zone = TestZone.newYork
    let today = Day(year: 2026, month: 3, day: 26)
    var yesterday: Day { today.adding(days: -1) }

    /// Oats and coffee at 8 and soup at 1, for a week to the day before yesterday.
    var week: [FoodEntry] {
        (2...8).flatMap { back in
            let day = today.adding(days: -back)
            return [zone.food("Oats", zone.at(day, 8)), zone.food("Coffee", zone.at(day, 8, 2), kcal: 5), zone.food("Soup", zone.at(day, 13))]
        }
    }

    func missing() -> [UsualMeal] {
        UsualMeals.missing(
            UsualMeals.on(yesterday, entries: week, today: today, calendar: zone.calendar), on: yesterday, today: today, state: nil)
    }

    @Test func aMealIsSaidByItsNameAndAFoodByItsOwn() throws {
        let missing = missing()
        try #require(missing.count == 2)
        let breakfast = try #require(CatchUp([missing[0]], savedMeals: []))
        #expect(breakfast.said == .meal("Oats and coffee"))
        #expect(breakfast.entries.map(\.name) == ["Oats", "Coffee"])
        #expect(breakfast.entries.map(\.date) == [zone.at(yesterday, 8), zone.at(yesterday, 8).addingTimeInterval(1)])
        #expect(Set(breakfast.entries.map(\.id)).isDisjoint(with: week.map(\.id)))

        let saved = SavedMeal(name: "Weekday breakfast", from: Array(week[0...1]), updatedAt: zone.at(today, 7))
        #expect(CatchUp([missing[0]], savedMeals: [saved])?.said == .meal("Weekday breakfast"))
        #expect(CatchUp([missing[1]], savedMeals: [saved])?.said == .food)
        #expect(CatchUp([missing[1]], savedMeals: [])?.entries.map(\.date) == [zone.at(yesterday, 13)])
    }

    @Test func severalAreCounted() throws {
        let all = try #require(CatchUp(missing(), savedMeals: []))
        #expect(all.said == .meals(2))
        #expect(all.entries.map(\.name) == ["Oats", "Coffee", "Soup"])
        #expect(CatchUp([], savedMeals: []) == nil)
    }

    @Test func allOfItIsOfferedWhenThereIsMoreThanOne() {
        let missing = missing()
        #expect(CatchUp.offersAll(missing))
        #expect(!CatchUp.offersAll(Array(missing.prefix(1))))
        #expect(!CatchUp.offersAll([]))
    }
}
