import Foundation
import SwiftUI
import Testing

@testable import MacroTrack

/// The minute clock that stands in for `TimelineView` on pages that scroll: which minute it hands
/// the page.
struct EveryMinuteTests {
    typealias Clock = EveryMinute<EmptyView>

    @Test func handsOverTheClocksMinute() {
        let now = date(2027, 3, 15, 9, 41).addingTimeInterval(30.5)
        #expect(Clock.minute(at: now, from: nil) == date(2027, 3, 15, 9, 41))
    }

    @Test func onTheMinuteItIsThatMinute() {
        #expect(Clock.minute(at: date(2027, 3, 15, 9, 41), from: nil) == date(2027, 3, 15, 9, 41))
    }

    @Test func theClocksMinuteHoldsInAZoneOffByThreeQuartersOfAnHour() {
        let kathmandu = TimeZone(identifier: "Asia/Kathmandu") ?? .gmt
        let now = date(2027, 3, 15, 9, 41, in: kathmandu).addingTimeInterval(12)
        #expect(Clock.minute(at: now, from: nil) == date(2027, 3, 15, 9, 41, in: kathmandu))
    }

    @Test func countsWholeMinutesFromTheStart() {
        // A fast started at 20 seconds past: its minutes turn at 20 seconds past, as its time does.
        let start = date(2027, 3, 14, 20, 15).addingTimeInterval(20)
        #expect(Clock.minute(at: date(2027, 3, 15, 9, 41), from: start) == date(2027, 3, 15, 9, 40).addingTimeInterval(20))
        #expect(Clock.minute(at: start, from: start) == start)
        #expect(Clock.minute(at: start.addingTimeInterval(59.9), from: start) == start)
    }

    @Test func wakingJustAfterTheMinuteStillHandsOverTheMinute() {
        // Woken a twentieth of a second late, a 24-hour fast from 4:30 PM still reads 12 h 34 m
        // gone and 11 h 26 m to go, not 11 h 25 m.
        let start = date(2027, 3, 14, 16, 30)
        let minute = start.addingTimeInterval((12 * 60 + 34) * 60)
        #expect(Clock.minute(at: minute.addingTimeInterval(0.05), from: start) == minute)
    }

    @Test func beforeAStartStillToComeTheMinutesCountToIt() {
        let start = date(2027, 3, 15, 10, 0)
        let minute = Clock.minute(at: date(2027, 3, 15, 9, 59).addingTimeInterval(30), from: start)
        #expect(minute == date(2027, 3, 15, 9, 59))
        #expect(minute.addingTimeInterval(60) == start)
    }
}
