import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore
import Testing

@testable import LiftTrack

/// The words the scoreboard and its tape make of LiftEngine's facts (`BoardFacts`, `TapeFacts`), through a session of one exercise of
/// each kind. The strings are as the screens said them before the facts moved there; Android's `BoardTextTest` holds its own to the same.
@MainActor
@Suite("The scoreboard's words")
struct ScoreboardTests {
    static let start = Date(timeIntervalSince1970: 1_792_000_000)
    static let catalog = ExerciseCatalog()
    static let gym = Gym.preset(.fullGym, unit: .kg)
    static let environment = SessionEnvironment(
        catalog: catalog, gym: gym, trust: TrustState(experience: .experienced), phase: NutritionPhase.assumedMaintenance.effects,
        bodyweightKg: 80, history: [:], enduranceScore: 50, heartRateGuidedRest: false)

    static func set(_ kind: SetKind, _ kg: Double?, _ reps: Int, seconds: Int? = nil, style: SetStyle? = nil) -> SetPrescription {
        SetPrescription(kind: kind, loadKg: kg, targetReps: reps, targetRIR: 1, seconds: seconds, style: style)
    }

    static func item(
        _ id: String, _ block: SessionBlockKind, _ role: SlotRole, _ sets: [SetPrescription], conditioning: ConditioningPlan? = nil
    ) -> PlannedItem {
        PlannedItem(
            slotID: UUID(), block: block, exerciseID: id, role: role, sets: sets, repRange: RepRange(5, 8),
            rest: RestPlan(target: 90, minimum: 0, heartRateGuided: false), conditioning: conditioning)
    }

    static func session(week: Int? = 1, checkIn: Bool = false) -> LiveSession {
        let bench = item(
            "barbell-bench-press", .main, .main,
            [set(.warmup, 40, 5), set(.working, 72.5, 8), set(.working, 72.5, 8), set(.fast, 50, 3), set(.fast, 50, 3)])
        let curl = item(
            "seated-leg-curl", .accessory, .accessory, [set(.working, 45, 12), set(.repOut, 45, 12), set(.working, 45, 12, style: .dropSet)])
        let climb = item(
            "stairmaster-zone-2", .conditioning, .conditioning, [set(.working, nil, 1, seconds: 1200)],
            conditioning: ConditioningPlan(minutes: 20, zones: 2...2, style: .steady))
        let plan = SessionPlan(
            day: Day(year: 2026, month: 10, day: 14), title: "Upper A", mesocycleID: nil, dayID: nil, week: week, deload: false, checkIn: checkIn,
            assessment: false, minimumEffectiveDose: false,
            items: [
                bench, curl, item("plank", .accessory, .accessory, [set(.working, nil, 1, seconds: 45), set(.working, nil, 1, seconds: 45)]), climb,
                item(MobilityTest.hip9090.exerciseID, .cooldown, .mobility, [set(.working, nil, 10)]),
                item("couch-stretch", .cooldown, .mobility, [set(.working, nil, 1, seconds: 90)]),
            ], notes: [], quests: [])
        return LiveSession(plan: plan, device: "Test", now: start)
    }

    static func tape(_ live: LiveSession, at seconds: Double, unit: WeightUnit = .kg) -> [String] {
        let now = start.addingTimeInterval(seconds)
        let tape = TapeFacts.of(live, rest: live.activeRest(now: now), now: now, catalog: catalog, unit: unit, distance: .km)
        return tape.rows.map { SessionTape.words($0.line, unit: unit) }
    }

    /// The board's words for the set in front of you: over the name, where the set is, what it asks for, and the bar.
    static func board(_ live: LiveSession, loadKg: Double, timing: Bool = false) throws -> [String] {
        let (index, set) = try #require(live.current)
        let exercise = catalog.resolve(live.items[index].exerciseID)
        let kind = try #require(FloorSet(current: live, catalog: catalog))
        let facts = BoardFacts.of(
            live, item: index, set: set, kind: kind, exercise: exercise, loadKg: loadKg, timing: timing, increments: gym.increments(for: exercise),
            lastTime: { _ in nil })
        return [BoardSet.eyebrow(facts), facts.block?.label ?? facts.place.title, BoardSet.words(facts.prompt)]
            + (facts.plates.map { [$0.sideWords, $0.list] } ?? [])
    }

    @Test("Through a session")
    func throughASession() throws {
        var live = Self.session()
        var clock = 0.0
        func log(_ reps: Int, _ rating: SetRating? = nil) throws {
            let (item, set) = try #require(live.current)
            clock += 10
            _ = live.log(
                item: item, set: set, reps: reps, loadKg: nil, rating: rating, environment: Self.environment,
                now: Self.start.addingTimeInterval(clock))
        }
        // A set still to do is fitted to the one before it, so its numbers are the session's by then.
        func target(_ item: Int, _ set: Int) throws -> String {
            let prescription = live.items[item].sets[set].prescription
            return "\(Format.number(try #require(prescription.loadKg), digits: 2)) kg × \(prescription.targetReps)"
        }
        func rested() {
            clock += 1
            live.endRest(now: Self.start.addingTimeInterval(clock))
        }

        #expect(
            Self.tape(live, at: 0) == [
                "Warm-up 1 of 1 · 40 kg × 5", "3 × 12, then a drop set · 45 kg", "2 × 45 s", "20 min · steady", "Mobility", "Mobility",
            ])
        #expect(
            try Self.board(live, loadKg: 40)
                == ["Main lifts · Chest · Exercise 1 of 6", "Warm-up 1 of 1", "Warm-up: log it when it's done", "10 kg a side", "10 · bar 20"])
        try log(5)
        #expect(Self.tape(live, at: clock)[0] == "Rest, then set 1 of 2")
        rested()
        #expect(Self.tape(live, at: clock)[0] == "Set 1 of 2 · 72.5 kg × 8")
        #expect(Self.tape(live, at: clock, unit: .lb)[0] == "Set 1 of 2 · 159.84 lb × 8")
        #expect(
            try Self.board(live, loadKg: 72.5)
                == ["Main lifts · Chest · Exercise 1 of 6", "Set 1 of 2", "How did it feel?", "26.25 kg a side", "25 + 1.25 · bar 20"])
        try log(8, .orange)
        rested()
        try log(8, .orange)
        #expect(Self.tape(live, at: clock)[0] == "Rest, then fast 1 of 2")
        rested()
        #expect(try Self.tape(live, at: clock)[0] == "Fast 1 of 2 · \(target(0, 3))")
        #expect(try Self.board(live, loadKg: 50)[2] == "Lift it as fast as you can with good form. It should feel easy.")
        live.skip(item: 0, now: Self.start.addingTimeInterval(clock))
        #expect(Self.tape(live, at: clock)[0] == "Skipped", "its work is done, but the fast sets were left out")
        #expect(
            try Self.board(live, loadKg: 45) == ["Drop set · Hamstrings · Exercise 2 of 6", "Set 1 of 3", "How did it feel?"])
        try log(12, .orange)
        rested()
        #expect(try Self.board(live, loadKg: 45)[2] == "As many as you can")
        try log(12)
        #expect(Self.tape(live, at: clock)[1] == "Rest, then set 3 of 3 · Drop set")
        rested()
        #expect(try Self.tape(live, at: clock)[1] == "Set 3 of 3 · Drop set · \(target(1, 2))")
        try log(12, .orange)
        rested()
        #expect(Self.tape(live, at: clock)[1] == "Done" && Self.tape(live, at: clock)[2] == "Set 1 of 2 · 45 s")
        #expect(try Self.board(live, loadKg: 0)[2] == "Hold for 45 s" && Self.board(live, loadKg: 0, timing: true)[2] == "Holding")
        live.skip(item: 2, now: Self.start.addingTimeInterval(clock))
        #expect(Self.tape(live, at: clock)[2] == "Skipped" && Self.tape(live, at: clock)[3] == "20 min · steady")
        live.startRest(after: 1, environment: Self.environment, now: Self.start.addingTimeInterval(clock))
        #expect(Self.tape(live, at: clock)[3] == "Rest, then cardio")
        live.skip(item: 3, now: Self.start.addingTimeInterval(clock))
        rested()
        #expect(Self.tape(live, at: clock)[4] == "Mobility test")
        live.startRest(after: 1, environment: Self.environment, now: Self.start.addingTimeInterval(clock))
        #expect(Self.tape(live, at: clock)[4] == "Rest, then mobility")
        live.skip(item: 4, now: Self.start.addingTimeInterval(clock))
        rested()
        #expect(try Self.board(live, loadKg: 0) == ["Mobility · Exercise 6 of 6", "Mobility", "Hold for 1:30"])
    }

    @Test("Over the session's name")
    func overTheName() {
        func eyebrow(_ live: LiveSession) -> String {
            SessionTape.eyebrow(TapeFacts.of(live, rest: nil, now: Self.start, catalog: Self.catalog, unit: .kg, distance: .km))
        }
        #expect(eyebrow(Self.session()) == "Block week 2" && eyebrow(Self.session(checkIn: true)) == "Block week 2 · Check-in")
        #expect(eyebrow(Self.session(week: nil)) == "Today")
        var live = Self.session(week: nil, checkIn: true)
        live.plan.deload = true
        #expect(eyebrow(live) == "Deload · Check-in")
        live.plan.assessment = true
        #expect(eyebrow(live) == "Assessment · Check-in")
    }
}
