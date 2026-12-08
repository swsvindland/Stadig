import Foundation
import SwiftUI
import Testing

@testable import LiftTrack

/// The minute clock that stands in for `TimelineView` on the session's pages: which minute it hands
/// the page.
struct EveryMinuteTests {
    typealias Clock = EveryMinute<EmptyView>

    @Test func handsOverTheClocksMinute() {
        let now = Self.date(9, 41).addingTimeInterval(30.5)
        #expect(Clock.minute(at: now, from: nil) == Self.date(9, 41))
    }

    @Test func onTheMinuteItIsThatMinute() {
        #expect(Clock.minute(at: Self.date(9, 41), from: nil) == Self.date(9, 41))
    }

    @Test func theClocksMinuteHoldsInAZoneOffByThreeQuartersOfAnHour() {
        let kathmandu = TimeZone(identifier: "Asia/Kathmandu") ?? .gmt
        let now = Self.date(9, 41, in: kathmandu).addingTimeInterval(12)
        #expect(Clock.minute(at: now, from: nil) == Self.date(9, 41, in: kathmandu))
    }

    @Test func countsWholeMinutesFromTheStart() {
        // A session started at 20 seconds past: its minutes turn at 20 seconds past, as its time does.
        let start = Self.date(8, 15).addingTimeInterval(20)
        #expect(Clock.minute(at: Self.date(9, 10), from: start) == Self.date(9, 9).addingTimeInterval(20))
        #expect(Clock.minute(at: start, from: start) == start)
        #expect(Clock.minute(at: start.addingTimeInterval(59.9), from: start) == start)
    }

    @Test func wakingJustAfterTheMinuteStillHandsOverTheMinute() {
        // Woken a twentieth of a second late, a session from 8:00 is still at 0:55, not 0:54 and change.
        let start = Self.date(8, 0)
        let minute = start.addingTimeInterval(55 * 60)
        #expect(Clock.minute(at: minute.addingTimeInterval(0.05), from: start) == minute)
    }

    private static func date(_ hour: Int, _ minute: Int, in timeZone: TimeZone = TimeZone(identifier: "America/New_York") ?? .gmt) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar.date(from: DateComponents(year: 2027, month: 3, day: 15, hour: hour, minute: minute)) ?? .distantPast
    }
}
