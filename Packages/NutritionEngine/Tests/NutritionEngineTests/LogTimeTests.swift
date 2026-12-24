import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// The time food is logged at, how it's said, and which day a time picked on the wheel means.
@Suite("The time food is logged at")
struct LogTimeTests {
    static let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/New_York")!
        return c
    }()
    let calendar = Self.calendar
    let today = Day(year: 2026, month: 3, day: 26)
    var yesterday: Day { today.adding(days: -1) }

    func at(_ day: Day, _ hour: Int, _ minute: Int = 0) -> Date { day.at(hour: hour, minute: minute, calendar: calendar) }

    func label(_ picked: Date?, on day: Day? = nil, now: Date) -> LogTime.Label {
        LogTime.label(picked: picked, day: day ?? today, today: today, now: now, calendar: calendar)
    }

    @Test func nothingPickedIsNowOrThatTimeOfAnotherDay() {
        let now = at(today, 21, 15).addingTimeInterval(20)
        #expect(LogTime.date(picked: nil, day: today, today: today, now: now, calendar: calendar) == now)
        let there = at(yesterday, 21, 15).addingTimeInterval(20)
        #expect(LogTime.date(picked: nil, day: yesterday, today: today, now: now, calendar: calendar) == there)
        #expect(label(nil, now: now) == .now)
        #expect(label(nil, on: yesterday, now: now) == .onDay(there))
        // A time picked wins on any day.
        #expect(LogTime.date(picked: at(yesterday, 8), day: yesterday, today: today, now: now, calendar: calendar) == at(yesterday, 8))
        #expect(label(at(yesterday, 8), on: yesterday, now: now) == .onDay(at(yesterday, 8)))
    }

    @Test func aTimeOnTheWheelIsThatDaysToTheMinute() {
        let wheel = at(today, 13, 45).addingTimeInterval(33)
        #expect(LogTime.onDay(yesterday, at: wheel, calendar: calendar) == at(yesterday, 13, 45))
    }

    @Test func lateLastNightPickedAfterMidnightIsYesterday() {
        #expect(LogTime.nearest(at(today, 23, 30), now: at(today, 0, 10), calendar: calendar) == at(yesterday, 23, 30))
        #expect(LogTime.nearest(at(today, 18, 30), now: at(today, 6), calendar: calendar) == at(today, 18, 30), "tonight")
        #expect(LogTime.nearest(at(today, 23, 30), now: at(today, 5, 30), calendar: calendar) == at(yesterday, 23, 30), "six hours back")
        #expect(LogTime.nearest(at(today, 23, 30), now: at(today, 5, 31), calendar: calendar) == at(today, 23, 30))
        #expect(LogTime.nearest(at(today, 8), now: at(today, 12), calendar: calendar) == at(today, 8), "earlier today")
    }

    @Test func aTimeNearAChipIsThatChip() {
        let now = at(today, 12)
        func ago(_ minutes: Double) -> Date { now.addingTimeInterval(-minutes * 60) }
        #expect(label(ago(31), now: now) == .ago(minutes: 30))
        #expect(label(ago(28), now: now) == .ago(minutes: 30))
        #expect(label(ago(60), now: now) == .ago(minutes: 60))
        #expect(label(ago(122), now: now) == .ago(minutes: 120))
        #expect(label(ago(33), now: now) == .at(ago(33)))
        #expect(label(ago(40), now: now) == .at(ago(40)))
        #expect(label(ago(0), now: now) == .at(now), "picked, so it's a time")
        #expect(label(at(today, 19), now: now) == .at(at(today, 19)), "for later")
    }

    @Test func lastNightsTimeNamesItsDay() {
        #expect(label(at(yesterday, 23, 30), now: at(today, 8)) == .onDay(at(yesterday, 23, 30)))
        // Half an hour ago says enough, though it was yesterday.
        #expect(label(at(yesterday, 23, 40), now: at(today, 0, 10)) == .ago(minutes: 30))
    }

    @Test func theNightTheClocksChange() {
        // New York goes forward at 2:00 on 8 March 2026 and back at 2:00 on 1 November.
        let spring = Day(year: 2026, month: 3, day: 8)
        let saturday = spring.adding(days: -1)
        #expect(LogTime.nearest(at(spring, 23, 30), now: at(spring, 0, 10), calendar: calendar) == at(saturday, 23, 30), "23 hours before, not 24")
        // Half past two doesn't happen that night: half past three does.
        let skipped = LogTime.date(picked: nil, day: spring, today: today, now: at(today, 2, 30), calendar: calendar)
        #expect(skipped == at(spring, 3, 30))
        #expect(LogTime.onDay(spring, at: at(today, 2, 30), calendar: calendar) == at(spring, 3, 30))
        // One o'clock comes twice that night, so from 0:59 to 3:00 is three hours, not two.
        let autumn = Day(year: 2026, month: 11, day: 1)
        let now = at(autumn, 3)
        let label = LogTime.label(picked: at(autumn, 0, 59), day: autumn, today: autumn, now: now, calendar: calendar)
        #expect(label == .at(at(autumn, 0, 59)))
        #expect(LogTime.nearest(at(autumn, 23, 30), now: at(autumn, 0, 10), calendar: calendar) == at(autumn.adding(days: -1), 23, 30))
    }
}
