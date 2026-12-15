import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

@Suite("A session's ending")
struct SessionEndingTests {
    static let oslo = EndingFixture.oslo
    static let zones = HeartRateZones(resting: 60, maximum: 190)

    func ending(_ live: LiveSession, now: Date? = nil) -> SessionEnding {
        SessionEnding.finish(
            live, feedback: nil, now: now ?? live.startedAt.addingTimeInterval(3600), timeZone: Self.oslo, zones: Self.zones, strength: 55)
    }

    @Test func aSessionWithNothingInItIsNotKept() {
        let ending = ending(EndingFixture.session())
        #expect(!ending.keeps)
        let lessons = ending.lessons(
            state: nil, analysis: nil, zones: Self.zones, catalog: Fixture.catalog, unit: .kg)
        #expect(lessons.isEmpty)
    }

    @Test func oneSetLoggedIsKept() {
        let live = EndingFixture.logging(2, in: EndingFixture.session())
        let ending = ending(live)
        #expect(ending.keeps)
        #expect(ending.record.id == live.id)
        #expect(ending.baseline.sessionID == live.id)
        #expect(ending.baseline.strength == 55)
        #expect(ending.baseline.lessons.isEmpty)
    }

    @Test func aSessionLeftEndsAtItsLastChange() {
        let live = EndingFixture.logging(2, in: EndingFixture.session())
        let closing = SessionEnding.closing(live, timeZone: Self.oslo, zones: Self.zones, strength: nil)
        #expect(closing.keeps)
        #expect(closing.record.end == live.updatedAt)
        #expect(closing.record.feedback == nil)
    }

    @Test func theDayIsTheStartsInTheZoneGiven() throws {
        // 20:00 UTC on 9 June is already the 10th in Tokyo, still the 9th in Los Angeles.
        let start = Date(timeIntervalSince1970: 1_781_035_200)
        let tokyo = try #require(TimeZone(identifier: "Asia/Tokyo"))
        let losAngeles = try #require(TimeZone(identifier: "America/Los_Angeles"))
        let live = EndingFixture.logging(1, in: EndingFixture.session(start: start))
        func record(in zone: TimeZone) -> SessionRecord {
            SessionEnding.finish(
                live, feedback: nil, now: start.addingTimeInterval(3600), timeZone: zone, zones: Self.zones, strength: nil
            ).record
        }
        let (inTokyo, inLosAngeles) = (record(in: tokyo), record(in: losAngeles))
        #expect(inTokyo.day == Day(year: 2026, month: 6, day: 10))
        #expect(inTokyo.timeZoneID == "Asia/Tokyo")
        #expect(inLosAngeles.day == Day(year: 2026, month: 6, day: 9))
        #expect(inLosAngeles.timeZoneID == "America/Los_Angeles")
    }

    @Test func theBaselineCountsMobilityOnlyWhenDone() {
        var live = EndingFixture.session()
        let plan = live.plan
        #expect(plan.mobilityMinutes > 0)
        #expect(ending(live).baseline.plannedMinutes == plan.estimatedMinutes)
        // The mobility item is the last; log one of its sets.
        let mobility = live.items.count - 1
        live.log(
            item: mobility, set: 0, reps: 1, loadKg: nil, rating: nil, seconds: 60, environment: EndingFixture.environment,
            now: live.startedAt.addingTimeInterval(60))
        #expect(live.loggedMobility)
        #expect(ending(live).baseline.plannedMinutes == plan.estimatedMinutes + plan.mobilityMinutes)
    }

    @Test func theBaselineCountsAStyledSetAsTwo() {
        let live = EndingFixture.session(withDropSet: true)
        let expected = live.plan.items.filter(\.isStrength).flatMap(\.workSets).reduce(0) { $0 + $1.volumeSets }
        let styled = live.plan.items.flatMap(\.workSets).filter { $0.style != nil }
        #expect(!styled.isEmpty)
        #expect(styled.allSatisfy { $0.volumeSets == 2 })
        #expect(ending(live).baseline.plannedSets == expected)
        // Two straight sets of the bench, one straight curl, and the drop set's two.
        #expect(expected == 5)
    }

    // MARK: Cardio that's done and not rated

    let start = DockSupport.at(600)
    let done = DockSupport.at(600 + 900)
    /// When the session is ended, long after the piece was.
    let later = DockSupport.at(600 + 3000)

    /// A planned session whose cardio was started and stopped, and left at "How did it go?", with nothing else done. The
    /// heart rate was measured before, during and after.
    func unrated(logs: [ConditioningLog]? = nil) throws -> (live: LiveSession, cardio: Int) {
        var (live, index) = try CardioSwapTests().session(logs: logs)
        for (seconds, bpm) in [(500.0, 90.0), (900, 140), (905, 144), (1600, 100)] {
            live.record(heartRate: bpm, zones: Self.zones, now: DockSupport.at(seconds))
        }
        live.startConditioning(item: index, now: start)
        live.endConditioning(item: index, now: done)
        return (live, index)
    }

    func finished(_ live: LiveSession) -> SessionEnding { ending(live, now: later) }

    /// "How did it go?" left unanswered: it was done, so it's kept with the time and the heart rate its clock ran for, and
    /// nothing nobody said. It was all there was, and the session is kept for it.
    @Test func finishingAtHowDidItGoKeepsThePiece() throws {
        let (live, index) = try unrated()
        let ending = finished(live)
        #expect(ending.keeps && ending.record.end == later && ending.record.conditioning.count == 1)
        let log = try #require(ending.record.conditioning.first)
        #expect(log.exerciseID == CardioSwapTests.stairs && log.minutes == 15 && log.seconds == 900)
        #expect(log.averageHeartRate == 142 && Array(log.zoneMinutes.keys) == [Self.zones.zone(for: 140)])
        #expect(log.numbers == nil && log.rating == nil && log.setting == nil)
        // What it asked is kept, as with any log.
        #expect(log.asked == live.items[index].plan.conditioning?.target?.numbers && log.counts == true)
        // Done when Done was tapped, not when the session was ended.
        #expect(ending.session.items[index].isDone && ending.session.items[index].sets[0].logged?.date == done)
        #expect(ending.session.items[index].cardioEnded == nil)
    }

    /// Nobody came back to it: the same, with the session over at the last thing done.
    @Test func closingAtHowDidItGoKeepsThePiece() throws {
        let (live, _) = try unrated()
        let kept = try JSONDecoder().decode(LiveSession.self, from: JSONEncoder().encode(live))
        let closing = SessionEnding.closing(kept, timeZone: Self.oslo, zones: Self.zones, strength: nil)
        #expect(closing.keeps && closing.record.end == done && closing.record.conditioning == finished(live).record.conditioning)
        #expect(closing.record.conditioning.first?.minutes == 15)
    }

    /// Done without Start, or within a minute of it, took the plan's minutes, as it would have rated.
    @Test func withoutAClockThePiecesMinutesAreThePlans() throws {
        for started in [nil, done.addingTimeInterval(-30)] {
            var (live, index) = try CardioSwapTests().session()
            let planned = try #require(live.items[index].plan.conditioning?.minutes)
            if let started { live.startConditioning(item: index, now: started) }
            live.endConditioning(item: index, now: done)
            live.record(heartRate: 140, zones: Self.zones, now: done.addingTimeInterval(-60))
            live.record(heartRate: 100, zones: Self.zones, now: done.addingTimeInterval(60))
            let log = try #require(finished(live).record.conditioning.first)
            #expect(log.minutes == planned && log.seconds == nil && log.averageHeartRate == 140)
        }
    }

    /// A clock nobody stopped says nothing of when they did, a skipped piece stays skipped, and one that's logged is logged.
    @Test func onlyAPieceThatsDoneAndNotLoggedIsKeptSo() throws {
        var (running, index) = try CardioSwapTests().session()
        running.startConditioning(item: index, now: start)
        #expect(!finished(running).keeps)
        #expect(!SessionEnding.closing(running, timeZone: Self.oslo, zones: Self.zones, strength: nil).keeps)

        let (live, _) = try unrated()
        var (skipped, skippedSet, logged) = (live, live, live)
        skipped.skip(item: index, now: later)
        skippedSet.skipSet(item: index, set: 0, now: later)
        for session in [skipped, skippedSet] {
            #expect(!finished(session).keeps && finished(session).session.items == session.items)
        }
        let result = CardioResult(numbers: CardioNumbers(intensity: 8, amount: 120), rating: .green, seconds: 900)
        logged.logConditioning(item: index, minutes: 15, averageHeartRate: 142, zoneMinutes: [:], result: result, doneAt: done, now: later)
        #expect(finished(logged).record.conditioning == [try #require(logged.items[index].conditioning)])
    }

    /// Only marked done, it says nothing about how hard the piece was: the next session asks for the same again, and a first
    /// time on the machine is still a first time.
    @Test func aPieceNobodyRatedLeavesTheTarget() throws {
        for logs in [CardioSwapTests().logs, []] {
            let (live, index) = try unrated(logs: logs)
            let asked = try #require(live.items[index].plan.conditioning)
            #expect(asked.target?.kind == (logs.isEmpty ? .baseline : .progress))
            let log = try #require(finished(live).record.conditioning.first)
            let (next, again) = try CardioSwapTests().session(logs: logs + [log])
            #expect(next.items[again].plan.conditioning == asked)
            // Nor after a second one.
            let (third, still) = try CardioSwapTests().session(logs: logs + [log, log])
            #expect(third.items[still].plan.conditioning == asked)
        }
    }
}
