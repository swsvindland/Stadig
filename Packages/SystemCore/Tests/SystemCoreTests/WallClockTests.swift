import Foundation
import Testing

@testable import SystemCore

/// `WallClock` keeps a time zone's offset between clock changes, so it has to give what asking the
/// zone each time gives: checked against `Day` and a calendar over sixty years in zones that change
/// their clocks in every way there is.
@Suite("Wall clock")
struct WallClockTests {
    static let zones = [
        "UTC", "America/New_York", "America/Los_Angeles", "Europe/London", "Europe/Dublin", "Australia/Lord_Howe", "Pacific/Chatham",
        "Pacific/Apia", "Asia/Kathmandu", "Asia/Pyongyang", "Africa/Casablanca", "America/Caracas",
    ]

    /// Moments over 1975 to 2035 that jump back and on, and either side of midnight each day of two years.
    static let moments: [Date] = {
        var state: UInt64 = 7
        let scattered = (0..<1500).map { _ -> Date in
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Date(timeIntervalSince1970: 157_766_400 + Double(state >> 33) / Double(1 << 31) * 1_893_456_000)
        }
        let hourly = (0..<8760).map { Date(timeIntervalSince1970: 1_767_225_600 + Double($0) * 7200 - 0.5) }
        return scattered + hourly
    }()

    @Test(arguments: zones)
    func readsTheDayAndTheTimeAsACalendarDoes(_ name: String) throws {
        let zone = try #require(TimeZone(identifier: name))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        var clock = WallClock(zone)
        var wrong: [Date] = []
        for moment in Self.moments {
            let parts = calendar.dateComponents([.hour, .minute], from: moment)
            let hour = Double(parts.hour ?? 0) + Double(parts.minute ?? 0) / 60
            if clock.day(of: moment) != Day(moment, timeZone: zone) || clock.hour(of: moment) != hour { wrong.append(moment) }
        }
        #expect(wrong.isEmpty, "\(wrong.count) wrong, the first \(String(describing: wrong.first))")
    }

    @Test func aDateFromOutsideTheKnownYearsIsAskedAboutByItself() throws {
        let zone = try #require(TimeZone(identifier: "America/New_York"))
        var clock = WallClock(zone)
        for moment in [Date(timeIntervalSince1970: -3_000_000_000), Date(timeIntervalSince1970: 5_000_000_000)] {
            #expect(clock.day(of: moment) == Day(moment, timeZone: zone))
        }
    }

    /// A damaged backup can hold a date no calendar reaches. The time of day it was given ran to a number past any whole one, which
    /// stopped the app when it was read as minutes.
    @Test(arguments: [1e297, -1e297, 5e15, -5e15, 1e12, -1e12]) func aDamagedDateIsStillATimeOfDay(seconds: Double) throws {
        for name in ["UTC", "America/New_York", "Asia/Kathmandu"] {
            var clock = WallClock(try #require(TimeZone(identifier: name)))
            let hour = clock.hour(of: Date(timeIntervalSince1970: seconds))
            #expect((0..<24).contains(hour), "\(name)")
        }
    }

    @Test func nothingBeforeADayBeginsAnywhereFallsOnIt() throws {
        let day = Day(year: 2026, month: 12, day: 14)
        for name in ["Pacific/Kiritimati", "UTC", "Etc/GMT+12"] {
            let zone = try #require(TimeZone(identifier: name))
            #expect(Day(day.beforeAnywhere.addingTimeInterval(-1), timeZone: zone) < day, "\(name)")
            #expect(day.beforeAnywhere <= day.date(timeZone: zone), "\(name)")
        }
    }
}
