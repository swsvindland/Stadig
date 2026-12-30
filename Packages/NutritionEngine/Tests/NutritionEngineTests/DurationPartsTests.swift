import Foundation
import Testing

@testable import NutritionEngine

struct DurationPartsTests {
    /// Kotlin gets the parts and iOS the label, so both are held.
    @Test func durationsReadAsTheyDid() {
        func reads(_ interval: TimeInterval, _ label: String, _ days: Int?, _ hours: Int?, _ minutes: Int?) {
            let parts = DurationParts(interval)
            #expect(parts.label == label, "\(interval)")
            #expect([parts.days, parts.hours, parts.minutes] == [days, hours, minutes], "\(interval)")
        }
        let hour = 3600.0
        reads(0, "0 m", nil, nil, 0)
        reads(59, "0 m", nil, nil, 0)
        reads(45 * 60 + 59, "45 m", nil, nil, 45)
        reads(hour, "1 h", nil, 1, nil)
        reads(3 * hour, "3 h", nil, 3, nil)
        reads(3 * hour + 600, "3 h 10 m", nil, 3, 10)
        reads(24 * hour - 1, "23 h 59 m", nil, 23, 59)
        reads(24 * hour + 40 * 60, "24 h", nil, 24, nil)
        reads(48 * hour - 60, "47 h", nil, 47, nil)
        reads(48 * hour, "2 d", 2, nil, nil)
        reads(52 * hour, "2 d 4 h", 2, 4, nil)
        reads(72 * hour + 59 * 60, "3 d", 3, nil, nil)
        reads(-600, "0 m", nil, nil, 0)
    }

    /// A stamp from a damaged backup can be any distance away, on a phone whose whole numbers are 32 bits too.
    @Test func aDurationPastEveryCalendarIsStillSaid() {
        for interval in [Double.greatestFiniteMagnitude, .infinity, 1e15] { #expect(DurationParts(interval).days == 1_491_308) }
        #expect(DurationParts(.nan).label == "0 m")
    }

    /// Whatever it says at a moment it says until the change, and from the change on something else.
    @Test func whenItNextReadsDifferently() {
        let start = Date(timeIntervalSince1970: 1_780_000_000.25)
        func after(_ since: TimeInterval) -> TimeInterval {
            DurationParts.change(since: start, after: start.addingTimeInterval(since)).timeIntervalSince(start)
        }
        let hour = 3600.0
        for (since, next) in [
            (0, 60), (59.5, 60), (60, 120), (3 * hour, 3 * hour + 60), (24 * hour - 1, 24 * hour), (24 * hour, 25 * hour),
            (30 * hour + 17, 31 * hour), (48 * hour - 60, 48 * hour), (75 * hour, 76 * hour), (-600, 60),
        ] {
            #expect(after(since) == next, "\(since)")
        }
        for since in stride(from: 1.0, to: 80 * hour, by: 787) {
            let (now, next) = (DurationParts(since), after(since))
            #expect(next > since && DurationParts(next) != now && DurationParts(next - 1) == now, "\(since)")
        }
    }

    @Test func goalsInHoursAndDays() {
        let goals: [(Double, String)] = [
            (12, "12 h"), (13, "13 h"), (16.4, "16 h"), (24, "24 h"), (36, "36 h"), (47, "47 h"), (48, "2 days"), (60, "60 h"), (72, "3 days"),
            (168, "7 days"),
        ]
        for (hours, label) in goals { #expect(FastGoal(hours: hours).label == label) }
        #expect(FastGoal(hours: 72) == .days(3) && FastGoal(hours: 36) == .hours(36))
    }
}
