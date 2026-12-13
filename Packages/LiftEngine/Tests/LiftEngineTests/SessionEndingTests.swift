import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

@Suite("A session's ending")
struct SessionEndingTests {
    static let oslo = EndingFixture.oslo

    func ending(_ live: LiveSession, now: Date? = nil) -> SessionEnding {
        SessionEnding.finish(live, feedback: nil, now: now ?? live.startedAt.addingTimeInterval(3600), timeZone: Self.oslo, strength: 55)
    }

    @Test func aSessionWithNothingInItIsNotKept() {
        let ending = ending(EndingFixture.session())
        #expect(!ending.keeps)
        let lessons = ending.lessons(
            state: nil, analysis: nil, zones: HeartRateZones(resting: 60, maximum: 190), catalog: Fixture.catalog, unit: .kg)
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
        let closing = SessionEnding.closing(live, timeZone: Self.oslo, strength: nil)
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
        let inTokyo = SessionEnding.finish(live, feedback: nil, now: start.addingTimeInterval(3600), timeZone: tokyo, strength: nil).record
        let inLosAngeles = SessionEnding.finish(live, feedback: nil, now: start.addingTimeInterval(3600), timeZone: losAngeles, strength: nil).record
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
}
