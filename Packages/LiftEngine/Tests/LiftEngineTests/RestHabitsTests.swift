import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// Rests that start at the lift's own and adapt to the person, shorter or longer, from what they log.
@Suite("Rests from how you rest")
struct RestHabitsTests {
    let start = Fixture.start.at(hour: 18, minute: 0)
    let bench = Fixture.catalog.resolve("barbell-bench-press")

    /// One session's work sets, `days` after the first: `reps` in turn, each after its rest in
    /// `rests`, the ones in `missed` rated a miss.
    func sets(
        _ id: String = "barbell-bench-press", day days: Int = 0, reps: [Int], target: Int = 8, rests: [Int], missed: Set<Int> = [],
        kind: SetKind = .working
    ) -> [LoggedSet] {
        var date = start.addingTimeInterval(Double(days) * 86_400)
        return reps.enumerated().map { i, count in
            let rest = i == 0 ? nil : rests[i - 1]
            if let rest { date = date.addingTimeInterval(TimeInterval(rest + 3 * count)) }
            return LoggedSet(
                exerciseID: id, date: date, kind: kind, loadKg: 60, reps: count, targetReps: missed.contains(i) ? target : min(target, count),
                rating: missed.contains(i) ? .red : .orange, restBeforeSeconds: rest.map { $0 + 3 * count })
        }
    }

    func learned(_ sets: [LoggedSet]) -> LearnedRest? {
        RestHabits.learned(history: ["barbell-bench-press": sets], catalog: Fixture.catalog)["barbell-bench-press"]
    }

    @Test("Moving on early with the reps there shortens the rest after one session, to the range's floor at most")
    func shorter() {
        #expect(learned(sets(reps: [8, 8, 8], rests: [100, 98])) == LearnedRest(lighter: 105), "rounded up to the quarter-minute")
        #expect(learned(sets(reps: [8, 8, 7], rests: [40, 45])) == LearnedRest(lighter: 90), "never under a heavy barbell lift's floor")
        #expect(learned(sets(reps: [8, 8, 8], rests: [112, 115])) == nil, "less than a step of the timer")
        #expect(learned(sets(reps: [8, 8], rests: [80])) == nil, "one rest isn't a habit")
        // Two sets a session: it takes two sessions.
        #expect(learned(sets(reps: [8, 8], rests: [95]) + sets(day: 7, reps: [8, 8], rests: [98])) == LearnedRest(lighter: 105))
        // Sets logged together after the fact weren't rested for.
        #expect(learned(sets(reps: [8, 8, 8, 8], rests: [0, 0, 0])) == nil)
    }

    @Test("A short rest that costs reps teaches nothing: the sets have to come close to the one before")
    func costly() {
        #expect(learned(sets(reps: [8, 6, 5], rests: [70, 70], missed: [1, 2])) == nil)
        // Aimed lower for the short rest and hit: still not close to 10.
        #expect(learned(sets(reps: [10, 7, 5], target: 10, rests: [60, 60])) == nil)
        // 10, then 9, then 8 is.
        #expect(learned(sets(reps: [10, 9, 8], target: 10, rests: [95, 100])) == LearnedRest(lighter: 105))
    }

    @Test("Resting long changes nothing; a full rest that two sets fall short after adds thirty seconds, to the range's top at most")
    func longer() {
        #expect(learned(sets(reps: [10, 10, 10], target: 10, rests: [300, 300])) == nil)
        let short = sets(reps: [8, 4, 1], rests: [125, 125], missed: [1, 2])
        #expect(learned(short) == LearnedRest(lighter: 150))
        // One set short in each of two sessions counts too.
        let once = { (day: Int) in sets(day: day, reps: [8, 8, 4], rests: [125, 125], missed: [2]) }
        #expect(learned(once(0)) == nil)
        #expect(learned(once(0) + once(7)) == LearnedRest(lighter: 150))
        // Falling a rep or two is fatigue, not the rest.
        #expect(learned(sets(reps: [8, 7, 6], rests: [125, 125], missed: [1, 2])) == nil)
        // At 2:30 now, the same rests aren't full ones any more.
        let again = { (day: Int, rest: Int) in sets(day: day, reps: [8, 4, 1], rests: [rest, rest], missed: [1, 2]) }
        #expect(learned(short + again(7, 125)) == LearnedRest(lighter: 150))
        #expect(learned(short + again(7, 155)) == LearnedRest(lighter: 180))
        #expect(learned(short + again(7, 155) + again(14, 185)) == LearnedRest(lighter: 180), "three minutes is the most")
    }

    @Test("Each role keeps its own range: a deadlift between two and four minutes, isolation work never past its own")
    func ranges() {
        func settles(_ id: String, reps: [Int], rest: (Int) -> Int, missed: Set<Int>, sessions: Int = 6) -> Int? {
            var history: [LoggedSet] = []
            var planned = Fixture.catalog.resolve(id).rest.hypertrophy
            for session in 0..<sessions {
                history += sets(id, day: 7 * session, reps: reps, rests: [rest(planned), rest(planned)], missed: missed)
                planned = RestHabits.rest(history, exercise: Fixture.catalog.resolve(id)).lighter ?? planned
            }
            return RestHabits.rest(history, exercise: Fixture.catalog.resolve(id)).lighter
        }
        let full = { (planned: Int) in planned + 5 }
        let hurried = { (planned: Int) in max(35, planned - 40) }
        #expect(settles("conventional-deadlift", reps: [8, 3, 1], rest: full, missed: [1, 2]) == 240)
        #expect(settles("conventional-deadlift", reps: [8, 8, 8], rest: hurried, missed: []) == 120)
        #expect(settles("barbell-rdl", reps: [8, 3, 1], rest: full, missed: [1, 2]) == 180)
        #expect(settles("barbell-rdl", reps: [8, 8, 8], rest: hurried, missed: []) == 90)
        #expect(settles("leg-press", reps: [8, 3, 1], rest: full, missed: [1, 2]) == 180)
        #expect(settles("leg-press", reps: [8, 8, 8], rest: hurried, missed: []) == 75)
        #expect(settles("cable-curl", reps: [12, 3, 1], rest: full, missed: [1, 2]) == nil)
        #expect(settles("cable-curl", reps: [12, 12, 12], rest: hurried, missed: []) == 45)
    }

    @Test("Sets of five or fewer learn apart from higher reps")
    func heavySetsApart() {
        let fives = sets(reps: [5, 5, 5], target: 5, rests: [95, 100])
        let eights = sets(day: 3, reps: [8, 4, 1], rests: [125, 125], missed: [1, 2])
        let both = learned(fives + eights)
        #expect(both == LearnedRest(heavy: 105, lighter: 150))
        #expect(both?.seconds(reps: 5) == 105 && both?.seconds(reps: 6) == 150)
    }

    @Test("A weight still being found teaches from the sets that kept it")
    func findingWeight() {
        var session = sets(reps: [8, 8, 8, 8], rests: [60, 95, 95], kind: .findingWeight)
        // The first was easy, so the weight went up: its short rest says nothing.
        session[0].loadKg = 40
        #expect(learned(session) == LearnedRest(lighter: 105))
        session[2].loadKg = 70
        session[3].loadKg = 80
        #expect(learned(session) == nil)
    }

    /// A lifter whose capacity comes back more slowly, or faster, than the plan assumes, over ten
    /// weeks of one lift: each set gets what their own recovery leaves, and a fast one skips ahead
    /// once they're ready. The rest settles where they need it and stays there.
    @Test("Over ten weeks the rest settles where the person's own recovery puts it", arguments: [(slow: true, 150...180), (slow: false, 90...90)])
    func settles(slow: Bool, expected: ClosedRange<Int>) {
        var history: [LoggedSet] = []
        var planned: [Int] = []
        for week in 0..<10 {
            let rest = RestHabits.rest(history, exercise: bench).lighter ?? 120
            planned.append(rest)
            let taken = slow ? rest + 5 : 85
            // What's left of the set before: slow needs about three minutes to have most of it back.
            let kept = slow ? 1 - 0.95 * exp(-Double(taken) / 110) : 0.95
            let first = 8.0 + 1
            let second = min(8, Int(first * kept) - 1)
            let third = min(8, Int(Double(second + 1) * kept) - 1)
            let reps = [8, max(1, second), max(1, third)]
            history += sets(
                day: 7 * week, reps: reps, rests: [taken, taken], missed: Set([1, 2].filter { reps[$0] < reps[$0 - 1] - 1 }))
        }
        #expect(expected.contains(planned.last ?? 0), "\(planned)")
        #expect(Set(planned.suffix(4)).count == 1, "it stops moving: \(planned)")
    }

    // MARK: Planned

    func context(_ profile: SharedProfile) -> PlanningContext {
        PlanningContext(
            catalog: Fixture.catalog, gym: Gym.preset(profile.equipment, unit: .kg), profile: profile, settings: LiftSettings(),
            trust: TrustState(experience: profile.experience), phase: .assumedMaintenance, life: LifeModeEffects(), history: [:], bodyweightKg: 80,
            enduranceScore: 10, sessionIndexInWeek: 0)
    }

    @Test(
        "Deadlifts are planned at three minutes and every other compound at two, however low the endurance score",
        arguments: [BlockKind.assessment, .standard])
    func startingRests(kind: BlockKind) {
        for goals in [[OutcomeGoal.stronger], [.leaner]] {
            let profile = Fixture.profile(goals: goals)
            var m = ProgramGenerator.generate(Fixture.input(profile, kind: kind))
            // A block stored before the rests changed still has the old ones.
            for d in m.days.indices {
                for b in m.days[d].blocks.indices {
                    for s in m.days[d].blocks[b].slots.indices
                    where Fixture.catalog.resolve(m.days[d].blocks[b].slots[s].exerciseID).restRole != .accessory {
                        m.days[d].blocks[b].slots[s].restSeconds = 180
                    }
                }
            }
            for day in m.days {
                for item in SessionPlanner.plan(day, of: m, on: Fixture.start, context: context(profile)).items where item.isStrength {
                    let exercise = Fixture.catalog.resolve(item.exerciseID)
                    switch exercise.restRole {
                    case .deadlift: #expect(item.rest.target == 180, "\(item.exerciseID)")
                    case .heavyCompound, .compound: #expect(item.rest.target == 120, "\(item.exerciseID)")
                    case .accessory: #expect(item.rest.target <= 90, "\(item.exerciseID)")
                    }
                }
            }
        }
    }

    @Test("A learned rest is the one planned, in the assessment too, and the plan says why", arguments: [BlockKind.assessment, .standard])
    func planned(kind: BlockKind) throws {
        let profile = Fixture.profile(minutes: 90)
        let m = ProgramGenerator.generate(Fixture.input(profile, kind: kind))
        let day = Fixture.start.adding(weeks: 1)
        var context = context(profile)
        let base = SessionPlanner.plan(m.days[0], of: m, on: day, context: context)
        let lifts = base.items.filter { $0.isStrength && Fixture.catalog.resolve($0.exerciseID).restRole == .heavyCompound }
        try #require(lifts.count >= 2)
        context.learnedRests = [
            lifts[0].exerciseID: LearnedRest(heavy: 90, lighter: 90), lifts[1].exerciseID: LearnedRest(heavy: 150, lighter: 150),
        ]
        let plan = SessionPlanner.plan(m.days[0], of: m, on: day, context: context)
        func rest(_ id: String) -> Int? { plan.items.first { $0.exerciseID == id }?.rest.target }
        #expect(rest(lifts[0].exerciseID) == 90)
        #expect(rest(lifts[1].exerciseID) == 150)
        #expect(plan.notes.contains { $0.hasPrefix("Shorter rests on \(Fixture.catalog.resolve(lifts[0].exerciseID).name):") })
        #expect(plan.notes.contains { $0.hasPrefix("Longer rests on \(Fixture.catalog.resolve(lifts[1].exerciseID).name):") })
        #expect(!base.notes.contains { $0.contains("rests on") })
    }
}
