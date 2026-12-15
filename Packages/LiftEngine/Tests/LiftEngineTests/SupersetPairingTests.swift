import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// What a short day pairs: never two loaded bars, which are two racks at once in a busy gym and the
/// one bar loaded twice a round at home.
@Suite("What a superset pairs")
struct SupersetPairingTests {
    let catalog = Fixture.catalog

    func exercises(_ slots: [SlotPlan]) -> [Exercise] { slots.map { catalog.resolve($0.exerciseID) } }

    func pair(_ day: PlannedDay) -> [SlotPlan] { day.strengthSlots.filter { $0.supersetGroup != nil } }

    func bars(_ day: PlannedDay) -> Int { exercises(pair(day)).count { $0.equipment.needsLoadedBar } }

    func scored(_ days: [PlannedDay]) -> Set<StrengthCategory> {
        Set(exercises(days.flatMap(\.strengthSlots)).compactMap { $0.strength?.category })
    }

    func slot(_ id: String, _ role: SlotRole, rest: Int = 120) -> SlotPlan {
        let exercise = catalog.resolve(id)
        return SlotPlan(
            exerciseID: id, role: role, sets: [3], repRange: role == .main ? exercise.reps.strength : exercise.reps.hypertrophy, restSeconds: rest)
    }

    func day(_ main: [SlotPlan], _ accessories: [SlotPlan]) -> PlannedDay {
        PlannedDay(
            name: "Full body", focus: .full,
            blocks: [
                SessionBlockPlan(kind: .main, minutes: 0, slots: main), SessionBlockPlan(kind: .accessory, minutes: 0, slots: accessories),
            ])
    }

    /// A strength block's hour, cut to `minutes` today.
    func cut(_ day: PlannedDay, to minutes: Int = 30, gym: Gym? = nil, change: (inout GeneratorInput) -> Void = { _ in }) -> PlannedDay {
        var input = Fixture.input(Fixture.profile(goals: [.stronger]))
        if let gym { input.gym = gym }
        change(&input)
        return ProgramGenerator.refit(day, minutes: minutes, input: input)
    }

    @Test("a loaded bar is a barbell, a trap bar, an EZ bar or a Smith machine's, and a landmine's too")
    func loadedBars() {
        #expect(Set(Equipment.allCases.filter(\.needsLoadedBar)) == [.barbell, .trapBar, .ezBar, .smith])
        for id in ["landmine-press", "t-bar-row", "meadows-row"] {
            #expect(catalog.resolve(id).equipment.needsLoadedBar, "\(id)")
        }
    }

    @Test("no pair asks for two loaded bars, in any gym, for any goal, planned at 30 minutes or cut to them")
    func neverTwoBars() {
        var planned = 0
        var refitted = 0
        for access in EquipmentAccess.allCases {
            for days in 2...6 {
                for goals in [[OutcomeGoal.stronger], [.biggerAndStronger], [.leaner, .moreMobile, .biggerAndStronger]] {
                    for kind in [BlockKind.assessment, .standard] {
                        let label = "\(access), \(days) days, \(goals), \(kind)"
                        let short = ProgramGenerator.generate(
                            Fixture.input(Fixture.profile(days: days, minutes: 30, goals: goals, access: access), kind: kind))
                        for day in short.days {
                            planned += pair(day).isEmpty ? 0 : 1
                            #expect(pair(day).count == 2 || pair(day).isEmpty, "\(label), \(day.name)")
                            #expect(bars(day) < 2, "\(label), \(day.name): \(exercises(pair(day)).map(\.name))")
                        }
                        // Nothing scored leaves the week to make a pair possible. (A hotel gym and a floor lack some of the seven.)
                        if access == .fullGym || access == .homeGym {
                            #expect(scored(short.days).count >= (days == 2 ? 6 : 7), "\(label): \(scored(short.days))")
                        }
                        var input = Fixture.input(Fixture.profile(days: days, goals: goals, access: access), kind: kind)
                        let hour = ProgramGenerator.generate(input)
                        input.previous = hour
                        for day in hour.days {
                            let cut = ProgramGenerator.refit(day, minutes: 30, input: input)
                            refitted += pair(cut).isEmpty ? 0 : 1
                            #expect(bars(cut) < 2, "\(label), \(day.name) cut: \(exercises(pair(cut)).map(\.name))")
                            #expect(cut.strengthSlots.first?.exerciseID == day.strengthSlots.first?.exerciseID)
                        }
                    }
                }
            }
        }
        #expect(planned > 100 && refitted > 100, "\(planned) planned and \(refitted) refitted pairs: this tests too little")
    }

    @Test("an hour cut to 30 minutes pairs the first lift with one the day has: compounds before isolation, then in order")
    func partnerFromTheDay() {
        let bench = slot("barbell-bench-press", .main)
        let squat = slot("barbell-back-squat", .main)
        let curl = slot("cable-curl", .accessory, rest: 60)
        let pulldown = slot("lat-pulldown", .accessory)
        let row = slot("seated-cable-row", .accessory)
        let short = cut(day([squat, bench], [curl, pulldown, row]))
        #expect(pair(short).map(\.id) == [squat.id, pulldown.id])
        // The bench goes after the pair, like a longer day's third lift, with whatever time there is.
        let after = short.strengthSlots.first { $0.id == bench.id }
        #expect(after?.role == .accessory && after?.repRange == catalog.resolve(bench.exerciseID).reps.hypertrophy)
        // With no compound that needs no bar, the first small lift that doesn't compete.
        #expect(
            pair(cut(day([squat, bench], [slot("leg-extension", .accessory), curl, slot("barbell-row", .accessory)]))).map(\.id) == [
                squat.id, curl.id,
            ])
    }

    @Test("the second main lift stays when it needs no bar, or is the pair's only one")
    func secondMainLiftStays() {
        let pullUp = slot("pull-up", .main)
        let bench = slot("barbell-bench-press", .main)
        let row = slot("seated-cable-row", .accessory)
        #expect(pair(cut(day([bench, pullUp], [row]))).map(\.id) == [bench.id, pullUp.id])
        #expect(pair(cut(day([pullUp, bench], [row]))).map(\.id) == [pullUp.id, bench.id])
    }

    @Test("ab work is no partner: every heavy lift braces on the same trunk")
    func noAbs() {
        let short = cut(day([slot("barbell-back-squat", .main), slot("barbell-bench-press", .main)], [slot("cable-crunch", .accessory)]))
        #expect(catalog.resolve(pair(short)[1].exerciseID).strength?.category == .horizontalPress)
    }

    @Test("with nothing in the day to pair, the second lift's movement comes without a bar, at the block's own ranges")
    func standIn() throws {
        let squat = slot("barbell-back-squat", .main)
        let bench = slot("barbell-bench-press", .main)
        let block = { (focus: BlockFocus) in
            { (input: inout GeneratorInput) in
                // Goals that want both take turns, so only the block says which ranges its days have.
                input.profile.goals = [.biggerAndStronger]
                input.previous = Mesocycle(
                    block: TrainingBlock(kind: .standard, start: Fixture.start, loadingWeeks: 5), split: .fullBody, days: [], priorities: [],
                    rationale: Rationale(headline: ""), minutesPerSession: 60, phase: .assumedMaintenance, focus: focus)
            }
        }
        for focus in [BlockFocus.strength, .hypertrophy] {
            let short = cut(day([squat, bench], []), change: block(focus))
            let partner = try #require(pair(short).last)
            let exercise = catalog.resolve(partner.exerciseID)
            #expect(partner.id == bench.id && partner.exerciseID == "db-bench-press")
            #expect(partner.repRange == (focus == .strength ? exercise.reps.strength : exercise.reps.hypertrophy))
            #expect(partner.reason == "In for Barbell Bench Press, so the superset needs one bar, not two.")
        }
        // As any choice is made: never one the person set aside.
        let other = cut(day([squat, bench], [])) { $0.settings.avoid = ["db-bench-press"] }
        let pick = try #require(exercises(pair(other)).last)
        #expect(pick.id != "db-bench-press" && pick.pattern == .horizontalPress && !pick.equipment.needsLoadedBar)
    }

    @Test("a gym with nothing but a bar does the two lifts one after the other, inside the time")
    func nothingToPair() {
        let bench = slot("barbell-bench-press", .main)
        let squat = slot("barbell-back-squat", .main)
        var gym = Gym.preset(.homeGym, unit: .kg)
        gym.equipment = [.barbell]
        let short = cut(day([squat, bench], []), gym: gym) { input in
            // Not a push-up either.
            input.settings.avoid = Set(Fixture.catalog.all.filter { $0.equipment == .bodyweight || $0.equipment == .band }.map(\.id))
        }
        #expect(short.strengthSlots.map(\.id) == [squat.id, bench.id])
        #expect(pair(short).isEmpty)
    }

    @Test("a deadlift keeps its three minutes beside a small lift with a short rest, which gets its own back on a longer day")
    func deadliftsRest() throws {
        let deadlift = slot("conventional-deadlift", .main, rest: 180)
        let fly = slot("pec-deck", .accessory, rest: 75)
        let short = cut(day([deadlift, slot("barbell-overhead-press", .main)], [fly]))
        #expect(pair(short).map(\.id) == [deadlift.id, fly.id])
        #expect(pair(short).last?.restSeconds == 120)
        let hour = cut(short, to: 60)
        #expect(pair(hour).isEmpty)
        let back = try #require(hour.blocks.first { $0.kind == .accessory }?.slots.first { $0.id == fly.id })
        #expect(back.restSeconds == catalog.resolve(fly.exerciseID).rest.hypertrophy)
        #expect(hour.blocks.first { $0.kind == .main }?.slots.map(\.id) == [deadlift.id])
    }

    @Test("a block already running keeps the pair it was planned with, two bars and all, even on a shorter day")
    func runningBlocksKeepTheirs() {
        var squat = slot("barbell-back-squat", .main)
        var bench = slot("barbell-bench-press", .main)
        squat.supersetGroup = 1
        bench.supersetGroup = 1
        let stored = day([squat, bench], [slot("lat-pulldown", .accessory)])
        #expect(pair(cut(stored, to: 25)).map(\.id) == [squat.id, bench.id])
        let context = planning(Gym.preset(.fullGym, unit: .kg))
        #expect(SessionPlanner.plan(stored, of: block([stored]), on: Fixture.start, context: context).items.count { $0.supersetGroup == 1 } == 2)
        // Turned off, they're unpaired as ever.
        #expect(pair(cut(stored, to: 25) { $0.settings.pairsSupersets = false }).isEmpty)
    }

    func block(_ days: [PlannedDay]) -> Mesocycle {
        Mesocycle(
            block: TrainingBlock(kind: .standard, start: Fixture.start, loadingWeeks: 5), split: .fullBody, days: days, priorities: [],
            rationale: Rationale(headline: ""), minutesPerSession: 30, phase: .assumedMaintenance, focus: .strength)
    }

    func planning(_ gym: Gym, life: LifeModeEffects = LifeModeEffects()) -> PlanningContext {
        let profile = Fixture.profile(minutes: 30)
        return PlanningContext(
            catalog: catalog, gym: gym, profile: profile, settings: LiftSettings(), trust: TrustState(experience: profile.experience),
            phase: .assumedMaintenance, life: life, history: [:], bodyweightKg: 80, enduranceScore: nil, sessionIndexInWeek: 0)
    }

    @Test("stand-ins for today's gym that would need a second bar are done after the first lift instead")
    func standInsWithABar() {
        var squat = slot("barbell-back-squat", .main)
        var row = slot("seated-cable-row", .accessory)
        squat.supersetGroup = 1
        row.supersetGroup = 1
        let stored = day([squat, row], [])
        var gym = Gym.preset(.homeGym, unit: .kg)
        gym.equipment = [.barbell]
        let plan = SessionPlanner.plan(stored, of: block([stored]), on: Fixture.start, context: planning(gym))
        let lifts = plan.items.filter(\.isStrength)
        #expect(lifts.count == 2 && lifts.allSatisfy { catalog.resolve($0.exerciseID).equipment.needsLoadedBar }, "\(lifts.map(\.exerciseID))")
        #expect(lifts.allSatisfy { $0.supersetGroup == nil })
    }

    @Test("the minimum dose keeps the two big lifts, not a small one the first was paired with")
    func minimumDose() {
        var deadlift = slot("conventional-deadlift", .main)
        var fly = slot("pec-deck", .accessory)
        deadlift.supersetGroup = 1
        fly.supersetGroup = 1
        let stored = day([deadlift, fly], [slot("barbell-overhead-press", .accessory), slot("cable-curl", .accessory)])
        var life = LifeModeEffects()
        life.minimumEffectiveDose = true
        let plan = SessionPlanner.plan(stored, of: block([stored]), on: Fixture.start, context: planning(Gym.preset(.fullGym, unit: .kg), life: life))
        #expect(plan.items.filter(\.isStrength).map(\.exerciseID) == ["conventional-deadlift", "barbell-overhead-press"])
    }
}
