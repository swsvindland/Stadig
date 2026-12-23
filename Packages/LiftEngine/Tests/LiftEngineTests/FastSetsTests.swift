import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// A strength block: its main lifts stop further from failure, and its days' first ones end in fast sets.
@Suite("A strength block's effort and fast sets")
struct FastSetsTests {
    static let catalog = Fixture.catalog

    static func block(
        _ goals: [OutcomeGoal] = [.stronger], days: Int = 4, minutes: Int = 60, experience: TrainingExperience = .intermediate,
        kind: BlockKind = .standard
    ) -> Mesocycle {
        ProgramGenerator.generate(Fixture.input(Fixture.profile(days: days, minutes: minutes, goals: goals, experience: experience), kind: kind))
    }

    static func fast(_ day: PlannedDay) -> [SlotPlan] { day.slots.filter { $0.fastSets != nil } }

    /// Everything in the block done twice before it, three sets at a weight that leaves two or so.
    static func history(_ m: Mesocycle, rating: SetRating = .orange) -> [String: [LoggedSet]] {
        var history: [String: [LoggedSet]] = [:]
        for slot in m.days.flatMap(\.strengthSlots) {
            let reps = slot.repRange.middle
            let guess = StartingLoad.estimate(catalog.resolve(slot.exerciseID), reps: reps, bodyweightKg: 84, sex: .male, experience: .experienced)
            history[slot.exerciseID] = [-9, -2].flatMap { day in
                (0..<3).map { set in
                    LoggedSet(
                        exerciseID: slot.exerciseID,
                        date: Fixture.start.adding(days: day).at(hour: 18, minute: 0).addingTimeInterval(Double(set) * 180), kind: .working,
                        loadKg: ((guess ?? 20) / 2.5).rounded() * 2.5, reps: reps, targetReps: reps, rating: rating)
                }
            }
        }
        return history
    }

    static func context(_ m: Mesocycle, minutes: Int = 60, experience: TrainingExperience = .intermediate, history: [String: [LoggedSet]]? = nil)
        -> PlanningContext
    {
        let profile = Fixture.profile(minutes: minutes, goals: [.stronger], experience: experience)
        return PlanningContext(
            catalog: catalog, gym: Gym.preset(profile.equipment, unit: .kg), profile: profile, settings: LiftSettings(),
            trust: TrustState(experience: experience), phase: .assumedMaintenance, life: LifeModeEffects(), history: history ?? self.history(m),
            bodyweightKg: 84, enduranceScore: 50, sessionIndexInWeek: 1)
    }

    static func plan(
        _ m: Mesocycle, day: Int = 0, week: Int = 1, context: PlanningContext? = nil, change: (inout PlanningContext) -> Void = { _ in }
    ) -> SessionPlan {
        var context = context ?? self.context(m)
        change(&context)
        return SessionPlanner.plan(m.days[day], of: m, on: m.block.start.adding(weeks: week), context: context)
    }

    static func environment(_ context: PlanningContext) -> SessionEnvironment {
        SessionEnvironment(
            catalog: catalog, gym: context.gym, trust: context.trust, phase: context.phase.effects, bodyweightKg: 84, history: context.history,
            enduranceScore: 50, heartRateGuidedRest: false)
    }

    // MARK: The block

    @Test("a strength block's days end their first main lift in two fast sets; no other block's do, nor a beginner's, nor 30 minutes'")
    func whichBlocks() throws {
        let m = Self.block()
        #expect(m.focus == .strength && m.strengthEffort == true)
        for day in m.days {
            let main = try #require(day.strengthSlots.first { $0.role == .main })
            let suits = FastSets.suits(Self.catalog.resolve(main.exerciseID))
            #expect(Self.fast(day).allSatisfy { $0.id == main.id && $0.fastSets == 2 && suits }, "\(day.name)")
        }
        #expect(m.days.count { !Self.fast($0).isEmpty } >= 2)
        for (label, other) in [
            ("size", Self.block([.biggerAndStronger])), ("assessment", Self.block(kind: .assessment)),
            ("crunch", Self.block(kind: .minimumEffective)),
        ] {
            #expect(other.strengthEffort == nil && other.days.allSatisfy { Self.fast($0).isEmpty }, "\(label)")
        }
        #expect(Self.block(minutes: 30).days.allSatisfy { Self.fast($0).isEmpty }, "a superset has no room for them")
        let beginner = Self.block(experience: .novice)
        #expect(beginner.strengthEffort == true && beginner.days.allSatisfy { Self.fast($0).isEmpty })
    }

    @Test("only a loaded compound trained in low reps is done fast")
    func whichLifts() {
        for id in ["barbell-back-squat", "barbell-bench-press", "conventional-deadlift", "db-bench-press", "leg-press"] {
            #expect(FastSets.suits(Self.catalog.resolve(id)), "\(id)")
        }
        for id in ["pull-up", "push-up", "assisted-pull-up", "cable-curl", "kb-swing", "db-squeeze-press", "plank"] {
            #expect(!FastSets.suits(Self.catalog.resolve(id)), "\(id)")
        }
    }

    @Test("the block says why: the effort in a sentence, and the fast sets in one where it has them")
    func why() {
        let reasons = Self.block().rationale.reasons
        #expect(reasons.contains { $0.hasPrefix("The main lifts stop about 4 reps short of failure at first and 2 at the end") })
        #expect(reasons.contains { $0.hasPrefix("A day's first main lift ends in two fast sets of three") })
        let short = Self.block(minutes: 30).rationale.reasons
        #expect(short.contains { $0.contains("short of failure") } && !short.contains { $0.contains("fast sets") })
        #expect(!Self.block([.biggerAndStronger]).rationale.reasons.contains { $0.contains("short of failure") || $0.contains("fast sets") })
    }

    @Test("a day cut to 30 minutes has none, and has them back at an hour; a block planned before them never gains any")
    func refitted() throws {
        let m = Self.block()
        let day = try #require(m.days.first { !Self.fast($0).isEmpty })
        var input = Fixture.input(Fixture.profile(goals: [.stronger]))
        input.previous = m
        let short = ProgramGenerator.refit(day, minutes: 30, input: input)
        #expect(Self.fast(short).isEmpty)
        #expect(Self.fast(ProgramGenerator.refit(short, minutes: 60, input: input)).count == 1)
        var older = m
        older.strengthEffort = nil
        older.days = older.days.map { $0.withoutFastSets() }
        input.previous = older
        #expect(Self.fast(ProgramGenerator.refit(older.days[0], minutes: 75, input: input)).isEmpty)
        // And its weeks keep the effort they started with.
        let plan = Self.plan(older, week: 0)
        #expect(plan.items.filter { $0.role == .main }.flatMap(\.workSets).allSatisfy { $0.targetRIR == 3 })
        #expect(plan.items.allSatisfy { $0.fastSets.isEmpty && $0.strength == nil })
    }

    // MARK: Today

    @Test("main lifts stop 4 reps short in the first week and 2 in the last; accessories go from 3 to a half as they did")
    func effort() {
        let m = Self.block()
        let weeks = (0..<5).map { week in Self.plan(m, week: week) }
        let rir = { (plan: SessionPlan, role: SlotRole) in Set(plan.items.filter { $0.role == role }.flatMap(\.workSets).map(\.targetRIR)) }
        #expect(weeks.map { rir($0, .main) } == [[4], [3.5], [3], [2.5], [2]])
        #expect(weeks.map { rir($0, .accessory) } == [[3], [2.5], [2], [1], [0.5]])
        #expect(weeks[0].items.filter { $0.role == .main }.allSatisfy { $0.strength == true })
        #expect(weeks[0].items.filter { $0.role != .main }.allSatisfy { $0.strength == nil })
        let size = Self.block([.biggerAndStronger])
        #expect((0..<5).map { rir(Self.plan(size, week: $0), .main) } == [[3], [2.5], [2], [1], [0.5]])
    }

    @Test("two sets of 3 after the work, near 70% of the estimated max, on weights the gym has, lighter than the work")
    func theSets() throws {
        let m = Self.block()
        for (index, day) in m.days.enumerated() where !Self.fast(day).isEmpty {
            for week in 0..<5 {
                let context = Self.context(m)
                let plan = Self.plan(m, day: index, week: week, context: context)
                let item = try #require(plan.items.first { $0.role == .main })
                let label = "\(day.name), week \(week + 1)"
                #expect(item.fastSets.count == 2 && item.sets.suffix(2).allSatisfy { $0.kind == .fast && $0.targetReps == 3 }, "\(label)")
                let load = try #require(item.fastSets.first?.loadKg)
                #expect(item.workSets.allSatisfy { ($0.loadKg ?? 0) > load }, "\(label)")
                let exercise = Self.catalog.resolve(item.exerciseID)
                #expect(context.gym.increments(for: exercise).round(load, down: false) == load, "\(label)")
                let estimate = try #require(
                    StrengthEstimator.current(context.history[item.exerciseID] ?? [], basis: exercise.loadBasis, trust: context.trust))
                #expect((0.62...0.75).contains(load / estimate), "\(label): \(load) of \(estimate)")
                #expect(plan.items.dropFirst().allSatisfy { $0.fastSets.isEmpty }, "\(label)")
            }
        }
    }

    @Test("none in a deload, crunch mode, the first week back, with a cold, hurt, in a rep-out, or on a lift with no weight yet")
    func notToday() throws {
        let m = Self.block()
        func has(week: Int = 1, _ change: (inout PlanningContext) -> Void = { _ in }) -> Bool {
            Self.plan(m, week: week, change: change).items.contains { !$0.fastSets.isEmpty }
        }
        #expect(has())
        #expect(!has(week: 5), "the deload")
        #expect(!has { $0.life.minimumEffectiveDose = true })
        #expect(!has { $0.life.reentry = true })
        #expect(!has { $0.life.lightOnly = true })
        #expect(!has { $0.history = [:] })
        #expect(!has { $0.profile.experience = .novice })
        // An injury the lift loads lightly enough to stay in the plan, and one that's just over.
        let joint = try #require(Self.catalog.resolve(m.days[0].strengthSlots[0].exerciseID).joints.first?.joint)
        let injury = Injury(
            parts: [InjuredPart(joint)], severity: .mild, allowed: m.days[0].strengthSlots.map(\.exerciseID))
        #expect(!has { $0.life.injuries = [injury] })
        let over = LifeModePeriod(
            kind: .injury(injury), start: m.block.start.adding(days: -14), end: m.block.start.adding(days: 5), createdBy: .liftTrack)
        let ramping = LifeModes.effects(on: m.block.start.adding(weeks: 1), periods: [over])
        #expect(ramping.loadFactor(for: Self.catalog.resolve(m.days[0].strengthSlots[0].exerciseID)) < 1)
        #expect(!has { $0.life = ramping })
        // Easier effort goes with the fast sets: an eased day is planned as it always was.
        let eased = Self.plan(m) { $0.life.reentry = true }
        #expect(eased.items.filter { $0.role == .main }.flatMap(\.workSets).allSatisfy { $0.targetRIR == 2.5 })
    }

    @Test("a lift with a rep-out today, or still finding its weight, has none")
    func onlyAfterStraightWork() {
        let bench = Self.catalog.resolve("barbell-bench-press")
        let increments = DockSupport.increments(bench.id)
        func sets(_ kinds: [SetKind], e1rm: Double? = 100, loadKg: Double? = 80) -> [SetPrescription] {
            let work = ExercisePrescription(
                exerciseID: bench.id, sets: kinds.map { SetPrescription(kind: $0, loadKg: loadKg, targetReps: 5, targetRIR: 3) }, mode: .load,
                e1rm: e1rm, reason: "")
            return FastSets.sets(2, after: work, exercise: bench, increments: increments, bodyweightKg: 80)
        }
        #expect(sets([.working, .working]).map(\.loadKg) == [70, 70])
        #expect(sets([.working, .repOut]).isEmpty && sets([.findingWeight]).isEmpty && sets([.deload]).isEmpty)
        #expect(sets([.working], e1rm: nil).isEmpty && sets([.working], loadKg: nil).isEmpty)
        // Under the work when 70% isn't, and none when the bar is all there is.
        #expect(sets([.working, .working], loadKg: 70).map(\.loadKg) == [67.5, 67.5])
        #expect(sets([.working], loadKg: 20).isEmpty)
    }

    @Test("they take their share of the session's time, and it still fits 45 minutes", arguments: [45, 60])
    func length(minutes: Int) throws {
        let m = Self.block(minutes: minutes)
        let context = Self.context(m, minutes: minutes)
        var seen = 0
        for day in m.days.indices {
            for week in [0, 4] {
                let plan = Self.plan(m, day: day, week: week, context: context)
                if minutes < 60 { #expect(plan.estimatedMinutes <= minutes, "\(m.days[day].name), week \(week + 1)") }
                guard let item = plan.items.first(where: { !$0.fastSets.isEmpty }) else { continue }
                seen += 1
                var without = plan
                without.items[try #require(plan.items.firstIndex(of: item))].sets.removeAll { $0.kind == .fast }
                // Two sets of 24 seconds and the 90 after each.
                #expect((3...4).contains(plan.estimatedMinutes - without.estimatedMinutes))
            }
        }
        #expect(seen > 0)
    }

    @Test("they come off before a whole lift does, after the spare sets, and the note says so")
    func trimmed() throws {
        func slot(_ id: String, _ role: SlotRole, _ sets: Int, fast: Int? = nil) -> SlotPlan {
            SlotPlan(exerciseID: id, role: role, sets: [sets], repRange: RepRange(3, 6), restSeconds: 120, fastSets: fast)
        }
        let squat = slot("barbell-back-squat", .main, 4, fast: 2)
        let curl = slot("cable-curl", .accessory, 3)
        var day = PlannedDay(
            name: "Lower", focus: .lower,
            blocks: [
                SessionBlockPlan(kind: .main, minutes: 20, slots: [squat]), SessionBlockPlan(kind: .accessory, minutes: 10, slots: [curl]),
            ])
        let whole = day
        var cuts: [DayTrim.Cut] = []
        while let cut = DayTrim.next(day, week: 0, kept: []) {
            cuts.append(cut)
            day = DayTrim.applying(cut, to: day, week: 0)
        }
        #expect(cuts == [.set(curl.id), .set(squat.id), .fast(squat.id), .lift(curl.id), .set(squat.id)])
        #expect(
            DayTrim.note(cuts, day: whole, minutes: 45, catalog: Self.catalog)
                == "To fit your 45 minutes with today's warm-ups and rests: fewer sets on Barbell Back Squat, no fast sets, and no Cable Curl.")
        #expect(
            DayTrim.note([.fast(squat.id)], day: whole, minutes: 45, catalog: Self.catalog)
                == "To fit your 45 minutes with today's warm-ups and rests: no fast sets.")
    }

    // MARK: The session

    /// Bench with a warm-up, three work sets at 80 and two fast sets at 70, then a curl.
    static func live() -> LiveSession {
        let bench = PlannedItem(
            slotID: UUID(), block: .main, exerciseID: "barbell-bench-press", role: .main,
            sets: [DockSupport.set(.warmup, 40, 5)]
                + Array(repeating: SetPrescription(kind: .working, loadKg: 80, targetReps: 5, targetRIR: 2.5), count: 3)
                + Array(repeating: SetPrescription(kind: .fast, loadKg: 70, targetReps: 3, targetRIR: 5), count: 2),
            repRange: RepRange(3, 6), rest: RestPlan(target: 120, minimum: 60, heartRateGuided: true), strength: true)
        return DockSupport.session([bench, DockSupport.item("cable-curl", [DockSupport.set(.working, 20, 12)])])
    }

    /// The sets up to `set` logged as planned, two minutes apart.
    static func log(_ live: inout LiveSession, through set: Int, rating: SetRating = .orange, loadKg: Double? = nil) {
        while let current = live.current, current.item == 0, current.set <= set {
            let planned = live.items[0].sets[current.set].prescription
            let work = planned.kind.countsAsWork
            live.log(
                item: 0, set: current.set, reps: planned.targetReps, loadKg: work ? loadKg : nil, rating: rating,
                environment: DockSupport.environment, now: DockSupport.at(Double(current.set) * 150))
        }
    }

    @Test("a fast set logs unrated, changes no target, and rests 90 seconds whatever heart rate says")
    func logging() throws {
        var live = Self.live()
        Self.log(&live, through: 3)
        #expect(live.rest?.plan.target == 120, "the heavy set's own rest comes before them")
        #expect(live.items[0].sets[4].prescription == SetPrescription(kind: .fast, loadKg: 70, targetReps: 3, targetRIR: 5))
        let done = live.items[0].loggedSets
        // Asked for a rating by an older screen, it keeps none.
        let adjustment = live.log(
            item: 0, set: 4, reps: 3, loadKg: nil, rating: .red, environment: DockSupport.environment, now: DockSupport.at(700))
        #expect(adjustment == nil && live.message == nil)
        #expect(live.items[0].sets[4].logged?.rating == nil && live.items[0].sets[4].logged?.kind == .fast)
        #expect(live.items[0].sets[4].logged?.volumeSets == 0)
        #expect(Array(live.items[0].loggedSets.dropLast()) == done)
        #expect(live.items[0].sets[5].prescription.loadKg == 70)
        #expect(live.rest?.plan == RestPlan(target: 90, minimum: 0, heartRateGuided: false))
        // A correction doesn't rate it either.
        live.edit(item: 0, set: 4, reps: 2, loadKg: 60, rating: .red, environment: DockSupport.environment, now: DockSupport.at(710))
        #expect(live.items[0].sets[4].logged?.rating == nil && live.items[0].sets[4].logged?.reps == 2)
        #expect(live.items[0].sets[5].prescription.loadKg == 70)
        Self.log(&live, through: 5)
        #expect(live.items[0].isDone && live.current?.item == 1)
        let record = live.record(feedback: nil, now: DockSupport.at(1000))
        #expect(record.workSetCount == 3 && record.exercises[0].sets.count == 6 && record.workSets.count == 3)
    }

    @Test("the rest said ahead of a set is the one it gets: the work's before the fast sets, 90 seconds and no drill after one")
    func restAhead() {
        var live = Self.live()
        live.items[0].plan.restFiller = "wall-slides"
        Self.log(&live, through: 2)
        #expect(live.rest?.filler == "wall-slides" && live.restAfterCurrentSet == 120)
        Self.log(&live, through: 3)
        #expect(live.rest?.filler == "wall-slides" && live.restAfterCurrentSet == FastSets.restSeconds)
        Self.log(&live, through: 4)
        #expect(live.rest?.plan.target == FastSets.restSeconds && live.rest?.filler == nil)
    }

    @Test("a rating changes the work to come and never the fast sets; going lighter takes them down, and Undo brings them back")
    func staysLighter() {
        var live = Self.live()
        Self.log(&live, through: 1, rating: .green)
        #expect((live.items[0].sets[2].prescription.loadKg ?? 0) > 80)
        #expect(live.items[0].sets[4].prescription == SetPrescription(kind: .fast, loadKg: 70, targetReps: 3, targetRIR: 5))
        live = Self.live()
        Self.log(&live, through: 1, loadKg: 60)
        #expect(live.items[0].sets.suffix(2).map(\.prescription.loadKg) == [57.5, 57.5])
        #expect(live.items[0].sets.suffix(2).allSatisfy { $0.prescription.kind == .fast && $0.prescription.targetReps == 3 && $0.note == nil })
        var undone = live
        undone.undoLastSet()
        #expect(undone.items[0].sets.suffix(2).map(\.prescription.loadKg) == [70, 70])
        live.edit(item: 0, set: 1, reps: 5, loadKg: 80, rating: .orange, environment: DockSupport.environment)
        #expect(live.items[0].sets.suffix(2).map(\.prescription.loadKg) == [70, 70])
    }

    @Test("in a strength block's early weeks Easy is as planned: the weight stays for the sets after")
    func easyHolds() {
        var live = Self.live()
        for set in 1...3 { live.items[0].sets[set].prescription.targetRIR = 4 }
        Self.log(&live, through: 1, rating: .green)
        #expect(live.items[0].sets[2].prescription.loadKg == 80)
        #expect(live.message == "Easy, as planned. Same again.")
    }

    @Test("another set goes in with the work, before the fast sets")
    func addingASet() {
        var live = Self.live()
        Self.log(&live, through: 2)
        live.addSet(item: 0)
        #expect(live.items[0].sets.map(\.prescription.kind) == [.warmup, .working, .working, .working, .working, .fast, .fast])
        #expect(live.items[0].sets[4].prescription.loadKg == 80)
    }

    @Test("a swap gives the new lift its own fast sets when it takes them and has a weight, and none when it doesn't")
    func swapping() {
        var environment = DockSupport.environment
        environment.history["barbell-incline-bench-press"] = (0..<3).map {
            LoggedSet(
                exerciseID: "barbell-incline-bench-press", date: DockSupport.at(-86_400 * 3 + Double($0) * 180), kind: .working, loadKg: 70, reps: 5,
                targetReps: 5, rating: .orange)
        }
        var live = Self.live()
        Self.log(&live, through: 1)
        var swapped = live
        swapped.swap(item: 0, to: Self.catalog.resolve("barbell-incline-bench-press"), environment: environment)
        let open = swapped.items[0].sets.filter(\.isOpen).map(\.prescription)
        #expect(open.map(\.kind) == [.working, .working, .fast, .fast])
        #expect((open.last?.loadKg ?? 0) < (open.first?.loadKg ?? 0))
        for id in ["push-up", "db-bench-press"] {
            swapped = live
            swapped.swap(item: 0, to: Self.catalog.resolve(id), environment: environment)
            #expect(!swapped.items[0].sets.contains { $0.prescription.kind == .fast }, "\(id)")
            #expect(swapped.items[0].sets.count(where: \.isOpen) == 2, "\(id)")
        }
    }

    @Test("the timeline and the percent done count them, and the session isn't done until they are")
    func time() {
        var live = Self.live()
        var without = live
        without.items[0].sets.removeLast(2)
        let now = DockSupport.start
        #expect(live.timeline(now: now).doneBy.timeIntervalSince(without.timeline(now: now).doneBy) == 2 * (24 + 90))
        Self.log(&live, through: 3)
        let before = live.progress
        Self.log(&live, through: 4)
        #expect(live.progress > before)
    }

    // MARK: What the screens say

    @Test("the screens number them apart and call them fast: the row, the header, the next set, the one just logged")
    func facts() throws {
        var live = Self.live()
        let bench = Self.catalog.resolve("barbell-bench-press")
        #expect(SetPosition(4, in: live.items[0].sets) == SetPosition(isWarmup: false, isFast: true, number: 1, count: 2))
        #expect(SetPosition(3, in: live.items[0].sets) == SetPosition(isWarmup: false, number: 3, count: 3))
        #expect([0, 3, 4].map { SetPosition($0, in: live.items[0].sets).title } == ["Warm-up 1 of 1", "Set 3 of 3", "Fast 1 of 2"])
        #expect(SetChip.of(live.items[0].sets[4].prescription) == .fast)
        #expect(!SetKind.fast.isRated)
        #expect(FloorSet(item: live.items[0], set: live.items[0].sets[4], exercise: bench) == .fast && !FloorSet.fast.swipes)
        #expect(ItemProgress.of(live.items[0], distance: .km) == .sets(done: 0, of: 3))
        #expect(ItemLine.of(live.items[0], exercise: bench, unit: .kg) == .sets(count: 3, reps: 5, styled: nil, load: LoadReading(kg: 80, unit: .kg)))
        #expect(live.items[0].plan.workSets.count == 3 && live.items[0].plan.fastSets.count == 2)

        Self.log(&live, through: 3)
        let next = try #require(live.rest.flatMap { NextSetFacts.after($0, in: live, catalog: Self.catalog, increments: DockSupport.gym.increments) })
        #expect(next.fast && !next.warmup && next.number == 1 && next.count == 2 && next.target.loadKg == 70)
        let header = LoggerHeader.of(
            live.items[0], set: 4, exercise: bench, draftLoadKg: 70, increments: DockSupport.increments(bench.id),
            lastTime: { _ in
                Issue.record("nothing to beat")
                return nil
            })
        #expect(header.label == .fast(number: 1, count: 2) && header.lastTime == nil)
        #expect(live.items[0].onFastSet && !Self.live().items[0].onFastSet)
        let focus = FocusFacts.of(live.items[0], exercise: bench, catalog: Self.catalog, resting: false)
        #expect(focus.advice?.hasPrefix("Fast sets: lift the bar as fast as you can with good form. They should feel easy.") == true)
        let list = SetListFacts.of(live.items[0], exercise: bench, catalog: Self.catalog, unit: .kg, current: 4, message: nil, resting: false)
        #expect(list.rows.map(\.fast) == [false, false, false, false, true, true])
        #expect(list.rows.last?.number == 2 && list.rows.last?.chip == .fast)

        Self.log(&live, through: 4)
        let just = try #require(JustLoggedFacts.of(item: 0, set: 4, in: live))
        #expect(just.fast && !just.warmup && just.number == 1 && just.rating == nil)
    }

    @Test("the plan's rows say they follow the work")
    func rows() {
        #expect(FastSets.summary("3 × 5", fast: 2) == "3 × 5, then 2 fast" && FastSets.summary("3 × 5", fast: 0) == "3 × 5")
        let slot = SlotPlan(
            exerciseID: "barbell-bench-press", role: .main, sets: [3], repRange: RepRange(3, 6), restSeconds: 120, fastSets: 2)
        #expect(FastSets.line(slot) == "Then 2 fast sets of 3")
        #expect(FastSets.line(SlotPlan(exerciseID: "cable-curl", role: .accessory, sets: [3], repRange: RepRange(8, 12), restSeconds: 60)) == nil)
    }

    @Test("last time's sets are the work: the fast ones are no set to match")
    func lastTime() {
        let history = Self.live().items[0].sets.enumerated().map { index, set in
            LoggedSet(
                exerciseID: "barbell-bench-press", date: DockSupport.at(-86_400 * 3 + Double(index) * 60), kind: set.prescription.kind,
                loadKg: set.prescription.loadKg ?? 0, reps: set.prescription.targetReps)
        }
        let last = { LastTime.set(history, setNumber: $0, today: Fixture.start, timeZone: .current) }
        #expect((1...5).map { last($0)?.loadKg } == [80, 80, 80, 80, 80])
    }

    // MARK: Saved, and read by an older build

    @Test("a session in progress, its record and its plan come back whole, and an older build finds only kinds it knows")
    func saved() throws {
        var live = Self.live()
        Self.log(&live, through: 4)
        let back = try SavedJSON.decoder().decode(LiveSession.self, from: SavedJSON.encoder().encode(live))
        #expect(back.items[0].sets.map(\.prescription) == live.items[0].sets.map(\.prescription))
        #expect(back.items[0].sets[4].logged?.kind == .fast && back.items[0].plan.strength == true)
        let m = Self.block()
        #expect(try SavedJSON.decoder().decode(Mesocycle.self, from: SavedJSON.encoder().encode(m)).days == m.days)
        for data in [try SavedJSON.encoder().encode(live), try SavedJSON.encoder().encode(live.record(feedback: nil, now: DockSupport.at(900)))] {
            let json = String(decoding: data, as: UTF8.self)
            #expect(!json.contains("\"kind\" : \"fast\"") && json.contains("\"fast\" : true"))
        }
    }

    // MARK: Nothing learned

    /// Two strength blocks' worth of sessions by the sample lifter, with the fast sets done or left
    /// out of what's logged: what the app thinks afterwards.
    static func blockDone(loggingFastSets: Bool) throws -> (analysis: LiftAnalysis, plans: [SessionPlan], fast: Int) {
        let m = block()
        var state = LiftState(
            profile: Fixture.profile(goals: [.stronger]), settings: LiftSettings(), gym: Gym.preset(.fullGym, unit: .kg), catalog: catalog,
            sessions: [], mesocycles: [m], lifeModes: [], recovery: [], bodyweightKg: 82, today: m.block.start)
        var plans: [SessionPlan] = []
        var fast = 0
        for week in 0..<6 {
            for (index, offset) in [0, 1, 3, 4].enumerated() {
                let day = m.block.start.adding(days: week * 7 + offset)
                state.today = day
                let analysis = Analyst.analyse(state)
                var context = PlanningContext(
                    catalog: catalog, gym: state.gym, profile: state.profile, settings: state.settings, trust: analysis.trust,
                    phase: analysis.phase, life: analysis.life, history: analysis.history, bodyweightKg: 82, enduranceScore: nil,
                    sessionIndexInWeek: index)
                context.adopt(analysis)
                let plan = SessionPlanner.plan(m.days[index], of: m, on: day, context: context)
                plans.append(plan)
                let begin = day.date().addingTimeInterval(18 * 3600)
                var live = LiveSession(plan: plan, device: "Test", now: begin)
                let end = SampleLifter.perform(
                    &live, growth: SampleLifter.growth(after: plans.count), environment: environment(context), begin: begin, timed: true)
                var record = live.record(feedback: SessionFeedback(soreness: 1, energy: 4), now: end)
                fast += record.exercises.flatMap(\.sets).count { $0.kind == .fast }
                if !loggingFastSets {
                    for e in record.exercises.indices { record.exercises[e].sets.removeAll { $0.kind == .fast } }
                }
                state.sessions.append(record)
            }
        }
        state.today = m.block.end.adding(days: 1)
        return (Analyst.analyse(state), plans, fast)
    }

    @Test("a whole strength block with its fast sets teaches the app exactly what it does without them")
    func teachesNothing() throws {
        let with = try Self.blockDone(loggingFastSets: true)
        let without = try Self.blockDone(loggingFastSets: false)
        #expect(with.fast >= 20)
        // Every later session, set by set: weights, reps, effort, rests and earned sets.
        #expect(with.plans.map { $0.items.map(\.sets) } == without.plans.map { $0.items.map(\.sets) })
        #expect(with.plans.map { $0.items.map(\.rest) } == without.plans.map { $0.items.map(\.rest) })
        #expect(with.analysis.trust == without.analysis.trust)
        // To a rounding error: the lifts are averaged in no fixed order.
        let overall = { (run: (analysis: LiftAnalysis, plans: [SessionPlan], fast: Int)) in run.analysis.strength.overall ?? 0 }
        #expect(abs(overall(with) - overall(without)) < 1e-9 && overall(with) > 0)
        #expect(with.analysis.stalls == without.analysis.stalls)
        #expect(with.analysis.learnedRests == without.analysis.learnedRests)
        #expect(with.analysis.fatigue.action == without.analysis.fatigue.action)
        #expect(with.analysis.volumeSteps == without.analysis.volumeSteps)
        for (id, sets) in with.analysis.history {
            let exercise = Self.catalog.resolve(id)
            let record = { (sets: [LoggedSet]) in ExerciseRecord.of(sets, exercise: exercise, trust: with.analysis.trust) }
            let other = record(without.analysis.history[id] ?? [])
            #expect(record(sets).trend == other.trend && record(sets).current == other.current && record(sets).sessions == other.sessions, "\(id)")
            #expect(record(sets).bestSets.map(\.e1rm) == other.bestSets.map(\.e1rm), "\(id)")
        }
    }

    @Test("no main lift's weight drops inside the block because of what the fast sets weigh")
    func nothingDrops() throws {
        let plans = try Self.blockDone(loggingFastSets: true).plans
        for day in 0..<4 {
            let loads = (0..<5).compactMap { week in
                plans[week * 4 + day].items.first { $0.role == .main }?.workSets.compactMap(\.loadKg).first
            }
            #expect(zip(loads, loads.dropFirst()).allSatisfy { $0 <= $1 }, "day \(day + 1): \(loads)")
        }
    }
}
