import Foundation
import SystemCore
import Testing

@testable import LiftEngine

@Suite("A mobility test as it's taken")
struct MobilityTestDraftTests {
    static let noon = Date(timeIntervalSince1970: 1_790_000_000)
    static func after(_ seconds: TimeInterval) -> Date { noon.addingTimeInterval(seconds) }

    @Test("a hold counts up from its start and keeps what it stopped at")
    func stopsOnATap() {
        var clock = HoldClock()
        #expect(!clock.isRunning && clock.held == nil && clock.seconds(now: Self.noon) == 0)
        clock.start(now: Self.noon)
        #expect(clock.isRunning && clock.seconds(now: Self.after(12.9)) == 12)
        clock.stop(now: Self.after(41.6))
        #expect(!clock.isRunning && clock.held == 41 && clock.seconds(now: Self.after(300)) == 41)
        // A second stop, from the clock's own end, changes nothing.
        clock.stop(now: Self.after(60))
        #expect(clock.held == 41)
    }

    @Test("a hold ends at a minute, however late the app notices")
    func stopsAtTheLongest() {
        var clock = HoldClock()
        clock.start(now: Self.noon)
        #expect(clock.endsAt == Self.after(60) && clock.seconds(now: Self.after(95)) == 60)
        clock.stop(now: Self.after(95))
        #expect(clock.held == 60)
    }

    @Test("starting again takes the hold afresh")
    func again() {
        var clock = HoldClock()
        clock.start(now: Self.noon)
        clock.stop(now: Self.after(5))
        clock.start(now: Self.after(30))
        #expect(clock.isRunning && clock.held == nil && clock.seconds(now: Self.after(37)) == 7)
    }

    @Test("a clock set back under a running hold never counts below nothing")
    func clockSetBack() {
        var clock = HoldClock()
        clock.start(now: Self.noon)
        #expect(clock.seconds(now: Self.after(-20)) == 0)
    }

    @Test("a clock rebuilt from its start and the seconds held goes on as it was")
    func rebuilt() {
        #expect(HoldClock(started: nil, held: nil) == HoldClock())
        var clock = HoldClock(started: Self.noon, held: nil)
        #expect(clock.isRunning && clock.endsAt == Self.after(60) && clock.seconds(now: Self.after(12)) == 12)
        clock.stop(now: Self.after(41))
        #expect(clock == HoldClock(started: Self.noon, held: 41))
        #expect(!clock.isRunning && clock.seconds(now: Self.after(300)) == 41)
        #expect(HoldClock(started: nil, held: 41).seconds(now: Self.noon) == 41, "what was held is what it shows, start or none")
        // Read from outside, so kept to a hold there can be.
        #expect(HoldClock(started: Self.noon, held: 95).held == 60 && HoldClock(started: Self.noon, held: -3).held == 0)
    }

    @Test("a timed test's value is its hold, a rated one's its place in the ratings")
    func values() {
        var hold = MobilityTestDraft(.deepSquatHold)
        #expect(hold.value == nil)
        hold.clock.start(now: Self.noon)
        #expect(hold.value == nil && !hold.isSettled, "nothing to save while it's still counting")
        hold.clock.stop(now: Self.after(33))
        #expect(hold.value == 33 && hold.isSettled)

        var toes = MobilityTestDraft(.toeTouch)
        #expect(toes.value == nil && toes.isSettled, "a test not taken holds nothing up")
        toes.rating = 4
        #expect(toes.value == 4)
    }

    @Test("pain is kept with a result, so it waits for one")
    func painNeedsAResult() {
        var draft = MobilityTestDraft(.hip9090)
        #expect(!draft.needsResult)
        draft.painful = true
        #expect(draft.needsResult && !draft.isSettled && draft.result(on: Day(year: 2026, month: 12, day: 14)) == nil)
        draft.rating = 0
        let day = Day(year: 2026, month: 12, day: 14)
        let result = draft.result(on: day)
        #expect(
            !draft.needsResult && draft.isSettled && result?.value == 0 && result?.painful == true && result?.day == day && result?.test == .hip9090)
    }
}
