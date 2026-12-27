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
        #expect(NextSessionDay.changes(day: nil, weekStart: nil, from: Self.monday) == [Self.monday])
        #expect(NextSessionDay.weekStands(nil, on: Self.monday.adding(days: 400)))
    }

    @Test func aWeeksCountStandsUntilTheNextMonday() {
        let stands = Self.days.map { NextSessionDay.weekStands(Self.monday, on: $0) }
        #expect(stands == Array(repeating: true, count: 7) + Array(repeating: false, count: 14))
    }

    /// The last of the changes at or before a day has to read as the day itself does, for every session's day and every day it can be
    /// written on: each week's own, a session that's gone by, and one after the count has started again.
    @Test func everyDayForThreeWeeks() throws {
        for written in 0..<14 {
            let from = Self.days[written]
            for session in [nil] + (-2...8).map({ from.adding(days: $0) }) {
                for weekStart in [nil, from.startOfWeek, from.startOfWeek.adding(days: -7)] {
                    let changes = NextSessionDay.changes(day: session, weekStart: weekStart, from: from)
                    for day in Self.days where day >= from {
                        let reading = try #require(changes.last { $0 <= day })
                        #expect(kind(session, on: reading) == kind(session, on: day))
                        #expect(NextSessionDay.weekStands(weekStart, on: reading) == NextSessionDay.weekStands(weekStart, on: day))
                    }
                }
            }
        }
    }

    private func kind(_ session: Day?, on day: Day) -> NextSessionDay { NextSessionDay(session, on: day) }

    @Test func changesAreInOrderAndNeverMoreThanFive() {
        let monday = Self.monday
        func offsets(_ session: Int?, from: Int = 0, week: Int? = 0) -> [Int] {
            NextSessionDay.changes(day: session.map(monday.adding(days:)), weekStart: week.map(monday.adding(days:)), from: monday.adding(days: from))
                .map { monday.days(until: $0) }
        }
        // Four at most: today, its day, the day after, and the next week's first, which comes among them where it falls.
        #expect(offsets(2) == [0, 2, 3, 7])
        #expect(offsets(9) == [0, 7, 9, 10])
        // Two of them on one day are one.
        #expect(offsets(0) == [0, 1, 7])
        #expect(offsets(6) == [0, 6, 7])
        #expect(offsets(7) == [0, 7, 8])
        // What has already been is no change to come.
        #expect(offsets(1, from: 4) == [4, 7])
        #expect(offsets(4, from: 5, week: -7) == [5])
        #expect(offsets(nil) == [0, 7])
    }
}
