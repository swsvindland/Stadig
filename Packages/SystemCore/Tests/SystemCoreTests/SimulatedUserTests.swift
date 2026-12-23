import Foundation
import Testing

@testable import SystemCore

/// The progression, fatigue and trust logic is the product. These run simulated people through
/// many weeks with the real code and check the system ends up believing the right things.
@Suite("Simulated users")
struct SimulatedUserTests {
    static let slots = [
        TrainingSimulation.Slot(exercise: .chestPress, increments: FixedIncrements(stepKg: 5), sets: 3, repRange: RepRange(8, 12)),
        TrainingSimulation.Slot(exercise: .bench, increments: FixedIncrements(stepKg: 2.5), sets: 3, repRange: RepRange(5, 8)),
        TrainingSimulation.Slot(exercise: .legExtension, increments: FixedIncrements(stepKg: 5), sets: 3, repRange: RepRange(10, 15)),
    ]

    @Test("An honest novice earns trust and the estimates track reality")
    func honestNovice() {
        var sim = TrainingSimulation(lifter: .honestNovice, slots: Self.slots)
        sim.run(weeks: 12)
        let lifter = SimulatedLifter.honestNovice
        #expect(sim.trust.score > lifter.experience.startingTrust + 0.2, "trust \(sim.trust.score)")
        #expect(abs(sim.trust.bias) < 1)
        for exercise in [TestExercise.chestPress, .bench] {
            let truth = lifter.trueE1RM(exercise.id, week: 12)
            let estimate = sim.estimate(exercise) ?? 0
            #expect(abs(estimate / truth - 1) < 0.12, "\(exercise.name): estimate \(estimate) vs true \(truth)")
            #expect((sim.lastWorkingLoad(exercise) ?? 0) > (sim.firstWorkingLoad(exercise) ?? .infinity), "\(exercise.name) loads should rise")
        }
    }

    @Test("A sandbagger is caught early, and objective tests still find their real strength")
    func sandbagger() {
        var sim = TrainingSimulation(lifter: .sandbagger, slots: Self.slots)
        var honest = TrainingSimulation(lifter: .honestNovice, slots: Self.slots)
        sim.run(weeks: 1)
        honest.run(weeks: 1)
        // The first rep-outs expose the sandbagging.
        #expect(sim.trust.bias > 0.8, "bias \(sim.trust.bias)")
        #expect(sim.trust.score < honest.trust.score, "sandbagger \(sim.trust.score) vs honest \(honest.trust.score)")
        // Low trust means verification pushes.
        #expect(sim.adjustments.contains(.verify))

        sim.run(weeks: 11, from: 1)
        honest.run(weeks: 11, from: 1)
        #expect(sim.trust.score < honest.trust.score)
        #expect(sim.trust.bias > 0)
        let lifter = SimulatedLifter.sandbagger
        // Machine rep-outs pin the estimates despite the ratings.
        for exercise in [TestExercise.chestPress, .legExtension] {
            let truth = lifter.trueE1RM(exercise.id, week: 12)
            let estimate = sim.estimate(exercise) ?? 0
            #expect(abs(estimate / truth - 1) < 0.1, "\(exercise.name): estimate \(estimate) vs true \(truth)")
        }
        // Free weights for a low-trust novice get no failure tests, only controlled pushes, so the
        // estimate stays conservative but in range.
        let truth = lifter.trueE1RM(TestExercise.bench.id, week: 12)
        let bench = sim.estimate(.bench) ?? 0
        #expect(bench / truth > 0.8 && bench < truth, "bench estimate \(bench) vs true \(truth)")
    }

    @Test("An overconfident veteran loses trust and gets conservative estimates")
    func overconfident() {
        var sim = TrainingSimulation(lifter: .overconfident, slots: Self.slots)
        sim.run(weeks: 10)
        let lifter = SimulatedLifter.overconfident
        #expect(sim.trust.score < lifter.experience.startingTrust - 0.1, "trust \(sim.trust.score)")
        #expect(sim.trust.bias < -0.5, "bias \(sim.trust.bias)")
        let truth = lifter.trueE1RM(TestExercise.bench.id, week: 10)
        let estimate = sim.estimate(.bench) ?? 0
        #expect(estimate < truth * 1.08, "estimate \(estimate) shouldn't run ahead of true \(truth)")
    }

    @Test("A plateaued veteran's stall is found, and read by phase")
    func plateaued() {
        var sim = TrainingSimulation(lifter: .plateaued, slots: [Self.slots[1]])
        sim.assessmentWeeks = 2
        sim.run(weeks: 9)
        let today = sim.startDate.adding(weeks: 9)
        let context = ProgressionContext(
            exercise: TestExercise.bench, increments: FixedIncrements(stepKg: 2.5), trust: sim.trust,
            phase: NutritionPhase.assumedMaintenance.effects, bodyweightKg: 80,
            history: sim.history[TestExercise.bench.id] ?? [])
        let maintenance = Stalls.detect(
            context, sets: 3, repRange: RepRange(5, 8), today: today,
            phase: NutritionPhase.assumedMaintenance.effects, beatUp: false)
        #expect(maintenance?.reading == .programming, "\(String(describing: maintenance))")
        #expect((maintenance?.weeks ?? 0) >= 3)
        #expect(maintenance?.suggestion?.loadKg != nil)
        let cut = Stalls.detect(
            context, sets: 3, repRange: RepRange(5, 8), today: today,
            phase: NutritionPhase(kind: .cut, source: .macroTrack).effects, beatUp: false)
        #expect(cut?.reading == .expectedInDeficit)
        let beatUp = Stalls.detect(
            context, sets: 3, repRange: RepRange(5, 8), today: today,
            phase: NutritionPhase.assumedMaintenance.effects, beatUp: true)
        #expect(beatUp?.reading == .recovery)
    }

    @Test("A growing lifter is not reported as stalled")
    func noFalseStall() {
        var sim = TrainingSimulation(lifter: .honestNovice, slots: [Self.slots[1]])
        sim.run(weeks: 9)
        let context = ProgressionContext(
            exercise: TestExercise.bench, increments: FixedIncrements(stepKg: 2.5), trust: sim.trust,
            phase: NutritionPhase.assumedMaintenance.effects, bodyweightKg: 80,
            history: sim.history[TestExercise.bench.id] ?? [])
        let stall = Stalls.detect(
            context, sets: 3, repRange: RepRange(5, 8), today: sim.startDate.adding(weeks: 9),
            phase: NutritionPhase.assumedMaintenance.effects, beatUp: false)
        #expect(stall == nil, "\(String(describing: stall))")
    }

    @Test("Reps that fall set to set at the same weight are fatigue, not misses or overconfidence")
    func fallingRepsStillProgress() {
        // The leg extension's 10 kg steps are coarse at its weight, so it climbs reps instead.
        let slots = [
            Self.slots[0], Self.slots[1],
            TrainingSimulation.Slot(exercise: .legExtension, increments: FixedIncrements(stepKg: 10), sets: 3, repRange: RepRange(10, 15)),
        ]
        var sim = TrainingSimulation(lifter: .realFatigue, slots: slots)
        sim.run(weeks: 12)
        let lifter = SimulatedLifter.realFatigue
        // Holding the weight with every set the same reps made about a third of all sets misses,
        // and read this honest lifter as overconfident (bias −0.7, trust barely above where it started).
        let sets = slots.flatMap { sim.history[$0.exercise.id] ?? [] }
        let misses = sets.filter { $0.rating == .red }.count
        #expect(Double(misses) < Double(sets.count) * 0.25, "\(misses) misses in \(sets.count) sets")
        #expect(sim.trust.score > lifter.experience.startingTrust + 0.15, "trust \(sim.trust.score)")
        #expect(abs(sim.trust.bias) < 0.5, "bias \(sim.trust.bias)")
        for slot in slots {
            let truth = lifter.trueE1RM(slot.exercise.id, week: 12)
            let estimate = sim.estimate(slot.exercise) ?? 0
            #expect(abs(estimate / truth - 1) < 0.12, "\(slot.exercise.name): estimate \(estimate) vs true \(truth)")
        }
        // Fine steps raise the weight; the coarse leg extension raises the weight or the reps.
        for exercise in [TestExercise.chestPress, .bench] {
            #expect((sim.lastWorkingLoad(exercise) ?? 0) > (sim.firstWorkingLoad(exercise) ?? .infinity), "\(exercise.name) loads should rise")
        }
        let legs = (sim.history[TestExercise.legExtension.id] ?? []).filter { $0.kind == .working }
        let early = legs.prefix(6).map { OneRepMax.epley($0.loadKg, reps: $0.reps) }.max() ?? 0
        let late = legs.suffix(6).map { OneRepMax.epley($0.loadKg, reps: $0.reps) }.max() ?? 0
        #expect(late > early * 1.05, "leg extension \(early) → \(late)")
    }

    @Test("Strength and size blocks take turns: the reps change block to block and the lifter still progresses")
    func alternatingBlocks() {
        // The assessment's in-between range, then size, strength and size again, on the bench only:
        // accessories keep their hypertrophy ranges whatever the block.
        func slots(_ bench: [RepRange]) -> [TrainingSimulation.Slot] {
            [
                Self.slots[0],
                TrainingSimulation.Slot(
                    exercise: .bench, increments: FixedIncrements(stepKg: 2.5), sets: 3, repRange: RepRange(5, 8), blockRanges: bench),
                Self.slots[2],
            ]
        }
        var sim = TrainingSimulation(lifter: .realFatigue, slots: slots([RepRange(5, 8), RepRange(6, 10), RepRange(3, 6), RepRange(6, 10)]))
        sim.run(weeks: 24)
        let lifter = SimulatedLifter.realFatigue
        let bench = sim.history[TestExercise.bench.id] ?? []
        let sessions = Dictionary(grouping: bench) { sim.startDate.days(until: Day($0.date)) / 7 }
        func block(_ week: Int) -> Int { week / (sim.loadingWeeks + 1) }
        let loading = sessions.filter { $0.key % (sim.loadingWeeks + 1) != sim.loadingWeeks }

        // Every session aims for the middle of its block's range: 7, then 8, 5 and 8.
        for (week, sets) in loading {
            let first = sets.first { $0.kind == .working || $0.kind == .findingWeight }
            #expect(first?.targetReps == [7, 8, 5, 8][block(week)], "week \(week): \(String(describing: first))")
        }
        func peak(_ index: Int) -> Double {
            loading.filter { block($0.key) == index }.flatMap(\.value).filter { $0.kind == .working }.map(\.loadKg).max() ?? 0
        }
        // The strength block goes heavier than the size block before it, and the next size block
        // starts lighter instead of within a step of the strength block's heaviest, without a miss.
        #expect(peak(2) > peak(1) + 5, "strength \(peak(2)) vs size \(peak(1))")
        let restart = (sessions[18] ?? []).first { $0.kind == .working }
        #expect((restart?.loadKg ?? .infinity) < peak(2) - 2.5 * 2, "\(String(describing: restart)) after \(peak(2))")
        #expect(restart?.rating != .red)
        // Size block to size block, the weights still climb.
        #expect(peak(3) > peak(1), "\(peak(1)) → \(peak(3))")
        let truth = lifter.trueE1RM(TestExercise.bench.id, week: 24)
        let estimate = sim.estimate(.bench) ?? 0
        #expect(abs(estimate / truth - 1) < 0.12, "estimate \(estimate) vs true \(truth)")

        // Taking turns leaves calibration where a size range throughout does. (At size reps this
        // lifter's bench pushes after an easy set come up a little short, so both read slightly
        // overconfident; trust still rises.)
        var size = TrainingSimulation(lifter: .realFatigue, slots: slots([RepRange(5, 8), RepRange(6, 10)]))
        size.run(weeks: 24)
        #expect(sim.trust.score > lifter.experience.startingTrust + 0.1, "trust \(sim.trust.score)")
        #expect(abs(sim.trust.bias - size.trust.bias) < 0.15, "bias \(sim.trust.bias) vs \(size.trust.bias) at size reps throughout")
        let sets = sim.slots.flatMap { sim.history[$0.exercise.id] ?? [] }
        #expect(Double(sets.filter { $0.rating == .red }.count) < Double(sets.count) * 0.2)
    }

    /// A bench through the assessment, a size block, a strength block and a size block again, the
    /// strength block at the effort it has (`strength`) or a size block's, with or without fast sets.
    static func throughAStrengthBlock(_ lifter: SimulatedLifter, perWeek: Int, strength: Bool, fastSets: Int = 0) -> TrainingSimulation {
        let bench = TrainingSimulation.Slot(
            exercise: .bench, increments: FixedIncrements(stepKg: 2.5), sets: 3, repRange: RepRange(5, 8),
            blockRanges: [RepRange(5, 8), RepRange(6, 10), RepRange(3, 6), RepRange(6, 10)], strengthBlocks: strength ? [2] : [], fastSets: fastSets)
        var sim = TrainingSimulation(lifter: lifter, slots: [slots[0], bench, slots[2]])
        sim.sessionsPerWeek = perWeek
        sim.run(weeks: 24)
        return sim
    }

    static let everyone: [SimulatedLifter] = [.honestNovice, .realFatigue, .sandbagger, .overconfident, .plateaued]

    @Test("Stopping further from failure in a strength block costs no progress, and fewer reps are missed", arguments: [1, 3])
    func strengthBlockEffort(perWeek: Int) {
        var misses = (before: 0, now: 0)
        for lifter in Self.everyone {
            let label = "\(lifter.name), \(perWeek) a week"
            let before = Self.throughAStrengthBlock(lifter, perWeek: perWeek, strength: false)
            let now = Self.throughAStrengthBlock(lifter, perWeek: perWeek, strength: true)
            /// The block's loading weeks, each its work sets in order.
            func weeks(_ sim: TrainingSimulation) -> [[LoggedSet]] {
                let work = (sim.history[TestExercise.bench.id] ?? []).filter(\.kind.countsAsWork)
                return (12..<17).map { week in work.filter { sim.startDate.days(until: Day($0.date)) / 7 == week } }
            }
            let tops = weeks(now).map { $0.map(\.loadKg).max() ?? 0 }
            let old = weeks(before).map { $0.map(\.loadKg).max() ?? 0 }
            // Lighter at first, up every week or level, and at the end within a step of what going to failure reached.
            #expect(tops[0] < old[0], "\(label): \(tops) against \(old)")
            #expect(zip(tops, tops.dropFirst()).allSatisfy { $0 <= $1 }, "\(label): \(tops)")
            #expect(tops[4] >= old[4] - 2.5, "\(label): \(tops) against \(old)")
            // The first weeks really do stop short: no set of the first session near failure.
            #expect(weeks(now)[0].allSatisfy { $0.rating == .green }, "\(label)")
            // A block later the estimate is where it was or better.
            #expect((now.estimate(.bench) ?? 0) >= (before.estimate(.bench) ?? 0) * 0.995, "\(label)")
            misses.before += weeks(before).joined().count { $0.rating == .red }
            misses.now += weeks(now).joined().count { $0.rating == .red }
        }
        #expect(misses.now < misses.before, "\(misses)")
    }

    @Test("Fast sets change nothing: the same sets, weights, estimates and trust with them as without", arguments: [1, 3])
    func fastSetsChangeNothing(perWeek: Int) {
        for lifter in Self.everyone {
            let plain = Self.throughAStrengthBlock(lifter, perWeek: perWeek, strength: true)
            let fast = Self.throughAStrengthBlock(lifter, perWeek: perWeek, strength: true, fastSets: 2)
            let sets = fast.history[TestExercise.bench.id] ?? []
            #expect(sets.count { $0.kind == .fast } == 2 * perWeek * 5)
            #expect(fast.prescriptions == plain.prescriptions, "\(lifter.name)")
            #expect(fast.trust == plain.trust && fast.estimate(.bench) == plain.estimate(.bench), "\(lifter.name)")
        }
    }

    @Test("Free-weight rep-outs are only offered to lifters who've earned them")
    func failureTiers() {
        let novice = TrustState(experience: .novice)
        #expect(FailurePolicy.allowsRepOut(TestExercise.chestPress, trust: novice, experience: .novice, hasSafeties: false))
        #expect(!FailurePolicy.allowsRepOut(TestExercise.bench, trust: novice, experience: .novice, hasSafeties: true))
        #expect(
            FailurePolicy.allowsRepOut(TestExercise.bench, trust: TrustState(experience: .experienced), experience: .experienced, hasSafeties: true))
        #expect(
            !FailurePolicy.allowsRepOut(TestExercise.bench, trust: TrustState(experience: .experienced), experience: .experienced, hasSafeties: false)
        )
        // Deadlifts can fail safely without pins, but low-trust lifters stop at form breakdown.
        #expect(
            FailurePolicy.allowsRepOut(
                TestExercise.deadlift, trust: TrustState(experience: .experienced), experience: .experienced, hasSafeties: false))
        #expect(FailurePolicy.stopAtFormBreakdown(TestExercise.deadlift, trust: TrustState(experience: .experienced)))
        #expect(!FailurePolicy.stopAtFormBreakdown(TestExercise.chestPress, trust: novice))
    }
}
