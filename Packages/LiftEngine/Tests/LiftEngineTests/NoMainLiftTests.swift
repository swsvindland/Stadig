import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// Crunch mode and a head cold keep a day's main lifts and leave the rest. With body weight alone some days have none to keep, since
/// nothing it offers is an incline press, a vertical pull or a pull from the floor, so those have their first two lifts instead of
/// nothing at all.
@Suite("Days with no main lift")
struct NoMainLiftTests {
    /// Setup's "Bodyweight only", by days a week.
    static let days = [1: [], 2: [], 3: ["Full body C"], 4: ["Upper B", "Lower B"], 5: ["Push", "Legs"], 6: ["Push B", "Pull B", "Legs B"]]

    enum Mode: CaseIterable {
        case crunch, cold
    }

    let start = Fixture.start

    /// Somebody just out of setup, with the block it made, or the one they'd have once they'd switched the bands off in their gym or set
    /// some lifts aside.
    func state(
        days: Int, minutes: Int = 30, kind: BlockKind = .assessment, modes: [LifeModeKind] = [], experience: TrainingExperience = .novice,
        bands: Bool = true, avoiding avoided: Set<String> = []
    ) -> LiftState {
        let morning = start.at(hour: 9, minute: 0)
        var gym = OnboardingCompletion.gym(equipment: .bodyweightOnly, unit: .kg, rooms: [], now: morning)
        if !bands { gym.equipment.remove(.band) }
        var settings = LiftSettings(selfReportedPhase: .maintaining, saveToHealth: false)
        settings.avoid = avoided
        settings.gymID = gym.id
        settings.onboardedAt = morning
        settings.assessmentStart = start
        let profile = Fixture.profile(days: days, minutes: minutes, experience: experience, access: .bodyweightOnly)
        var state = LiftState(profile: profile, settings: settings, gym: gym, catalog: Fixture.catalog, bodyweightKg: 80, today: start)
        state.mesocycles = [snapshot(state, nil).generate(kind: kind, start: start)]
        state.lifeModes = modes.map { LifeModePeriod(kind: $0, start: start, createdBy: .liftTrack) }
        state.now = start.at(hour: 17, minute: 0)
        return state
    }

    func snapshot(_ state: LiftState, _ analysis: LiftAnalysis?) -> LiftSnapshot {
        LiftSnapshot(
            profile: state.profile, settings: state.settings, gym: state.gym, catalog: state.catalog, mesocycles: state.mesocycles, nutrition: nil,
            analysis: analysis, bodyweightKg: 80, today: state.today)
    }

    func crunch(_ minutes: Int = 20, _ equipment: EquipmentAccess = .bodyweightOnly) -> LifeModeKind {
        .crunch(CrunchDials(minutesAvailable: minutes, equipment: equipment))
    }

    /// Each day of the block as Today would plan it were it next, with the day as Plan shows it.
    func sessions(_ state: LiftState) throws -> [(day: PlannedDay, shown: PlannedDay, plan: SessionPlan)] {
        var analysis = Analyst.analyse(state)
        var next = try #require(analysis.next)
        return try next.mesocycle.days.enumerated().map { index, day in
            (next.day, next.dayIndex) = (day, index)
            analysis.next = next
            let snapshot = snapshot(state, analysis)
            return (day, snapshot.inSessionOrder(day, minutes: next.mesocycle.minutesPerSession), try #require(snapshot.plan()))
        }
    }

    func hasNoMainLift(_ day: PlannedDay) -> Bool { day.blocks.filter { $0.kind == .main }.allSatisfy(\.slots.isEmpty) }

    func lifts(_ plan: SessionPlan) -> [PlannedItem] { plan.items.filter(\.isStrength) }

    @Test(arguments: [BlockKind.assessment, .standard])
    func theDaysThatHaveNone(kind: BlockKind) {
        for (days, names) in Self.days {
            for minutes in OnboardingGuide.minuteOptions {
                let found = state(days: days, minutes: minutes, kind: kind).mesocycles[0].days.filter(hasNoMainLift)
                #expect(found.map(\.name) == names && found.allSatisfy { $0.strengthSlots.count >= 2 }, "\(days) days, \(minutes) minutes")
            }
        }
    }

    /// One where the day fitted to its minutes has room for one, as other days have at a quarter of an hour.
    @Test("crunch mode has the day's first two lifts, two sets each, inside its minutes", arguments: [3, 4, 5, 6])
    func crunchModeKeepsTwo(days: Int) throws {
        for minutes in [30, 60] {
            for cap in LifeModeChoice.crunchMinutes where cap > 0 {
                for equipment in EquipmentAccess.allCases {
                    for (day, shown, plan) in try sessions(state(days: days, minutes: minutes, modes: [crunch(cap, equipment)]))
                    where hasNoMainLift(day) {
                        let lifts = lifts(plan)
                        let setup = "\(day.name), \(minutes) minutes: \(cap) with \(equipment.rawValue)"
                        #expect(cap < 30 ? [1, 2].contains(lifts.count) : lifts.count == 2, "\(setup): \(lifts.count)")
                        #expect(lifts.map(\.slotID) == shown.strengthSlots.prefix(lifts.count).map(\.id), "\(setup)")
                        #expect(lifts.allSatisfy { $0.workSets.count == 2 && $0.block == .main }, "\(setup)")
                        #expect(plan.minimumEffectiveDose && plan.estimatedMinutes <= cap, "\(setup): \(plan.estimatedMinutes)")
                    }
                }
            }
        }
    }

    /// A day of one lift, which the day's minutes can miss by seconds: without the bands, or with two of its lifts set aside.
    @Test("crunch mode keeps a day's only lift", arguments: [(5, "Push"), (6, "Push B")], [true, false])
    func crunchModeKeepsAnOnlyLift(day: (days: Int, name: String), bands: Bool) throws {
        let aside: Set<String> = bands ? ["pike-push-up", "band-lateral-raise"] : []
        for minutes in OnboardingGuide.minuteOptions {
            for cap in LifeModeChoice.crunchMinutes {
                let state = state(days: day.days, minutes: minutes, modes: [crunch(cap)], bands: bands, avoiding: aside)
                let (stored, _, plan) = try #require(try sessions(state).first { $0.day.name == day.name })
                try #require(stored.strengthSlots.count == 1 && hasNoMainLift(stored))
                let setup = "\(minutes) minutes: \(cap)"
                // With crunch mode's None no training is expected.
                #expect(lifts(plan).map(\.slotID) == (cap > 0 ? stored.strengthSlots.map(\.id) : []), "\(setup)")
                #expect(lifts(plan).allSatisfy { $0.workSets.count == 2 && $0.block == .main }, "\(setup)")
                #expect(plan.estimatedMinutes <= max(cap, 5), "\(setup): \(plan.estimatedMinutes)")
            }
        }
    }

    /// In the day's order, and never none of them, but for a day with no main lift given no time at all.
    @Test func aDayFittedToItsMinutesHasTheLiftsThatFit() throws {
        let state = state(days: 6, minutes: 60, bands: false)
        let m = state.mesocycles[0]
        let input = snapshot(state, nil).generatorInput(
            profile: state.profile, gym: state.gym, kind: m.block.kind, start: m.block.start, loadingWeeks: m.block.loadingWeeks,
            phase: .assumedMaintenance)
        for day in m.days {
            let ids = day.strengthSlots.map(\.id)
            for minutes in [0, 15, 30, 45, 60] {
                let fitted = ProgramGenerator.refit(day, minutes: minutes, input: input).strengthSlots
                #expect(
                    fitted.isEmpty == (minutes == 0 && hasNoMainLift(day)) && fitted.map(\.id) == ids.filter(fitted.map(\.id).contains),
                    "\(day.name), \(minutes)")
            }
        }
    }

    /// Less than any lift takes, so none of them fits.
    @Test(arguments: [true, false])
    func aDayTooShortForAnyLiftHasItsFirstAtTwoSets(bands: Bool) throws {
        let state = state(days: 6, minutes: 60, bands: bands)
        let m = state.mesocycles[0]
        let input = snapshot(state, nil).generatorInput(
            profile: state.profile, gym: state.gym, kind: m.block.kind, start: m.block.start, loadingWeeks: m.block.loadingWeeks,
            phase: .assumedMaintenance)
        let days = m.days.filter(hasNoMainLift)
        try #require(days.contains { $0.strengthSlots.count == (bands ? 3 : 1) })
        for day in days {
            let fitted = ProgramGenerator.refit(day, minutes: 5, input: input).strengthSlots
            #expect(fitted.map(\.id) == day.strengthSlots.prefix(1).map(\.id), "\(day.name)")
            #expect(fitted.allSatisfy { $0.sets.allSatisfy { $0 == 2 } }, "\(day.name): \(fitted.map(\.sets))")
        }
    }

    /// Neither crunch mode nor a cold: the lifts Plan shows, once each, with a main lift or without.
    @Test func aWellDayHasItsOwnLiftsOnceEach() throws {
        for days in 1...6 {
            for (day, shown, plan) in try sessions(state(days: days)) {
                #expect(lifts(plan).map(\.slotID) == shown.strengthSlots.map(\.id), "\(days) days, \(day.name)")
                #expect(Set(lifts(plan).map(\.exerciseID)).count == lifts(plan).count, "\(days) days, \(day.name)")
            }
        }
    }

    @Test func theNoteSaysWhatIsKept() throws {
        for (day, _, plan) in try sessions(state(days: 6, modes: [crunch()])) {
            let kept = hasNoMainLift(day) ? "the day's first lifts" : "the big lifts"
            #expect(plan.notes.contains("Crunch mode: the minimum effective dose. Short, few sets, \(kept) kept."), "\(day.name)")
        }
    }

    @Test("a head cold has the day's first two lifts and no other work", arguments: [3, 4, 5, 6])
    func aHeadColdKeepsTwo(days: Int) throws {
        for minutes in OnboardingGuide.minuteOptions {
            for (day, shown, plan) in try sessions(state(days: days, minutes: minutes, modes: [.illness(.aboveNeck)])) where hasNoMainLift(day) {
                let lifts = lifts(plan)
                #expect(lifts.map(\.slotID) == shown.strengthSlots.prefix(2).map(\.id), "\(day.name), \(minutes) minutes")
                #expect(plan.deload && !plan.items.contains { $0.block == .conditioning || $0.block == .accessory })
            }
        }
    }

    /// Nothing about them is their own: the same session as if they had been the day's main block.
    @Test(arguments: Mode.allCases)
    func theyreDoneAsAMainBlockIs(mode: Mode) throws {
        let state = state(days: 6, modes: [mode == .crunch ? crunch(30) : .illness(.aboveNeck)])
        for (day, _, plan) in try sessions(state) where hasNoMainLift(day) {
            var state = state
            let at = try #require(state.mesocycles[0].days.firstIndex { $0.id == day.id })
            state.mesocycles[0].days[at].blocks = [SessionBlockPlan(kind: .main, minutes: 15, slots: Array(day.strengthSlots.prefix(2)))]
            #expect(try sessions(state)[at].plan.items == plan.items.filter(\.isStrength), "\(day.name)")
        }
    }

    /// Half the sets, well short of failure, once there's something to go by: what a cold leaves of a main lift.
    @Test func aColdCutsThemAsItCutsAMainLift() throws {
        let names = ["push-up", "glute-bridge"]
        let yesterday = start.adding(days: -1).at(hour: 17, minute: 0)
        var history: [String: [LoggedSet]] = [:]
        for name in names {
            history[name] = (0..<3).map {
                LoggedSet(exerciseID: name, date: yesterday.addingTimeInterval(Double($0) * 180), loadKg: 0, reps: 15, rating: .orange)
            }
        }
        let eased = lifts(plan(day(names), .cold, history: history))
        #expect(eased.map(\.workSets.count) == [2, 2])
        var asMain = day(names)
        asMain.blocks = [
            SessionBlockPlan(
                kind: .main, minutes: 15,
                slots: asMain.strengthSlots.map { slot in
                    var slot = slot
                    slot.role = .main
                    return slot
                })
        ]
        let main = lifts(plan(asMain, .cold, history: history))
        #expect(eased.map { $0.workSets.map(\.targetRIR) } == main.map { $0.workSets.map(\.targetRIR) })
        #expect(eased.map { $0.workSets.map(\.targetReps) } == main.map { $0.workSets.map(\.targetReps) })
        let well = lifts(plan(asMain, nil, history: history))
        for (cold, day) in zip(eased, well) {
            let (first, usual) = (try #require(cold.workSets.first), try #require(day.workSets.first))
            #expect(cold.workSets.count < day.workSets.count && first.targetRIR > usual.targetRIR, "\(cold.exerciseID)")
        }
    }

    @Test(arguments: Mode.allCases)
    func aDayWithAMainLiftKeepsThatAlone(mode: Mode) throws {
        for days in 1...6 {
            for (day, _, plan) in try sessions(state(days: days, modes: [mode == .crunch ? crunch(30) : .illness(.aboveNeck)]))
            where !hasNoMainLift(day) {
                let main = Set(day.blocks.filter { $0.kind == .main }.flatMap(\.slots).map(\.id))
                #expect(!lifts(plan).isEmpty && lifts(plan).allSatisfy { $0.slotID.map(main.contains) ?? false }, "\(days) days, \(day.name)")
            }
        }
    }

    /// Day by day from setup, each session done as planned: a day with nothing in it was never done, so the program stood still on it.
    @Test("the program goes round while crunch mode or a cold lasts", arguments: [3, 4, 5, 6, 7], Mode.allCases)
    func theProgramGoesOn(days: Int, mode: Mode) throws { try walk(state(days: days, modes: [mode == .crunch ? crunch() : .illness(.aboveNeck)])) }

    /// Push B is one lift then.
    @Test(arguments: [6, 7], Mode.allCases)
    func theProgramGoesOnWithoutBands(days: Int, mode: Mode) throws {
        try walk(state(days: days, modes: [mode == .crunch ? crunch() : .illness(.aboveNeck)], bands: false))
    }

    /// Twice round the program, a session a day.
    func walk(_ setup: LiftState) throws {
        var state = setup
        var done: [UUID?] = []
        let round = state.mesocycles[0].days.map { Optional($0.id) }
        for offset in 0..<(round.count * 2) {
            state.today = start.adding(days: offset)
            state.now = state.today.at(hour: 17, minute: 0)
            let snapshot = snapshot(state, Analyst.analyse(state))
            let plan = try #require(snapshot.plan())
            let environment = try #require(snapshot.environment())
            var live = LiveSession(plan: plan, device: "iPhone", now: state.now)
            var now = state.now
            while let (item, set) = live.current, now < state.now.addingTimeInterval(7_200) {
                now += 120
                live.log(item: item, set: set, reps: 8, loadKg: nil, rating: .orange, environment: environment, now: now)
            }
            let record = live.record(feedback: nil, now: now, timeZone: .current)
            try #require(record.hasContent, "\(plan.title) on day \(offset + 1)")
            done.append(plan.dayID)
            state.sessions.append(record)
        }
        #expect(done == round + round)
    }

    // MARK: What can't be done today

    func day(_ exercises: [String]) -> PlannedDay {
        let slots = exercises.map {
            SlotPlan(exerciseID: $0, role: .accessory, sets: [3], repRange: Fixture.catalog.resolve($0).reps.hypertrophy, restSeconds: 90)
        }
        return PlannedDay(
            name: "Legs B", focus: .legs,
            blocks: [SessionBlockPlan(kind: .main, minutes: 0, slots: []), SessionBlockPlan(kind: .accessory, minutes: 20, slots: slots)])
    }

    func plan(
        _ day: PlannedDay, _ mode: Mode?, avoiding avoided: Set<String> = [], injuries: [Injury] = [], history: [String: [LoggedSet]] = [:]
    ) -> SessionPlan {
        var life = LifeModeEffects()
        life.minimumEffectiveDose = mode == .crunch
        life.lightOnly = mode == .cold
        life.injuries = injuries
        var settings = LiftSettings()
        settings.avoid = avoided
        let profile = Fixture.profile(minutes: 30, access: .bodyweightOnly)
        let block = Mesocycle(
            block: TrainingBlock(kind: .standard, start: start, loadingWeeks: 5), split: .fullBody, days: [day], priorities: [],
            rationale: Rationale(headline: ""), minutesPerSession: 30, phase: .assumedMaintenance, focus: .strength)
        let context = PlanningContext(
            catalog: Fixture.catalog, gym: Gym.preset(.bodyweightOnly, unit: .kg), profile: profile, settings: settings,
            trust: TrustState(experience: profile.experience), phase: .assumedMaintenance, life: life, history: history, bodyweightKg: 80,
            enduranceScore: nil, sessionIndexInWeek: 0)
        return SessionPlanner.plan(day, of: block, on: start, context: context)
    }

    /// Everything but these is on the person's avoid list, so nothing takes another's place.
    func all(but kept: String...) -> Set<String> { Set(Fixture.catalog.all.map(\.id)).subtracting(kept) }

    @Test(arguments: Mode.allCases)
    func whatIsRuledOutStaysOut(mode: Mode) throws {
        let (first, second, third, fourth) = ("push-up", "glute-bridge", "plank", "bodyweight-calf-raise-single")
        let day = day([first, second, third, fourth])
        let done = { (plan: SessionPlan) in lifts(plan).map(\.exerciseID) }
        #expect(done(plan(day, mode)) == [first, second])
        // One of the two is enough, and with neither it's the next that can be done, on its own.
        #expect(done(plan(day, mode, avoiding: all(but: second, third, fourth))) == [second])
        #expect(done(plan(day, mode, avoiding: all(but: third, fourth))) == [third])
        #expect(done(plan(day, mode, avoiding: all(but: fourth))) == [fourth])
        // An injury and what's at hand rule out as they always do: something for the same muscles comes in, or nothing.
        let wrist = Injury(parts: [InjuredPart(.wrist)], severity: .severe, removed: [first, second])
        let hurt = plan(day, mode, injuries: [wrist])
        #expect(!lifts(hurt).isEmpty && lifts(hurt).allSatisfy { !wrist.excludes(Fixture.catalog.resolve($0.exerciseID)) })
        // Nothing left at all: no lift, and a line for each that says why.
        let none = plan(day, mode, avoiding: all())
        #expect(done(none).isEmpty && none.notes.count { $0.hasSuffix("skipped today: nothing suitable with this equipment.") } == 4)
    }

    @Test(arguments: Mode.allCases)
    func aDayWithOneLiftKeepsIt(mode: Mode) {
        #expect(lifts(plan(day(["push-up"]), mode)).map(\.exerciseID) == ["push-up"])
    }
}
