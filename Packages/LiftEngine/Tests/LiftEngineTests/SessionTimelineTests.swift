import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// The scoreboard's clock: when each exercise still to come should start and when the session is
/// done, from what's left of it and the rest running.
@Suite("What's left of a session, timed")
struct SessionTimelineTests {
    let start = Fixture.start.date().addingTimeInterval(18 * 3600)

    func item(_ id: String, sets: Int = 3, load: Double, range: RepRange, rest: Int, group: Int? = nil) -> PlannedItem {
        PlannedItem(
            slotID: UUID(), block: .main, exerciseID: id, role: .main,
            sets: (0..<sets).map { _ in SetPrescription(kind: .working, loadKg: load, targetReps: range.middle, targetRIR: 2) },
            repRange: range, rest: RestPlan(target: rest, minimum: 0, heartRateGuided: false), supersetGroup: group)
    }

    func session(_ items: [PlannedItem]) -> LiveSession {
        LiveSession(
            plan: SessionPlan(
                day: Fixture.start, title: "Upper A", mesocycleID: nil, dayID: nil, week: 0, deload: false, checkIn: false,
                assessment: false, minimumEffectiveDose: false, items: items, notes: [], quests: []),
            device: "Test", now: start)
    }

    var environment: SessionEnvironment {
        SessionEnvironment(
            catalog: Fixture.catalog, gym: Gym.preset(.fullGym, unit: .kg), trust: TrustState(experience: .intermediate),
            phase: NutritionPhase.assumedMaintenance.effects, bodyweightKg: 80, history: [:], enduranceScore: 50,
            heartRateGuidedRest: true)
    }

    @Test("each exercise starts after the sets and rests before it; done by leaves out the last rest")
    func beforeAnything() {
        // Bench: 45 s to set up, then 3 × (8 reps at 3 s + 15 s, and 120 s rest) = 522 s.
        // Fly: 45 s, then 3 × (13 reps at 3 s + 15 s, and 60 s rest) = 387 s, less the last rest.
        let live = session([
            item("barbell-bench-press", load: 60, range: RepRange(6, 10), rest: 120),
            item("cable-fly", load: 15, range: RepRange(10, 15), rest: 60),
        ])
        let timeline = live.timeline(now: start)
        #expect(timeline.starts[live.items[0].id] == start)
        #expect(timeline.starts[live.items[1].id] == start.addingTimeInterval(522))
        #expect(timeline.doneBy == start.addingTimeInterval(522 + 387 - 60))
        // Today's length for the same plan, which counts the last rest and rounds to the minute.
        #expect(live.plan.estimatedMinutes == Int((Double(522 + 387) / 60).rounded()))
    }

    @Test("during a rest the clock runs from its end; an exercise begun has no start, one done isn't counted")
    func midway() {
        var live = session([
            item("barbell-bench-press", load: 60, range: RepRange(6, 10), rest: 120),
            item("cable-fly", load: 15, range: RepRange(10, 15), rest: 60),
        ])
        live.log(item: 0, set: 0, reps: 8, loadKg: 60, rating: .orange, environment: environment, now: start.addingTimeInterval(100))
        let timeline = live.timeline(now: start.addingTimeInterval(130))
        #expect(timeline.starts[live.items[0].id] == nil)
        // The rest ends at 220; two bench sets of 159 s each come after it.
        #expect(timeline.starts[live.items[1].id] == start.addingTimeInterval(220 + 318))
        #expect(timeline.doneBy == start.addingTimeInterval(220 + 318 + 387 - 60))

        live.skip(item: 0, now: start.addingTimeInterval(140))
        live.endRest(now: start.addingTimeInterval(140))
        let skipped = live.timeline(now: start.addingTimeInterval(150))
        #expect(skipped.starts[live.items[1].id] == start.addingTimeInterval(150))
        #expect(skipped.doneBy == start.addingTimeInterval(150 + 387 - 60))
    }

    @Test("mobility keeps its place on the clock, but Done by leaves it out until it's begun")
    func mobilityIsOutsideDoneByUntilBegun() {
        // Two 45 s holds, each with 15 s to get into it.
        let stretch = PlannedItem(
            slotID: UUID(), block: .cooldown, exerciseID: "couch-stretch", role: .stretch,
            sets: (0..<2).map { _ in SetPrescription(kind: .working, loadKg: nil, targetReps: 1, targetRIR: 5, seconds: 45) },
            repRange: RepRange(1, 1), rest: RestPlan(target: 0, minimum: 0, heartRateGuided: false), seconds: 45)
        var live = session([item("barbell-bench-press", load: 60, range: RepRange(6, 10), rest: 120), stretch])
        let timeline = live.timeline(now: start)
        #expect(timeline.starts[live.items[1].id] == start.addingTimeInterval(522))
        // Done with the bench's last set, as Today's minutes leave mobility out too.
        #expect(timeline.doneBy == start.addingTimeInterval(522 - 120))
        #expect(live.plan.estimatedMinutes == Int((522.0 / 60).rounded()))
        // A hold logged: mobility has begun, and the one left counts.
        live.log(item: 1, set: 0, reps: 1, loadKg: nil, rating: nil, seconds: 45, environment: environment, now: start.addingTimeInterval(60))
        #expect(live.timeline(now: start.addingTimeInterval(60)).doneBy == start.addingTimeInterval(60 + 522 + 60))
    }

    @Test("a superset's partner starts with the exercise it's paired with")
    func superset() {
        let live = session([
            item("db-curl", load: 12, range: RepRange(8, 12), rest: 60, group: 1),
            item("cable-fly", load: 15, range: RepRange(10, 15), rest: 60, group: 1),
        ])
        let timeline = live.timeline(now: start)
        #expect(timeline.starts[live.items[0].id] == start)
        #expect(timeline.starts[live.items[1].id] == start)
    }

    @Test("a superset is timed as it runs: the walk to the partner, the rest after the pair, one setup")
    func supersetTime() {
        // Curl: 45 s to set up the pair, then 3 × (10 reps at 3 s + 15 s, and 20 s over to the fly) = 195 s.
        // Fly: 3 × (13 reps at 3 s + 15 s, and the 60 s rest) = 342 s, less the last rest.
        let live = session([
            item("db-curl", load: 12, range: RepRange(8, 12), rest: 60, group: 1),
            item("cable-fly", load: 15, range: RepRange(10, 15), rest: 60, group: 1),
        ])
        #expect(live.timeline(now: start).doneBy == start.addingTimeInterval(45 + 195 + 342 - 60))
        #expect(live.plan.estimatedMinutes == Int((Double(45 + 195 + 342) / 60).rounded()))
        // Two curls left and three flies: only the two the flies answer are a walk.
        var going = live
        going.log(item: 0, set: 0, reps: 10, loadKg: 12, rating: .orange, environment: environment, now: start)
        going.endRest(now: start)
        // The pair is set up already, so the fly's start costs nothing more.
        #expect(going.timeline(now: start).doneBy == start.addingTimeInterval(2 * 65 + 342 - 60))
    }

    @Test("pairs count only the work sets a partner's set answers")
    func partnered() {
        let curl = item("db-curl", sets: 4, load: 12, range: RepRange(8, 12), rest: 60, group: 1)
        let fly = item("cable-fly", sets: 2, load: 15, range: RepRange(10, 15), rest: 60, group: 1)
        let row = item("barbell-row", load: 60, range: RepRange(6, 10), rest: 120)
        let counts = PlannedItem.partnered([curl, fly, row].map { ($0, $0.sets) })
        #expect(counts == [curl.id: 2])
    }
}
