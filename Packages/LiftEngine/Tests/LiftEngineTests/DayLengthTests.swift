import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// A session under an hour comes in under its length, whoever it's for and whatever they lift.
@Suite("A short session keeps to its length")
struct DayLengthTests {
    static let goals: [[OutcomeGoal]] = [[.stronger], [.biggerAndStronger], [.fitter], [.moreMobile], [.leaner, .moreMobile, .biggerAndStronger]]

    func context(_ profile: SharedProfile, history: [String: [LoggedSet]] = [:]) -> PlanningContext {
        PlanningContext(
            catalog: Fixture.catalog, gym: Gym.preset(profile.equipment, unit: .lb), profile: profile, settings: LiftSettings(),
            trust: TrustState(experience: profile.experience), phase: .assumedMaintenance, life: LifeModeEffects(), history: history,
            bodyweightKg: 84, enduranceScore: nil, sessionIndexInWeek: 0)
    }

    /// Two sessions of everything in the block at weights a strong lifter has, heavier than any first
    /// guess: the most warm-ups there are.
    func strong(_ m: Mesocycle) -> [String: [LoggedSet]] {
        var history: [String: [LoggedSet]] = [:]
        for slot in m.days.flatMap(\.strengthSlots) {
            let reps = slot.repRange.middle
            let guess = StartingLoad.estimate(
                Fixture.catalog.resolve(slot.exerciseID), reps: reps, bodyweightKg: 100, sex: .male, experience: .experienced)
            history[slot.exerciseID] = [-9, -2].flatMap { day in
                (0..<3).map { set in
                    LoggedSet(
                        exerciseID: slot.exerciseID,
                        date: Fixture.start.adding(days: day).at(hour: 18, minute: 0).addingTimeInterval(Double(set) * 180), kind: .working,
                        loadKg: (guess ?? 20) * 1.2, reps: reps, targetReps: reps, rating: .orange)
                }
            }
        }
        return history
    }

    @Test("No 30 or 45 minute day is planned past its length, in any week, for a beginner's weights or a strong lifter's", arguments: [30, 45])
    func noDayRunsOver(minutes: Int) {
        for experience in TrainingExperience.allCases {
            for days in 2...6 {
                for kind in [BlockKind.assessment, .standard] {
                    for goals in Self.goals {
                        let profile = Fixture.profile(days: days, minutes: minutes, goals: goals, experience: experience)
                        let m = ProgramGenerator.generate(Fixture.input(profile, kind: kind))
                        let label = "\(experience), \(days) days, \(kind), \(goals)"
                        for history in [[:], strong(m)] {
                            for week in [0, m.block.loadingWeeks - 1] {
                                for day in m.days {
                                    let plan = SessionPlanner.plan(
                                        day, of: m, on: m.block.start.adding(weeks: week), context: context(profile, history: history))
                                    #expect(
                                        plan.estimatedMinutes <= minutes,
                                        "\(label), week \(week + 1), \(day.name): \(plan.estimatedMinutes) min\(history.isEmpty ? "" : ", strong")")
                                    // Never a lone set: a styled one stands for two.
                                    #expect(
                                        plan.items.filter(\.isStrength).allSatisfy { SetStyles.straight($0.workSets).count >= 2 },
                                        "\(label), week \(week + 1), \(day.name)")
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    @Test("What comes off first: accessories' spare sets, a main lift's extra ones, an accessory whole, then a main lift's third")
    func orderOfCuts() throws {
        func slot(_ id: String, _ role: SlotRole, _ sets: [Int]) -> SlotPlan {
            SlotPlan(exerciseID: id, role: role, sets: sets, repRange: RepRange(6, 10), restSeconds: 120)
        }
        let squat = slot("barbell-back-squat", .main, [3, 4])
        let bench = slot("barbell-bench-press", .main, [3])
        let press = slot("barbell-overhead-press", .accessory, [2, 3])
        let curl = slot("cable-curl", .accessory, [3, 3])
        var day = PlannedDay(
            name: "Full body", focus: .full,
            blocks: [
                SessionBlockPlan(kind: .main, minutes: 20, slots: [squat, bench]),
                SessionBlockPlan(kind: .accessory, minutes: 10, slots: [press, curl]),
            ])
        let whole = day
        // The press is the week's only one of its kind, so it loses sets and not its place.
        let kept = DayTrim.kept(in: day, of: [day], catalog: Fixture.catalog)
        #expect(kept == [press.id])
        var cuts: [DayTrim.Cut] = []
        while let cut = DayTrim.next(day, week: 1, kept: kept) {
            cuts.append(cut)
            day = DayTrim.applying(cut, to: day, week: 1)
        }
        #expect(cuts == [.set(curl.id), .set(press.id), .set(squat.id), .lift(curl.id), .set(bench.id), .set(squat.id)])
        // Only that week's sets.
        #expect(day.slots.map { $0.sets(week: 0) } == [3, 3, 2])
        #expect(day.slots.map { $0.sets(week: 1) } == [2, 2, 2])
        let note = try #require(DayTrim.note(cuts, day: whole, minutes: 30, catalog: Fixture.catalog))
        #expect(
            note
                == "To fit your 30 minutes with today's warm-ups and rests: fewer sets on Overhead Press, Barbell Back Squat and "
                + "Barbell Bench Press, and no Cable Curl.")
    }

    @Test("at a strong lifter's warm-ups a day loses sets before the week's only work for a lift, however the app asks for it")
    func keepsTheWeeksOnlyLift() throws {
        let profile = Fixture.profile(days: 4, minutes: 45, goals: [.stronger])
        let m = ProgramGenerator.generate(Fixture.input(profile))
        let context = context(profile, history: strong(m))
        let category = { (id: String) in Fixture.catalog.resolve(id).strength?.category }
        for budget in [nil, 45] {
            var trained = Set<StrengthCategory>()
            var trimmed = 0
            for day in m.days {
                let plan = SessionPlanner.plan(day, of: m, on: Fixture.start, context: context, budgetMinutes: budget)
                #expect(plan.estimatedMinutes <= 45)
                if plan.notes.contains(where: { $0.hasPrefix("To fit your 45 minutes") }) { trimmed += 1 }
                trained.formUnion(plan.items.filter(\.isStrength).compactMap { category($0.exerciseID) })
            }
            #expect(trained == Set(StrengthCategory.allCases), "\(budget ?? 0): \(trained)")
            #expect(trimmed > 0, "nothing had to come off, so this tests nothing")
        }
    }
}
