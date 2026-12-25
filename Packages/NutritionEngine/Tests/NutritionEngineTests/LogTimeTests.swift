import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// The time food is logged at, how it's said, and which day a time picked on the wheel means.
@Suite("The time food is logged at")
struct LogTimeTests {
    let today = Day(year: 2026, month: 3, day: 26)
    var yesterday: Day { today.adding(days: -1) }

    func label(_ picked: Date?, on day: Day? = nil, now: Date, in zone: TestZone) -> LogTime.Label {
        LogTime.label(picked: picked, day: day ?? today, today: today, now: now, calendar: zone.calendar)
    }

    @Test(arguments: TestZone.both) func nothingPickedIsNowOrThatTimeOfAnotherDay(in zone: TestZone) {
        let now = zone.at(today, 21, 15).addingTimeInterval(20)
        #expect(LogTime.date(picked: nil, day: today, today: today, now: now, calendar: zone.calendar) == now)
        let there = zone.at(yesterday, 21, 15).addingTimeInterval(20)
        #expect(LogTime.date(picked: nil, day: yesterday, today: today, now: now, calendar: zone.calendar) == there)
        #expect(label(nil, now: now, in: zone) == .now)
        #expect(label(nil, on: yesterday, now: now, in: zone) == .onDay(yesterday, at: there))
        // Early enough to be the day before in the time zone of a device elsewhere.
        let early = LogTime.date(picked: nil, day: yesterday, today: today, now: zone.at(today, 8), calendar: zone.calendar)
        #expect(early == zone.at(yesterday, 8))
        // A time picked wins on any day.
        #expect(LogTime.date(picked: zone.at(yesterday, 8), day: yesterday, today: today, now: now, calendar: zone.calendar) == zone.at(yesterday, 8))
        #expect(label(zone.at(yesterday, 8), on: yesterday, now: now, in: zone) == .onDay(yesterday, at: zone.at(yesterday, 8)))
    }

    @Test(arguments: TestZone.both) func aTimeOnTheWheelIsThatDaysToTheMinute(in zone: TestZone) {
        let wheel = zone.at(today, 13, 45).addingTimeInterval(33)
        #expect(LogTime.onDay(yesterday, at: wheel, calendar: zone.calendar) == zone.at(yesterday, 13, 45))
    }

    @Test(arguments: TestZone.both) func lateLastNightPickedAfterMidnightIsYesterday(in zone: TestZone) {
        #expect(LogTime.nearest(zone.at(today, 23, 30), now: zone.at(today, 0, 10), calendar: zone.calendar) == zone.at(yesterday, 23, 30))
        #expect(LogTime.nearest(zone.at(today, 18, 30), now: zone.at(today, 6), calendar: zone.calendar) == zone.at(today, 18, 30), "tonight")
        #expect(
            LogTime.nearest(zone.at(today, 23, 30), now: zone.at(today, 5, 30), calendar: zone.calendar) == zone.at(yesterday, 23, 30),
            "six hours back")
        #expect(LogTime.nearest(zone.at(today, 23, 30), now: zone.at(today, 5, 31), calendar: zone.calendar) == zone.at(today, 23, 30))
        #expect(LogTime.nearest(zone.at(today, 8), now: zone.at(today, 12), calendar: zone.calendar) == zone.at(today, 8), "earlier today")
    }

    @Test(arguments: TestZone.both) func aTimeNearAChipIsThatChip(in zone: TestZone) {
        let now = zone.at(today, 12)
        func ago(_ minutes: Double) -> Date { now.addingTimeInterval(-minutes * 60) }
        #expect(label(ago(31), now: now, in: zone) == .ago(minutes: 30))
        #expect(label(ago(28), now: now, in: zone) == .ago(minutes: 30))
        #expect(label(ago(60), now: now, in: zone) == .ago(minutes: 60))
        #expect(label(ago(122), now: now, in: zone) == .ago(minutes: 120))
        #expect(label(ago(33), now: now, in: zone) == .at(ago(33)))
        #expect(label(ago(40), now: now, in: zone) == .at(ago(40)))
        #expect(label(ago(0), now: now, in: zone) == .at(now), "picked, so it's a time")
        #expect(label(zone.at(today, 19), now: now, in: zone) == .at(zone.at(today, 19)), "for later")
    }

    @Test(arguments: TestZone.both) func lastNightsTimeNamesItsDay(in zone: TestZone) {
        #expect(label(zone.at(yesterday, 23, 30), now: zone.at(today, 8), in: zone) == .onDay(yesterday, at: zone.at(yesterday, 23, 30)))
        // Half an hour ago says enough, though it was yesterday.
        #expect(label(zone.at(yesterday, 23, 40), now: zone.at(today, 0, 10), in: zone) == .ago(minutes: 30))
    }

    /// Food logged in another time zone can put the next day's hours on a page: the page is the day named.
    @Test(arguments: TestZone.both) func anotherDaysPageNamesItself(in zone: TestZone) {
        let page = today.adding(days: -3)
        let time = zone.at(page.adding(days: 1), 2)
        #expect(label(time, on: page, now: zone.at(today, 8), in: zone) == .onDay(page, at: time))
    }

    /// Two o'clock is three that night: on 8 March 2026 in New York, and on 4 October in Sydney.
    @Test(arguments: [(TestZone.newYork, Day(year: 2026, month: 3, day: 8)), (TestZone("Australia/Sydney"), Day(year: 2026, month: 10, day: 4))])
    func theNightTheClocksGoForward(in zone: TestZone, on spring: Day) {
        let night = LogTime.nearest(zone.at(spring, 23, 30), now: zone.at(spring, 0, 10), calendar: zone.calendar)
        #expect(night == zone.at(spring.adding(days: -1), 23, 30), "23 hours before, not 24")
        // Half past two doesn't happen that night: half past three does.
        let skipped = LogTime.date(picked: nil, day: spring, today: today, now: zone.at(today, 2, 30), calendar: zone.calendar)
        #expect(skipped == zone.at(spring, 3, 30))
        #expect(LogTime.onDay(spring, at: zone.at(today, 2, 30), calendar: zone.calendar) == zone.at(spring, 3, 30))
    }

    /// One o'clock comes twice that night, so from 0:59 to 3:00 is three hours, not two.
    @Test func theNightTheClocksGoBack() {
        let zone = TestZone.newYork
        let autumn = Day(year: 2026, month: 11, day: 1)
        let picked = zone.at(autumn, 0, 59)
        let label = LogTime.label(picked: picked, day: autumn, today: autumn, now: zone.at(autumn, 3), calendar: zone.calendar)
        #expect(label == .at(picked))
        let night = LogTime.nearest(zone.at(autumn, 23, 30), now: zone.at(autumn, 0, 10), calendar: zone.calendar)
        #expect(night == zone.at(autumn.adding(days: -1), 23, 30))
    }

    @Test(arguments: TestZone.both) func aMealsFoodsAreASecondApartOnTheDayItStartsOn(in zone: TestZone) {
        func apart(_ count: Int, _ start: Date) -> [TimeInterval] {
            LogTime.apart(count, from: start, calendar: zone.calendar).map { $0.timeIntervalSince(start) }
        }
        #expect(apart(3, zone.at(today, 12, 30)) == [0, 1, 2])
        #expect(apart(0, zone.at(today, 12, 30)).isEmpty)
        // Two fit in a day's last two seconds, and a fifth of a second is no reason to move one.
        let late = zone.at(yesterday, 23, 59).addingTimeInterval(58)
        #expect(apart(2, late) == [0, 1])
        #expect(apart(1, late.addingTimeInterval(1.8)) == [0])
        // With more, the meal ends as the day does.
        #expect(apart(3, late) == [-1, 0, 1])
        #expect(apart(5, late) == [-3, -2, -1, 0, 1])
    }

    /// Both ways of logging a meal again go by it, in the calendar they're given.
    @Test func aMealLoggedAsADayEndsIsAllOnThatDay() {
        for zone in TestZone.both {
            let late = zone.at(yesterday, 23, 59).addingTimeInterval(58)
            let foods = ["Oats", "Milk", "Banana", "Coffee"].map { zone.food($0, zone.at(today, 8)) }
            let copies = LogAgain.copy(Moment(entries: foods), to: late, calendar: zone.calendar)
            let meal = SavedMeal(name: "Breakfast", foods: foods).entries(at: late, skipping: [foods[1].id], calendar: zone.calendar)
            let usual = UsualMeal(time: late, days: 3, latest: Moment(entries: foods), logged: false)
            let caughtUp = CatchUp([usual], savedMeals: [], calendar: zone.calendar)?.entries ?? []
            #expect(copies.map(\.name) == foods.map(\.name) && meal.map(\.name) == ["Oats", "Banana", "Coffee"])
            #expect(copies.map { $0.date.timeIntervalSince(late) } == [-2, -1, 0, 1])
            #expect(meal.map { $0.date.timeIntervalSince(late) } == [-1, 0, 1])
            #expect(caughtUp.map(\.date) == copies.map(\.date))
            #expect(copies.allSatisfy { Day($0.date, calendar: zone.calendar) == yesterday })
            // The day each is filed under is that one too, in whichever zone this runs: elsewhere it's another as the day ends or as it starts.
            let early = zone.at(yesterday, 0, 30)
            let atHalfPast =
                LogAgain.copy(Moment(entries: foods), to: early, calendar: zone.calendar)
                + SavedMeal(name: "Breakfast", foods: foods).entries(at: early, calendar: zone.calendar)
            #expect((copies + meal + caughtUp + atHalfPast).allSatisfy { $0.day == yesterday })
        }
    }
}
