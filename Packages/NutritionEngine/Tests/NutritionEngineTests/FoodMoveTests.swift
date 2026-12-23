import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// Where foods picked out on the Log tab go: moved under their own ids or copied as new entries, to a
/// time or to one or more days.
@Suite("Moving and copying food")
struct FoodMoveTests {
    let monday = Day(year: 2026, month: 3, day: 2)

    /// Soup at noon with bread ten minutes on.
    func lunch(in zone: TestZone) -> [FoodEntry] { [zone.food("Soup", zone.at(monday, 12)), zone.food("Bread", zone.at(monday, 12, 10))] }

    @Test(arguments: TestZone.both) func toAnHourKeepsTheGaps(in zone: TestZone) {
        let lunch = lunch(in: zone)
        let six = zone.at(monday.adding(days: 1), 18)
        let move = FoodMove(lunch, .move, to: .starting(six), calendar: zone.calendar)
        #expect(move.moved.map(\.date) == [six, six.addingTimeInterval(600)])
        #expect(move.moved.map(\.id) == lunch.map(\.id))
        #expect(move.copies.isEmpty)
    }

    @Test(arguments: TestZone.both) func aMoveToThreeDaysMovesToTheFirstAndCopiesToTheRest(in zone: TestZone) {
        let lunch = lunch(in: zone)
        let days = [1, 2, 3].map { monday.adding(days: $0) }
        let move = FoodMove(lunch, .move, on: days, calendar: zone.calendar)
        #expect(move.moved.map(\.id) == lunch.map(\.id))
        #expect(move.moved.map(\.date) == [zone.at(days[0], 12), zone.at(days[0], 12, 10)])
        #expect(move.copies.map(\.date) == [zone.at(days[1], 12), zone.at(days[1], 12, 10), zone.at(days[2], 12), zone.at(days[2], 12, 10)])
        #expect(move.copies.map(\.day) == [days[1], days[1], days[2], days[2]])
        #expect(move.copies.map(\.name) == ["Soup", "Bread", "Soup", "Bread"])
        #expect(Set(move.copies.map(\.id)).isDisjoint(with: lunch.map(\.id)))
        #expect(move.copies.allSatisfy { $0.source == .copied })
    }

    @Test(arguments: TestZone.both) func aCopyMovesNothing(in zone: TestZone) {
        let lunch = lunch(in: zone)
        let tuesday = monday.adding(days: 1)
        let one = FoodMove(lunch, .copy, to: .sameTimes(on: tuesday), calendar: zone.calendar)
        #expect(one.moved.isEmpty)
        #expect(one.copies.map(\.date) == [zone.at(tuesday, 12), zone.at(tuesday, 12, 10)])
        #expect(one.copies.map(\.day) == [tuesday, tuesday])
        let two = FoodMove(lunch, .copy, on: [tuesday, tuesday.adding(days: 1)], calendar: zone.calendar)
        #expect(two.moved.isEmpty)
        #expect(two.copies.map(\.day) == [1, 1, 2, 2].map { monday.adding(days: $0) })
        #expect(Set(two.copies.map(\.id)).count == 4)
    }

    /// Late and early enough to be another day in the time zone of a device elsewhere.
    @Test(arguments: TestZone.both) func aCopyIsOnTheCalendarsDay(in zone: TestZone) {
        let friday = monday.adding(days: 4)
        let foods = [zone.food("Toast", zone.at(monday, 0, 30)), zone.food("Tea", zone.at(monday, 23, 30))]
        #expect(FoodMove(foods, .copy, to: .sameTimes(on: friday), calendar: zone.calendar).copies.map(\.day) == [friday, friday])
        #expect(FoodMove(foods, .move, on: [monday, friday], calendar: zone.calendar).copies.map(\.day) == [friday, friday])
    }

    @Test(arguments: TestZone.both) func daysOutOfOrderAreSorted(in zone: TestZone) {
        let days = [3, 1, 2].map { monday.adding(days: $0) }
        let move = FoodMove([zone.food("Soup", zone.at(monday, 12))], .move, on: days, calendar: zone.calendar)
        #expect(move.moved.map(\.date) == [zone.at(monday.adding(days: 1), 12)])
        #expect(move.copies.map(\.day) == [2, 3].map { monday.adding(days: $0) })
    }

    @Test(arguments: TestZone.both) func noFoodsOrNoDaysGoNowhere(in zone: TestZone) {
        #expect(
            FoodMove(lunch(in: zone), .move, on: [], calendar: zone.calendar)
                == FoodMove([], .copy, to: .now(zone.at(monday, 9)), calendar: zone.calendar))
        #expect(FoodMove([], .move, on: [monday], calendar: zone.calendar).moved.isEmpty)
    }
}
