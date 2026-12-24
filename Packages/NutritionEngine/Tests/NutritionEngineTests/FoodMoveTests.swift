import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// Where foods picked out on the Log tab go: moved under their own ids or copied as new entries, to a
/// time or to one or more days.
@Suite("Moving and copying food")
struct FoodMoveTests {
    static let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/New_York")!
        return c
    }()
    let calendar = Self.calendar
    let monday = Day(year: 2026, month: 3, day: 2)

    func at(_ day: Day, _ hour: Int, _ minute: Int = 0) -> Date { day.at(hour: hour, minute: minute, calendar: calendar) }

    func food(_ name: String, _ date: Date) -> FoodEntry {
        FoodEntry(
            date: date, day: Day(date, calendar: calendar), name: name, foodID: "usda:\(name)", amountLabel: "1 serving",
            nutrients: Nutrients(kcal: 300, protein: 20, carbs: 30, fat: 10), source: .search, updatedAt: date)
    }

    /// Soup at noon with bread ten minutes on.
    var lunch: [FoodEntry] { [food("Soup", at(monday, 12)), food("Bread", at(monday, 12, 10))] }

    @Test func toAnHourKeepsTheGaps() {
        let lunch = lunch
        let six = at(monday.adding(days: 1), 18)
        let move = FoodMove(lunch, .move, to: .starting(six), calendar: calendar)
        #expect(move.moved.map(\.date) == [six, six.addingTimeInterval(600)])
        #expect(move.moved.map(\.id) == lunch.map(\.id))
        #expect(move.copies.isEmpty)
    }

    @Test func aMoveToThreeDaysMovesToTheFirstAndCopiesToTheRest() {
        let lunch = lunch
        let days = [1, 2, 3].map { monday.adding(days: $0) }
        let move = FoodMove(lunch, .move, on: days, calendar: calendar)
        #expect(move.moved.map(\.id) == lunch.map(\.id))
        #expect(move.moved.map(\.date) == [at(days[0], 12), at(days[0], 12, 10)])
        #expect(move.copies.map(\.date) == [at(days[1], 12), at(days[1], 12, 10), at(days[2], 12), at(days[2], 12, 10)])
        #expect(move.copies.map(\.day) == [days[1], days[1], days[2], days[2]])
        #expect(move.copies.map(\.name) == ["Soup", "Bread", "Soup", "Bread"])
        #expect(Set(move.copies.map(\.id)).isDisjoint(with: lunch.map(\.id)))
        #expect(move.copies.allSatisfy { $0.source == .copied })
    }

    @Test func aCopyMovesNothing() {
        let lunch = lunch
        let tuesday = monday.adding(days: 1)
        let one = FoodMove(lunch, .copy, to: .sameTimes(on: tuesday), calendar: calendar)
        #expect(one.moved.isEmpty)
        #expect(one.copies.map(\.date) == [at(tuesday, 12), at(tuesday, 12, 10)])
        #expect(one.copies.map(\.day) == [tuesday, tuesday])
        let two = FoodMove(lunch, .copy, on: [tuesday, tuesday.adding(days: 1)], calendar: calendar)
        #expect(two.moved.isEmpty)
        #expect(two.copies.map(\.day) == [1, 1, 2, 2].map { monday.adding(days: $0) })
        #expect(Set(two.copies.map(\.id)).count == 4)
    }

    /// Late and early enough to be another day on a device in another time zone.
    @Test func aCopyIsOnTheCalendarsDay() {
        let friday = monday.adding(days: 4)
        let foods = [food("Toast", at(monday, 0, 30)), food("Tea", at(monday, 23, 30))]
        #expect(FoodMove(foods, .copy, to: .sameTimes(on: friday), calendar: calendar).copies.map(\.day) == [friday, friday])
        #expect(FoodMove(foods, .move, on: [monday, friday], calendar: calendar).copies.map(\.day) == [friday, friday])
    }

    @Test func daysOutOfOrderAreSorted() {
        let days = [3, 1, 2].map { monday.adding(days: $0) }
        let move = FoodMove([food("Soup", at(monday, 12))], .move, on: days, calendar: calendar)
        #expect(move.moved.map(\.date) == [at(monday.adding(days: 1), 12)])
        #expect(move.copies.map(\.day) == [2, 3].map { monday.adding(days: $0) })
    }

    @Test func noFoodsOrNoDaysGoNowhere() {
        #expect(FoodMove(lunch, .move, on: [], calendar: calendar) == FoodMove([], .copy, to: .now(at(monday, 9)), calendar: calendar))
        #expect(FoodMove([], .move, on: [monday], calendar: calendar).moved.isEmpty)
    }
}
