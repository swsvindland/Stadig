import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// The scoreboard's tape: what it says under each exercise, how its sets are ticked off, and its clock.
@Suite("The session as a tape")
struct TapeFactsTests {
    typealias Dock = DockSupport

    /// A lift, a drill or a test: each has its own block and role.
    static func item(
        _ id: String, _ block: SessionBlockKind = .main, _ role: SlotRole = .main, sets: [SetPrescription], seconds: Int? = nil,
        conditioning: ConditioningPlan? = nil, group: Int? = nil
    ) -> PlannedItem {
        PlannedItem(
            slotID: UUID(), block: block, exerciseID: id, role: role, sets: sets, repRange: RepRange(6, 10), rest: Dock.rest, seconds: seconds,
            conditioning: conditioning, supersetGroup: group)
    }

    static func hold(_ seconds: Int, _ kg: Double? = nil) -> SetPrescription {
        SetPrescription(kind: .working, loadKg: kg, targetReps: 1, targetRIR: 2, seconds: seconds)
    }

    static let work = Dock.set(.working, 80, 5)
    static let bench = item(
        "barbell-bench-press",
        sets: [Dock.set(.warmup, 40, 5), Dock.set(.warmup, 60, 3), work, work, Dock.set(.fast, 62.5, 3), Dock.set(.fast, 62.5, 3)])
    static let climb = ConditioningPlan(minutes: 20, zones: 2...2, style: .steady)
    static let cardio = item("stairmaster-zone-2", .conditioning, .conditioning, sets: [hold(1200)], conditioning: climb)
    static let test = item(MobilityTest.hip9090.exerciseID, .cooldown, .mobility, sets: [Dock.set(.working, nil, 10)])
    static let drill = item("couch-stretch", .cooldown, .mobility, sets: [hold(45)], seconds: 45)
    static let sauna = item("sauna", .recovery, .recovery, sets: [hold(900)], seconds: 900)

    static func tape(_ live: LiveSession, after seconds: Double = 0, unit: WeightUnit = .kg) -> TapeFacts {
        let now = Dock.at(seconds)
        return TapeFacts.of(live, rest: live.activeRest(now: now), now: now, catalog: Fixture.catalog, unit: unit, distance: .km)
    }

    static func target(_ load: LoadReading, _ reps: Int) -> SetLineFacts { SetLineFacts(amount: .load(load, reps: reps), parts: []) }

    // MARK: The lines

    @Test("What's still to do is said by its work: sets, reps or time, weight, and what isn't straight sets")
    func toDo() {
        let live = Dock.session([
            Self.item("goblet-squat", sets: [Self.work]), Self.bench, Dock.curl(), Dock.pulldown(),
            Self.item("pull-up", sets: [Dock.set(.working, 0, 8), Dock.set(.working, 0, 8)]),
            Self.item("pull-up", sets: [Dock.set(.working, 10, 6)]),
            Self.item("assisted-pull-up", sets: [Dock.set(.working, 20, 8)]),
            Self.item("dumbbell-row", sets: [Dock.set(.findingWeight, nil, 10), Dock.set(.repOut, nil, 10)]),
            Self.item("plank", sets: [Self.hold(45), Self.hold(45)]), Self.item("farmers-carry", sets: [Self.hold(40, 30)]),
            Self.item("cable-fly", sets: [Dock.set(.warmup, 10, 10)]), Self.cardio, Self.test, Self.drill, Self.sauna,
        ])
        let lines = Self.tape(live).rows.dropFirst().map(\.line)
        #expect(
            lines == [
                // The fast sets after the work, which the count leaves out as it does the warm-ups.
                .sets(count: 2, reps: 5, seconds: nil, styled: "2 × 5, then 2 fast", load: .external(80)),
                // The drop set counts for two.
                .sets(count: 2, reps: 12, seconds: nil, styled: "2 × 12, then a drop set", load: .external(45)),
                .sets(count: 2, reps: 12, seconds: nil, styled: "2 × 12, then rest-pause", load: .external(60)),
                // Nothing added isn't said, here or before there's a weight.
                .sets(count: 2, reps: 8, seconds: nil, styled: nil, load: nil),
                .sets(count: 1, reps: 6, seconds: nil, styled: nil, load: .added(10)),
                .sets(count: 1, reps: 8, seconds: nil, styled: nil, load: .assisted(20)),
                .sets(count: 2, reps: 10, seconds: nil, styled: nil, load: nil),
                .sets(count: 2, reps: 1, seconds: 45, styled: nil, load: nil),
                .sets(count: 1, reps: 1, seconds: 40, styled: nil, load: .perHand(30)),
                // Warm-ups alone, and what isn't a lift.
                .block(.main), .cardio(Self.climb.summary), .block(.cooldown), .block(.cooldown), .block(.recovery),
            ])
        // In the gym's unit.
        #expect(
            Self.tape(live, unit: .lb).rows[6].line
                == .sets(count: 1, reps: 8, seconds: nil, styled: nil, load: .assisted(WeightUnit.lb.fromKilograms(20))))
    }

    @Test("The one in front of you is said by its set, or by the rest before it")
    func inFront() throws {
        var live = Dock.session([Self.bench, Dock.curl(), Self.cardio, Self.test, Self.sauna])
        func line(after seconds: Double) -> TapeFacts.Line? {
            let rows = Self.tape(live, after: seconds).rows
            #expect(rows.filter(\.current).count <= 1)
            return rows.first(where: \.current)?.line
        }
        // A set still to do is fitted to the one before it, so its numbers are the session's by then.
        func target(_ item: Int, _ set: Int) throws -> SetLineFacts {
            let prescription = live.items[item].sets[set].prescription
            return Self.target(.external(try #require(prescription.loadKg)), prescription.targetReps)
        }
        #expect(line(after: 0) == .set(SetPosition(isWarmup: true, number: 1, count: 2), style: nil, target: Self.target(.external(40), 5)))
        live.log(item: 0, set: 0, reps: 5, loadKg: 40, rating: nil, environment: Dock.environment, now: Dock.at(10))
        live.log(item: 0, set: 1, reps: 3, loadKg: 60, rating: nil, environment: Dock.environment, now: Dock.at(20))
        live.endRest(now: Dock.at(20))
        #expect(line(after: 20) == .set(SetPosition(isWarmup: false, number: 1, count: 2), style: nil, target: Self.target(.external(80), 5)))
        live.log(item: 0, set: 2, reps: 5, loadKg: 80, rating: .orange, environment: Dock.environment, now: Dock.at(60))
        #expect(line(after: 61) == .restThenSet(SetPosition(isWarmup: false, number: 2, count: 2), style: nil))
        // The rest over by its clock, with nothing done.
        #expect(try line(after: 600) == .set(SetPosition(isWarmup: false, number: 2, count: 2), style: nil, target: target(0, 3)))
        live.log(item: 0, set: 3, reps: 5, loadKg: 80, rating: .orange, environment: Dock.environment, now: Dock.at(700))
        #expect(line(after: 701) == .restThenSet(SetPosition(isWarmup: false, isFast: true, number: 1, count: 2), style: nil))
        live.skip(item: 0, now: Dock.at(800))

        // A styled set says so, and only its first set's numbers.
        live.log(item: 1, set: 0, reps: 10, loadKg: 25, rating: nil, environment: Dock.environment, now: Dock.at(810))
        live.log(item: 1, set: 1, reps: 12, loadKg: 45, rating: .orange, environment: Dock.environment, now: Dock.at(820))
        let drop = SetPosition(isWarmup: false, number: 2, count: 2)
        #expect(line(after: 821) == .restThenSet(drop, style: .dropSet))
        live.endRest(now: Dock.at(830))
        #expect(live.items[1].sets[2].prescription.parts?.isEmpty == false)
        #expect(try line(after: 830) == .set(drop, style: .dropSet, target: target(1, 2)))

        // Cardio and a mobility test are said by what they are.
        live.log(item: 1, set: 2, reps: 12, loadKg: 45, rating: .orange, environment: Dock.environment, now: Dock.at(840))
        #expect(line(after: 841) == .restThenCardio)
        live.endRest(now: Dock.at(850))
        #expect(line(after: 850) == .cardio(Self.climb.summary))
        live.startRest(after: 1, environment: Dock.environment, now: Dock.at(850))
        live.skip(item: 2, now: Dock.at(860))
        live.endRest(now: Dock.at(860))
        #expect(line(after: 860) == .mobilityTest)
        live.startRest(after: 1, environment: Dock.environment, now: Dock.at(860))
        #expect(line(after: 861) == .restThenMobility)
        live.endRest(now: Dock.at(870))
        live.logMobility(item: 3, value: 2, painful: false, now: Dock.at(880))
        // The sauna is a set held for time.
        #expect(
            line(after: 880)
                == .set(
                    SetPosition(isWarmup: false, number: 1, count: 1), style: nil, target: SetLineFacts(amount: .duration(seconds: 900), parts: [])))
        live.logHeat(item: 4, minutes: 15, temperatureC: 85, rating: .orange, now: Dock.at(900))
        #expect(line(after: 900) == nil)
        #expect(Self.tape(live, after: 900).rows.map(\.line) == [.skipped, .done, .skipped, .done, .done])
    }

    @Test("A cardio piece that's done says what was done in it")
    func cardioDone() {
        var live = Dock.session([Self.cardio, Self.bench])
        live.logConditioning(item: 0, minutes: 18, averageHeartRate: nil, zoneMinutes: [:], now: Dock.at(1080))
        let row = Self.tape(live, after: 1080).rows[0]
        #expect(row.line == .cardio("18 min") && row.done && !row.current)
    }

    // MARK: The ticks

    @Test("Each set after the warm-ups is a tick: done with its rating, now, next while a rest runs, open or skipped")
    func ticks() {
        var live = Dock.session([Self.bench, Dock.curl()])
        func row(_ index: Int, after seconds: Double) -> TapeFacts.Row { Self.tape(live, after: seconds).rows[index] }
        // A warm-up in front is no tick's.
        #expect(row(0, after: 0).warmups == [false, false])
        #expect(row(0, after: 0).ticks == [.init(.open), .init(.open), .init(.open, fast: true), .init(.open, fast: true)])
        live.log(item: 0, set: 0, reps: 5, loadKg: 40, rating: nil, environment: Dock.environment, now: Dock.at(10))
        live.skipSet(item: 0, set: 1, now: Dock.at(10))
        live.endRest(now: Dock.at(10))
        #expect(row(0, after: 10).warmups == [true, true] && row(0, after: 10).ticks.map(\.state) == [.now, .open, .open, .open])
        live.log(item: 0, set: 2, reps: 5, loadKg: 80, rating: .green, environment: Dock.environment, now: Dock.at(20))
        #expect(row(0, after: 21).ticks.map(\.state) == [.done(.green), .next, .open, .open])
        #expect(row(1, after: 21).ticks.map(\.state) == [.open, .open] && !row(1, after: 21).current && !row(1, after: 21).done)
        live.log(item: 0, set: 3, reps: 5, loadKg: 80, rating: .red, environment: Dock.environment, now: Dock.at(200))
        live.log(item: 0, set: 4, reps: 3, loadKg: 62.5, rating: nil, environment: Dock.environment, now: Dock.at(300))
        live.skipSet(item: 0, set: 5, now: Dock.at(310))
        live.endRest(now: Dock.at(310))
        #expect(row(0, after: 310).ticks.map(\.state) == [.done(.green), .done(.red), .done(nil), .skipped])
        #expect(row(0, after: 310).done && row(1, after: 310).current)
        // An exercise skipped as a whole has its sets as they were.
        live.skip(item: 1, now: Dock.at(320))
        #expect(row(1, after: 320).ticks.map(\.state) == [.open, .open] && row(1, after: 320).done && row(1, after: 320).line == .skipped)
    }

    // MARK: The clock

    @Test("The rest after the set in front, the whole of the one being taken, and none after the last")
    func restAndDoneBy() {
        var live = Dock.session([Dock.item("cable-fly", [Dock.set(.working, 15, 12), Dock.set(.working, 15, 12)])])
        let before = Self.tape(live)
        #expect(!before.resting && before.restAfter == 90 && before.doneBy == live.timeline(now: Dock.at(0)).doneBy)
        #expect(before.rows[0].start == Dock.at(0))
        live.log(item: 0, set: 0, reps: 12, loadKg: 15, rating: .orange, environment: Dock.environment, now: Dock.at(60))
        live.extendRest(by: 15, now: Dock.at(70))
        let resting = Self.tape(live, after: 100)
        #expect(resting.resting && resting.restAfter == 105, "all of it, not what's left")
        #expect(resting.rows[0].start == nil, "it has begun")
        // Its time is up: the last set, with no rest after it.
        let last = Self.tape(live, after: 200)
        #expect(!last.resting && last.restAfter == nil && last.doneBy != nil)
        live.log(item: 0, set: 1, reps: 12, loadKg: 15, rating: .orange, environment: Dock.environment, now: Dock.at(210))
        let done = Self.tape(live, after: 210)
        #expect(done.restAfter == nil && done.doneBy == nil && done.rows.allSatisfy { $0.done && !$0.current })
    }

    @Test("A session past midnight goes on to the next day's hours")
    func pastMidnight() throws {
        let live = Dock.session([Self.bench, Dock.curl(), Dock.pulldown()])
        let midnight = Fixture.start.adding(days: 1).date()
        let now = midnight.addingTimeInterval(-10 * 60)
        let tape = TapeFacts.of(live, rest: nil, now: now, catalog: Fixture.catalog, unit: .kg, distance: .km)
        let starts = tape.rows.compactMap(\.start)
        #expect(starts.count == 3 && starts == starts.sorted() && starts[0] == now)
        let doneBy = try #require(tape.doneBy)
        #expect(now < midnight && doneBy > midnight)
        // As long as the same session is at six in the evening.
        #expect(try doneBy.timeIntervalSince(now) == #require(Self.tape(live).doneBy).timeIntervalSince(Dock.start))
    }

    // MARK: Over the name

    @Test("The assessment, a deload or the block's week, counted from 1, and the check-in beside it")
    func stage() {
        func heading(week: Int?, deload: Bool = false, assessment: Bool = false, checkIn: Bool = false) -> TapeFacts {
            let plan = SessionPlan(
                day: Fixture.start, title: "", mesocycleID: nil, dayID: nil, week: week, deload: deload, checkIn: checkIn, assessment: assessment,
                minimumEffectiveDose: false, items: [], notes: [], quests: [])
            return Self.tape(LiveSession(plan: plan, device: "Test", now: Dock.start))
        }
        #expect(heading(week: 1).stage == .week(2) && !heading(week: 1).checkIn)
        #expect(heading(week: 1, assessment: true).stage == .assessment && heading(week: 1, deload: true, assessment: true).stage == .assessment)
        #expect(heading(week: nil, deload: true, checkIn: true).stage == .deload && heading(week: nil, deload: true, checkIn: true).checkIn)
        #expect(heading(week: nil).stage == nil)
        // No exercises at all: nothing to do, and nothing to be done by.
        let empty = heading(week: 0)
        #expect(empty.rows.isEmpty && empty.restAfter == nil && empty.doneBy == nil)
    }
}
