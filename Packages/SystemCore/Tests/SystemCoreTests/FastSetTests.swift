import Foundation
import Testing

@testable import SystemCore

/// A strength block's fast sets: light, easy and quick, and nothing the rest of the app learns from.
@Suite("Fast sets")
struct FastSetTests {
    static let date = Date(timeIntervalSince1970: 1_800_000_000)

    static func set(_ kind: SetKind, _ kg: Double, _ reps: Int, rating: SetRating? = nil, at seconds: Double = 0) -> LoggedSet {
        LoggedSet(
            exerciseID: TestExercise.bench.id, date: date.addingTimeInterval(seconds), kind: kind, loadKg: kg, reps: reps, targetReps: reps,
            rating: rating, restBeforeSeconds: 90)
    }

    // MARK: Read by older builds

    /// The kinds a build from before fast sets knows, which it decoded strictly: a kind that isn't
    /// one of them failed the set, and the session with it.
    enum OlderKind: String, Codable {
        case warmup, working, findingWeight, repOut, deload
        var countsAsWork: Bool { self != .warmup }
    }

    struct OlderLoggedSet: Codable {
        var id: UUID
        var exerciseID: String
        var date: Date
        var kind: OlderKind
        var loadKg: Double
        var reps: Int
        var targetReps: Int?
        var rating: SetRating?
        var stoppedAtFormBreakdown: Bool
    }

    struct OlderPrescription: Codable {
        var kind: OlderKind
        var loadKg: Double?
        var targetReps: Int
        var targetRIR: Double
        var stopAtFormBreakdown: Bool
    }

    @Test("an older build reads a fast set as a warm-up, so it keeps the session and never lifts from it")
    func olderBuilds() throws {
        let logged = try JSONDecoder().decode(OlderLoggedSet.self, from: JSONEncoder().encode(Self.set(.fast, 70, 3)))
        #expect(logged.kind == .warmup && !logged.kind.countsAsWork && logged.loadKg == 70 && logged.reps == 3 && logged.rating == nil)
        let planned = SetPrescription(kind: .fast, loadKg: 70, targetReps: 3, targetRIR: 6)
        let read = try JSONDecoder().decode(OlderPrescription.self, from: JSONEncoder().encode(planned))
        #expect(read.kind == .warmup && read.loadKg == 70 && read.targetReps == 3)
        // Saved again by the older build it stays a warm-up here: no longer fast, and still not work.
        let back = try JSONDecoder().decode(LoggedSet.self, from: JSONEncoder().encode(logged))
        #expect(back.kind == .warmup && !back.kind.countsAsWork)
    }

    @Test("every kind comes back as it was saved, with everything else about the set", arguments: SetKind.allCases)
    func roundTrip(kind: SetKind) throws {
        let set = LoggedSet(
            id: UUID(), exerciseID: "bench", date: Self.date, kind: kind, loadKg: 70, reps: 3, targetReps: 4, rating: .orange, bodyweightKg: 80,
            stoppedAtFormBreakdown: true, restBeforeSeconds: 90, heartRatePeak: 150, heartRateDrop60: 20, seconds: 12, style: .restPause,
            parts: [SetPart(loadKg: 60, reps: 2)])
        #expect(try JSONDecoder().decode(LoggedSet.self, from: JSONEncoder().encode(set)) == set)
        let planned = SetPrescription(
            kind: kind, loadKg: 70, targetReps: 3, targetRIR: 2.5, stopAtFormBreakdown: true, seconds: 12, style: .dropSet,
            parts: [SetPart(loadKg: 60, reps: 2)])
        #expect(try JSONDecoder().decode(SetPrescription.self, from: JSONEncoder().encode(planned)) == planned)
        // Only a fast set has the extra word.
        let json = try #require(String(data: JSONEncoder().encode(set), encoding: .utf8))
        #expect(json.contains("fast") == (kind == .fast))
        #expect(json.contains("\"kind\":\"\(kind == .fast ? "warmup" : kind.rawValue)\""))
    }

    // MARK: Nothing learned from them

    /// Bench at 100 for three sets of 5, then two fast sets at 70, and the same session without them.
    static func session(fast: Bool, day: Double = 0) -> [LoggedSet] {
        let start = day * 86_400
        return (0..<3).map { set(.working, 100, 5, rating: .orange, at: start + Double($0) * 180) }
            + (fast ? (3..<5).map { set(.fast, 70, 3, at: start + Double($0) * 180) } : [])
    }

    @Test("they're not hard sets: no volume, no work, no failure, no fatigue")
    func notWork() {
        let fast = Self.set(.fast, 70, 3)
        #expect(!SetKind.fast.countsAsWork && fast.volumeSets == 0 && !fast.reachedFailure)
        #expect(SetPrescription(kind: .fast, loadKg: 70, targetReps: 3, targetRIR: 6).volumeSets == 0)
        let budget = FatigueBudget.cost(of: fast, exercise: TestExercise.bench)
        #expect(budget == .zero)
        #expect(SetKind.fast.label == "Fast")
    }

    @Test("the next weight, the estimate, the trust and the stalls are the same with them and without")
    func nothingLearned() {
        let trust = TrustState(experience: .intermediate)
        let plain = [0.0, 3, 7, 10, 14, 17, 21, 24].flatMap { Self.session(fast: false, day: $0) }
        let fast = [0.0, 3, 7, 10, 14, 17, 21, 24].flatMap { Self.session(fast: true, day: $0) }
        #expect(fast.count > plain.count)
        func context(_ history: [LoggedSet]) -> ProgressionContext {
            ProgressionContext(
                exercise: TestExercise.bench, increments: FixedIncrements(stepKg: 2.5), trust: trust,
                phase: NutritionPhase.assumedMaintenance.effects, bodyweightKg: 80, history: history)
        }
        #expect(Progression.anchoringWork(fast).count == plain.count)
        for target in [
            SlotTarget(sets: 3, repRange: RepRange(3, 6), targetRIR: 3),
            SlotTarget(sets: 3, repRange: RepRange(6, 10), targetRIR: 3, firstWeek: true),
            SlotTarget(sets: 3, repRange: RepRange(3, 6), targetRIR: 2, deload: true),
        ] {
            #expect(Progression.prescribe(target, context(fast)) == Progression.prescribe(target, context(plain)))
        }
        #expect(
            StrengthEstimator.current(fast, basis: .external, trust: trust) == StrengthEstimator.current(plain, basis: .external, trust: trust))
        #expect(
            Calibration.observations(sets: fast, exercise: TestExercise.bench).count
                == Calibration.observations(sets: plain, exercise: TestExercise.bench).count)
        let today = Day(Self.date).adding(days: 28)
        func stall(_ history: [LoggedSet]) -> StallReport? {
            Stalls.detect(
                context(history), sets: 3, repRange: RepRange(3, 6), today: today, phase: NutritionPhase.assumedMaintenance.effects, beatUp: false)
        }
        #expect(stall(fast) == stall(plain))
    }

    @Test("a lift only ever done fast has no weight to work from yet")
    func fastAloneAnchorsNothing() {
        #expect(Progression.anchoringWork([Self.set(.fast, 70, 3)]).isEmpty)
    }

    // MARK: A strength block's effort

    @Test("a strength block's main lifts stop four reps short at first and two at the end; everything else is as it was")
    func effort() {
        #expect((0..<5).map { Progression.strengthRIR(week: $0, of: 5) } == [4, 3.5, 3, 2.5, 2])
        #expect((0..<3).map { Progression.strengthRIR(week: $0, of: 3) } == [4, 3, 2])
        #expect(Progression.strengthRIR(week: 0, of: 1) == 3)
        #expect((0..<5).map { Progression.targetRIR(week: $0, of: 5) } == [3, 2.5, 2, 1, 0.5])
    }

    func next(_ rating: SetRating, rir: Double, strength: Bool = true, trust: TrustState = TrustState(experience: .intermediate)) -> SetAdjustment {
        Autoregulation.next(
            after: Self.set(.working, 80, 5, rating: rating), planned: SetPrescription(kind: .working, loadKg: 80, targetReps: 5, targetRIR: rir),
            context: Autoregulation.Context(
                exercise: TestExercise.bench, increments: FixedIncrements(stepKg: 2.5), trust: trust, repRange: RepRange(3, 6), hasSafeties: true,
                strength: strength))
    }

    @Test("Easy is what a strength block's early sets should feel like, so the weight stays; anywhere else it still goes up")
    func easyAsPlanned() {
        for trust in [TrustState(experience: .intermediate), TrustState(experience: .novice)] {
            for rir in [4, 3.5, 3] {
                let easy = next(.green, rir: rir, trust: trust)
                #expect(easy.kind == .hold && easy.next.loadKg == 80 && easy.next.targetReps == 5)
                #expect(easy.message == "Easy, as planned. Same again.")
            }
            // With fewer planned in hand, and in a size block whatever is planned.
            #expect((next(.green, rir: 2.5, trust: trust).next.loadKg ?? 0) > 80)
            #expect((next(.green, rir: 3, strength: false, trust: trust).next.loadKg ?? 0) > 80)
        }
    }

    @Test("a strength session that was all easy earns a step next time; one that wasn't goes by the estimate")
    func easySessionEarnsAStep() {
        func load(_ rating: SetRating, strength: Bool, firstWeek: Bool = false) -> Double? {
            let history = (0..<3).map { Self.set(.working, 80, 5, rating: rating, at: Double($0) * 180) }
            let target = SlotTarget(sets: 3, repRange: RepRange(3, 6), targetRIR: 3.5, firstWeek: firstWeek, strength: strength)
            let context = ProgressionContext(
                exercise: TestExercise.bench, increments: FixedIncrements(stepKg: 2.5), trust: TrustState(experience: .intermediate),
                phase: NutritionPhase.assumedMaintenance.effects, bodyweightKg: 80, history: history)
            return Progression.prescribe(target, context).sets.first?.loadKg
        }
        #expect(load(.green, strength: true) == 82.5)
        #expect(load(.orange, strength: true) == 80)
        #expect(load(.green, strength: false) == 80)
        // The first week is meant to be lighter than the last block's end, not than its own first session.
        #expect(load(.green, strength: true, firstWeek: true) == 80)
    }
}
