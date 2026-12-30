import SystemCore
import Testing

@Suite("The day of the session a widget shows")
struct NextSessionDayTests {
    static let monday = Day(year: 2026, month: 10, day: 19)
    /// The weeks around the end of summer time, on 25 October in Europe and 1 November in America.
    static let days = (0..<21).map { monday.adding(days: $0) }

    @Test func aDayIsAheadThenTodayThenGone() {
        let tuesday = Self.monday.adding(days: 1)
        #expect(NextSessionDay(tuesday, on: Self.monday) == .next(tuesday))
        #expect(NextSessionDay(tuesday, on: tuesday) == .today)
        #expect(NextSessionDay(tuesday, on: tuesday.adding(days: 1)) == .past)
    }

    @Test func anUnknownDayNeverPasses() {
        for day in Self.days { #expect(NextSessionDay(nil, on: day) == .upNext) }
        for day in Self.days { #expect(NextSessionDay(nil, isAway: true, on: day) == .upNext) }
        #expect(NextSessionDay.weekStands(nil, on: Self.monday.adding(days: 400)))
    }

    /// A trip's own day is only ever named on it: where it's still the day before, nobody is told to train on it.
    @Test func aTripsDayIsTodaysOnly() {
        let tuesday = Self.monday.adding(days: 1)
        #expect(NextSessionDay(tuesday, isAway: true, on: Self.monday) == .upNext)
        #expect(NextSessionDay(tuesday, isAway: true, on: tuesday) == .today)
        #expect(NextSessionDay(tuesday, isAway: true, on: tuesday.adding(days: 1)) == .past)
    }

    @Test func aWeeksCountStandsUntilTheNextMonday() {
        let stands = Self.days.map { NextSessionDay.weekStands(Self.monday, on: $0) }
        #expect(stands == Array(repeating: true, count: 7) + Array(repeating: false, count: 14))
    }
}
