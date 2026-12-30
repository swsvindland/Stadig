import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// The block that's planned and waits for its start, with a trip in the way: every date that's said of it is the one its trips leave it,
/// as the calendar has it, and what's stored stays as it was planned.
@Suite("The waiting block and its trips")
struct WaitingBlockTests {
    /// A Wednesday in the second week of the block running now, which ends on Sunday 10 January.
    static let today = Day(year: 2026, month: 12, day: 16)
    /// The Monday the next one is planned for: four weeks, then a deload from 8 to 14 February.
    static let start = january(11)

    static func january(_ day: Int) -> Day { Day(year: 2027, month: 1, day: day) }
    static func february(_ day: Int) -> Day { Day(year: 2027, month: 2, day: day) }

    struct Case: Sendable, CustomTestStringConvertible {
        var testDescription: String
        var trips: [DayRange]
        /// The days the waiting block has then, and its deload's.
        var block: DayRange
        var deload: DayRange
    }

    static let cases = [
        Case(testDescription: "no trip", trips: [], block: DayRange(start, february(14)), deload: DayRange(february(8), february(14))),
        Case(
            testDescription: "over its start", trips: [DayRange(january(11), january(17))],
            block: DayRange(january(18), february(21)), deload: DayRange(february(15), february(21))),
        Case(
            testDescription: "ending the day before it", trips: [DayRange(january(4), january(10))],
            block: DayRange(start, february(14)), deload: DayRange(february(8), february(14))),
        Case(
            testDescription: "inside its weeks", trips: [DayRange(january(25), january(31))],
            block: DayRange(start, january(31)), deload: DayRange(january(25), january(31))),
        Case(
            testDescription: "two trips", trips: [DayRange(january(11), january(17)), DayRange(february(1), february(7))],
            block: DayRange(january(18), february(7)), deload: DayRange(february(1), february(7))),
        Case(
            testDescription: "three days, too few to move anything", trips: [DayRange(january(11), january(13))],
            block: DayRange(start, february(14)), deload: DayRange(february(8), february(14))),
    ]

    private func generated(from start: Day) -> Mesocycle {
        var input = Fixture.input(Fixture.profile(), kind: .standard)
        input.start = start
        input.loadingWeeks = 4
        return ProgramGenerator.generate(input)
    }

    private func analyse(_ mesocycles: [Mesocycle], _ trips: [DayRange]) -> LiftAnalysis {
        let profile = Fixture.profile()
        return Analyst.analyse(
            LiftState(
                profile: profile, settings: LiftSettings(), gym: Gym.preset(profile.equipment, unit: .kg), catalog: Fixture.catalog,
                mesocycles: mesocycles,
                lifeModes: trips.map {
                    LifeModePeriod(kind: .vacation, start: $0.start, end: $0.end, createdBy: .liftTrack, updatedAt: Self.today.date())
                }, bodyweightKg: 80, today: Self.today, now: Self.today.date()))
    }

    @Test(arguments: cases) func everyDateIsTheOneItsTripsLeaveIt(_ trip: Case) throws {
        let (running, next) = (generated(from: Day(year: 2026, month: 12, day: 7)), generated(from: Self.start))
        let analysis = analyse([running, next], trip.trips)
        let waiting = try #require(analysis.waiting)
        #expect(waiting.block.range == trip.block && waiting.block.deloadRange == trip.deload)
        #expect(analysis.nextBlockPrompt(today: Self.today) == .waiting(waiting), "Plan's line")
        // The calendar the other apps read, whose dates these have to be.
        #expect(analysis.calendar.deloads.last == trip.deload)
        #expect(analysis.calendar.checkIns.last == waiting.block.checkInDay && waiting.block.checkInDay != nil)
        // All else of it is the stored block's.
        var back = waiting
        back.block = next.block
        #expect(back == next)
    }

    /// What's saved, rebuilt or compared with it is the block as it was planned, so a trip that's called off gives the old dates back.
    @Test(arguments: cases) func whatsStoredStays(_ trip: Case) throws {
        let (running, next) = (generated(from: Day(year: 2026, month: 12, day: 7)), generated(from: Self.start))
        let analysis = analyse([running, next], trip.trips)
        #expect(analysis.upcoming == next && next.block.start == Self.start)
        let target = try #require(
            Replan.target(
                current: analysis.mesocycle, block: analysis.block, upcoming: analysis.upcoming, sessions: [],
                schedule: Fixture.profile().schedule, phases: [], settings: LiftSettings(), today: Self.today))
        #expect(target.waiting && target.mesocycle == next && target.start == Self.start)
        #expect(analysis.shownStart(of: target) == trip.block.start, "its sheet says the day it starts, and rebuilds it for the one it had")
        var sooner = target
        (sooner.start, sooner.deload) = (Self.january(4), running)
        #expect(analysis.shownStart(of: sooner) == Self.january(4), "brought forward, it starts where the deload stops")
        #expect(analyse([running, next], []).waiting == next)
    }

    /// The block running now goes by the same rule, so the two can't come to differ.
    @Test func theRunningBlockGoesByTheSame() throws {
        let running = generated(from: Day(year: 2026, month: 12, day: 7))
        let trip = DayRange(Day(year: 2026, month: 12, day: 21), Day(year: 2026, month: 12, day: 27))
        let analysis = analyse([running], [trip])
        #expect(analysis.reshaped(running).block == analysis.block && analysis.block?.end == trip.end && analysis.waiting == nil)
    }
}
