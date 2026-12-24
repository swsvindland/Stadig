import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// History as a phone lists it.
@Suite("History's facts")
struct HistoryFactsTests {
    private func calendar(_ zone: String) throws -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: zone))
        return calendar
    }

    private func session(_ start: Date) -> SessionRecord {
        SessionRecord(start: start, end: start.addingTimeInterval(3600), title: "Upper A", exercises: [])
    }

    private func activity(_ start: Date) -> ActivityLog { ActivityLog(type: .bjj, start: start, minutes: 75, intensity: 7) }

    @Test func sessionsAndActivitiesMixNewestFirst() throws {
        let oslo = try calendar("Europe/Oslo")
        func at(_ month: Int, _ day: Int, _ hour: Int) -> Date { Day(year: 2026, month: month, day: day).at(hour: hour, minute: 0, calendar: oslo) }
        let sessions = [session(at(10, 30, 17)), session(at(12, 1, 17)), session(at(12, 15, 17))]
        let activities = [activity(at(12, 15, 19)), activity(at(12, 3, 19)), activity(at(10, 2, 19))]
        let months = HistoryFacts.months(sessions: sessions, activities: activities, calendar: oslo)
        #expect(
            months == [
                HistoryFacts.Month(
                    start: at(12, 1, 0), entries: [.activity(activities[0]), .session(sessions[2]), .activity(activities[1]), .session(sessions[1])]),
                HistoryFacts.Month(start: at(10, 1, 0), entries: [.session(sessions[0]), .activity(activities[2])]),
            ], "a month with nothing in it isn't there")
        #expect(months[0].entries.map(\.id) == [activities[0].id, sessions[2].id, activities[1].id, sessions[1].id])
        #expect(months[0].entries.map(\.date) == [at(12, 15, 19), at(12, 15, 17), at(12, 3, 19), at(12, 1, 17)])
        #expect(HistoryFacts.months(sessions: [], activities: [], calendar: oslo).isEmpty)
    }

    /// Half past eleven on New Year's Eve in New York is next year's first morning in Oslo.
    @Test func aNewYearsNightSessionFallsInThePhonesMonth() throws {
        let newYork = try calendar("America/New_York")
        let oslo = try calendar("Europe/Oslo")
        let late = session(Day(year: 2026, month: 12, day: 31).at(hour: 23, minute: 30, calendar: newYork))
        #expect(
            HistoryFacts.months(sessions: [late], activities: [], calendar: newYork).map(\.start)
                == [Day(year: 2026, month: 12, day: 1).date(calendar: newYork)])
        #expect(
            HistoryFacts.months(sessions: [late], activities: [], calendar: oslo).map(\.start)
                == [Day(year: 2027, month: 1, day: 1).date(calendar: oslo)])
    }
}
