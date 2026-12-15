import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// A session runs lifts, then cardio, then an optional mobility block after the session's time.
@Suite("Lifts, then cardio, then mobility")
struct SessionOrderTests {
    static func slot(_ role: SlotRole, id: UUID = UUID()) -> SlotPlan {
        SlotPlan(id: id, exerciseID: "back-squat", role: role, sets: [3], repRange: RepRange(6, 10), restSeconds: 90)
    }

    static let limiterSlotIDs = [UUID()]
    static let cooldownSlotIDs = [UUID(), UUID()]

    /// A day as the old generator built it: warm-up and limiter first, a cool-down last.
    static let legacyDay = PlannedDay(
        name: "Full body", focus: .full,
        blocks: [
            SessionBlockPlan(kind: .warmup, minutes: 5, slots: [slot(.warmup)]),
            SessionBlockPlan(kind: .limiter, minutes: 4, slots: limiterSlotIDs.map { slot(.mobility, id: $0) }),
            SessionBlockPlan(kind: .main, minutes: 30, slots: [slot(.main)]),
            SessionBlockPlan(kind: .accessory, minutes: 10, slots: [slot(.accessory)]),
            SessionBlockPlan(kind: .conditioning, minutes: 11, slots: [slot(.conditioning)]),
            SessionBlockPlan(kind: .cooldown, minutes: 5, slots: cooldownSlotIDs.map { slot(.stretch, id: $0) }),
        ])

    var legacyDay: PlannedDay { Self.legacyDay }
    var limiterSlotIDs: [UUID] { Self.limiterSlotIDs }
    var cooldownSlotIDs: [UUID] { Self.cooldownSlotIDs }

    @Test func mobilityIsOutsideTheDaysMinutes() {
        #expect(legacyDay.minutes == 5 + 4 + 30 + 10 + 11)  // the cool-down (mobility) block isn't counted
        #expect(legacyDay.mobilityMinutes == 5)
    }

    @Test func oldDaysPlanInTheNewOrder() {
        let day = legacyDay.inSessionOrder(offeringMobility: true)
        #expect(day.blocks.map(\.kind) == [.main, .accessory, .conditioning, .cooldown])
        // The limiter's drills come first in the mobility block, then the old cool-down's stretches; ids kept.
        #expect(day.blocks.last?.slots.map(\.id) == limiterSlotIDs + cooldownSlotIDs)
        // Its minutes are the block's own estimate, not the old blocks' 4 + 5: three slots of 3 × 8 reps,
        // each set 24 s and 15 s to get into it, 351 s in all.
        #expect(day.mobilityMinutes == 6)
        // Left out, so is the warm-up's time: what's shown is the session's.
        #expect(day.minutes == 30 + 10 + 11)
        #expect(legacyDay.inSessionOrder(offeringMobility: false).blocks.map(\.kind) == [.main, .accessory, .conditioning])
    }

    @Test func mobilityAfterTrainingIsOnUnlessTurnedOff() throws {
        let old = try JSONDecoder().decode(LiftSettings.self, from: JSONEncoder().encode(LiftSettings()))
        #expect(old.mobilityAfterTraining == nil && old.offersMobility)
        var off = LiftSettings()
        off.offersMobility = false
        #expect(off.mobilityAfterTraining == false && !off.offersMobility)
    }

    @Test func blockLabels() {
        #expect(SessionBlockKind.cooldown.label == "Mobility")
        #expect(SessionBlockKind.limiter.label == "Mobility drills")
        #expect(
            SessionBlockKind.cooldown.isOptionalExtra && SessionBlockKind.recovery.isOptionalExtra && !SessionBlockKind.conditioning.isOptionalExtra)
    }

    static let catalog = ExerciseCatalog()

    @Test func anUpperDaysMobilityIsDrillsStretchesAndBandWork() {
        let slots = MobilityBlock.slots(
            area: .shoulders, drills: 2, lifts: ["barbell-bench-press", "barbell-row"].map(Self.catalog.resolve),
            catalog: Self.catalog.all, availability: nil)
        #expect(slots.filter { $0.role == .mobility }.count == 2 + 2)  // two drills, a band move and one for the wrists
        #expect(slots.filter { $0.role == .stretch }.count == 3)
        #expect((6 * 60...10 * 60).contains(MobilityBlock.seconds(of: slots)))
    }

    @Test func aLowerDayHasNoBandWork() {
        let slots = MobilityBlock.slots(
            area: .hips, drills: 2, lifts: ["barbell-back-squat", "barbell-hip-thrust"].map(Self.catalog.resolve),
            catalog: Self.catalog.all, availability: nil)
        let bandIDs = Set(Drills.bandWork(in: Self.catalog.all, availability: nil).map(\.id))
        #expect(!slots.isEmpty && slots.allSatisfy { !bandIDs.contains($0.exerciseID) })
    }

    @Test func moreMobileGetsThreeDrills() {
        let slots = MobilityBlock.slots(
            area: .shoulders, drills: 3, lifts: [Self.catalog.resolve("machine-chest-fly")], catalog: Self.catalog.all, availability: nil)
        let drills = Drills.mobility(for: .shoulders, in: Self.catalog.all, availability: nil).prefix(3).map(\.id)
        #expect(slots.prefix(3).map(\.exerciseID) == Array(drills))
        #expect(slots.prefix(3).allSatisfy { $0.role == .mobility })
    }

    @Test("each set is its hold, or its reps at 3 s each, and 15 s to get into it")
    func secondsAddUpSetsRepsAndHolds() {
        let timed = SlotPlan(exerciseID: "a", role: .stretch, sets: [1], repRange: RepRange(1, 1), restSeconds: 10, seconds: 45)
        let reps = SlotPlan(exerciseID: "b", role: .mobility, sets: [2], repRange: RepRange(8, 8), restSeconds: 15)
        #expect(MobilityBlock.seconds(of: []) == 0)
        #expect(MobilityBlock.seconds(of: [timed, reps]) == (45 + 15) + 2 * (8 * 3 + 15))
        #expect(MobilityBlock.minutes(0) == 0 && MobilityBlock.minutes(1) == 1 && MobilityBlock.minutes(60) == 1 && MobilityBlock.minutes(61) == 2)
    }

    @Test func cardioWindows() {
        #expect(ProgramGenerator.cardioWindow(minutes: 30, raised: false) == nil)
        #expect(ProgramGenerator.cardioWindow(minutes: 45, raised: false) == 8...12)
        #expect(ProgramGenerator.cardioWindow(minutes: 60, raised: false) == 10...20)
        #expect(ProgramGenerator.cardioWindow(minutes: 60, raised: true) == 10...25)
        // Past an hour a session aims for the hour, and cardio has the hour's slice.
        #expect(ProgramGenerator.cardioWindow(minutes: 90, raised: false) == 10...20)
        #expect(ProgramGenerator.cardioWindow(minutes: 120, raised: true) == 10...25)
    }

    @Test func anHourIsLiftsThenTwentyMinutesOfCardioThenMobility() {
        let m = ProgramGenerator.generate(Fixture.input(Fixture.profile(days: 4, minutes: 60)))
        for day in m.days {
            #expect(!day.blocks.contains { $0.kind == .warmup || $0.kind == .limiter })
            #expect(day.blocks.map(\.kind) == day.blocks.map(\.kind).sorted())
            #expect(day.blocks.last?.kind == .cooldown && (5...14).contains(day.mobilityMinutes), "\(day.name): \(day.mobilityMinutes) min")
            #expect(day.minutes <= 60, "\(day.name) is \(day.minutes) min")
            #expect((10...20).contains(Fixture.conditioning(day)), "\(day.name): \(Fixture.conditioning(day)) min of cardio")
        }
        #expect(m.days.contains { !Fixture.borrowed($0) })
        for day in m.days where !Fixture.borrowed(day) { #expect(Fixture.conditioning(day) == 20, "\(day.name)") }
    }

    @Test func fitterAndALaggingBaseGetFiveMoreMinutes() {
        let fitter = ProgramGenerator.generate(Fixture.input(Fixture.profile(minutes: 60, goals: [.fitter])))
        #expect(fitter.days.contains { !Fixture.borrowed($0) })
        for day in fitter.days where !Fixture.borrowed(day) { #expect(Fixture.conditioning(day) == 25, "\(day.name)") }
        // Under an hour of cardio a week: the engine is lagging, the benchmark isn't.
        let lagging = Endurance.analyse(
            vo2Max: nil, restingHeartRate: nil, benchmarks: [], hrrTrend: nil,
            weeklyConditioningMinutes: 20, sex: .male, age: 34)
        let base = ProgramGenerator.generate(Fixture.input(Fixture.profile(minutes: 60, goals: [.stronger]), endurance: lagging))
        #expect(base.days.contains { !Fixture.borrowed($0) })
        for day in base.days where !Fixture.borrowed(day) { #expect(Fixture.conditioning(day) == 25, "\(day.name)") }
        #expect(base.priorities.contains { $0.reason == "Your aerobic base is light, so cardio gets five more minutes." })
    }

    @Test("a stalled benchmark gets intervals, not five more minutes")
    func aStalledBenchmarkKeepsTheSlice() {
        // Two hours of cardio a week, so the base is fine; the same floors twice, so the benchmark has stalled.
        let stalled = Endurance.analyse(
            vo2Max: nil, restingHeartRate: nil,
            benchmarks: [
                BenchmarkResult(benchmark: .stairs10min, day: Fixture.start.adding(days: -35), value: 60),
                BenchmarkResult(benchmark: .stairs10min, day: Fixture.start.adding(days: -5), value: 60),
            ],
            hrrTrend: nil, weeklyConditioningMinutes: 120, sex: .male, age: 34)
        #expect(stalled.benchmarkLagging && !stalled.engineLagging)
        let m = ProgramGenerator.generate(Fixture.input(Fixture.profile(minutes: 60, goals: [.stronger]), endurance: stalled))
        #expect(m.days.contains { !Fixture.borrowed($0) })
        for day in m.days where !Fixture.borrowed(day) { #expect(Fixture.conditioning(day) == 20, "\(day.name)") }
        let styles = m.days.flatMap { $0.blocks.filter { $0.kind == .conditioning }.flatMap(\.slots) }.compactMap(\.conditioning?.style)
        #expect(!styles.isEmpty && styles.allSatisfy { $0 == .intervals })
        #expect(m.priorities.contains { $0.reason == "Your conditioning benchmark hasn't moved, so the post-lift block uses intervals." })
    }

    @Test func moreMobilePutsMobilityInsideTheHour() {
        let m = ProgramGenerator.generate(Fixture.input(Fixture.profile(minutes: 60, goals: [.moreMobile])))
        for day in m.days {
            #expect(day.minutes + day.mobilityMinutes <= 60, "\(day.name): \(day.minutes) + \(day.mobilityMinutes) min")
            let drills = day.blocks.last?.slots.filter { Fixture.catalog.resolve($0.exerciseID).kind == .mobility }
            #expect(drills?.count == 3, "\(day.name)")
        }
    }

    @Test("with mobility off the block is still built, so turning it on brings it back, but no session plans it")
    func mobilityOffPlansNone() {
        var settings = LiftSettings()
        settings.offersMobility = false
        let m = ProgramGenerator.generate(Fixture.input(Fixture.profile(), settings: settings))
        // The program is the same whatever the setting: only the session and what shows a day leave it out.
        func shape(_ m: Mesocycle) -> [[String]] {
            m.days.map { $0.blocks.map { "\($0.kind) \($0.minutes): \($0.slots.map { "\($0.exerciseID) \($0.sets)" })" } }
        }
        #expect(shape(m) == shape(ProgramGenerator.generate(Fixture.input(Fixture.profile()))))
        #expect(m.days.allSatisfy { $0.blocks.contains { $0.kind == .cooldown } })
        #expect(m.days.allSatisfy { !$0.inSessionOrder(offeringMobility: false).blocks.contains { $0.kind == .cooldown } })
        for day in m.days {
            let plan = SessionPlanner.plan(day, of: m, on: Fixture.start, context: context(offersMobility: false))
            #expect(!plan.items.contains { $0.block == .cooldown } && plan.mobilityMinutes == 0, "\(day.name)")
        }
    }

    @Test("more mobile keeps no time for the block when mobility is off")
    func moreMobileWithMobilityOffKeepsNoTime() {
        var off = LiftSettings()
        off.offersMobility = false
        let mobile = ProgramGenerator.generate(Fixture.input(Fixture.profile(minutes: 60, goals: [.moreMobile]), settings: off))
        let kept = ProgramGenerator.generate(Fixture.input(Fixture.profile(minutes: 60, goals: [.moreMobile])))
        // With the time kept the lifting has less of the hour; without it, it has the whole of it.
        #expect(zip(mobile.days, kept.days).contains { $0.minutes > $1.minutes })
        for day in mobile.days { #expect(day.blocks.last?.kind == .cooldown, "\(day.name): built all the same") }
    }

    /// The three stretches a mobility block built from these lifts has.
    static func stretches(for lifts: [SlotPlan]) -> [String] {
        var seen = Set<Muscle>()
        let muscles = lifts.flatMap { Fixture.catalog.resolve($0.exerciseID).primaryMuscles }.filter { seen.insert($0).inserted }
        return Drills.stretches(for: muscles, in: Fixture.catalog.all).prefix(3).map(\.id)
    }

    static func blockStretches(_ day: PlannedDay) -> [String]? { day.blocks.last?.slots.filter { $0.role == .stretch }.map(\.exerciseID) }

    @Test("the mobility block stretches what the fit kept, not the accessories it cut")
    func mobilityStretchesWhatTheFitKept() throws {
        for day in ProgramGenerator.generate(Fixture.input(Fixture.profile(days: 4, minutes: 45, goals: [.stronger]))).days {
            #expect(Self.blockStretches(day) == Self.stretches(for: day.strengthSlots), "\(day.name)")
        }
        // A full day cut to 45 minutes stretches what's left of it: a six-day week's hour-long push day
        // loses a lift whose muscles had a stretch.
        let full = try #require(ProgramGenerator.generate(Fixture.input(Fixture.profile(days: 6, minutes: 60))).days.first)
        let cut = ProgramGenerator.refit(full, minutes: 45, input: Fixture.input(Fixture.profile(days: 6, minutes: 45)))
        #expect(cut.strengthSlots.count < full.strengthSlots.count)
        #expect(Self.blockStretches(cut) == Self.stretches(for: cut.strengthSlots))
        #expect(Self.blockStretches(cut) != Self.stretches(for: full.strengthSlots))
    }

    @Test("more mobile's time is never overrun by the mobility block the fit's lifts would make")
    func moreMobilesTimeIsNeverOverrun() {
        // Today's library can't make a generated block outgrow its time: child's pose, the one longer
        // stretch, adds 15 s, and no block of three drills falls within 15 s of a whole minute. So this
        // holds the invariant, and the fallback that keeps it has its own test below.
        let m = ProgramGenerator.generate(Fixture.input(Fixture.profile(days: 4, minutes: 45, goals: [.moreMobile]), kind: .assessment))
        for day in m.days { #expect(day.minutes + day.mobilityMinutes <= 45, "\(day.name): \(day.minutes) + \(day.mobilityMinutes) min") }
    }

    @Test("a block that would outgrow the time kept for it gives way to the one the time was sized from")
    func aFittedBlockKeepsToItsTime() {
        let short = SlotPlan(exerciseID: "lat-stretch", role: .stretch, sets: [1], repRange: RepRange(1, 1), restSeconds: 10, seconds: 40)
        var long = short
        long.exerciseID = "childs-pose"
        long.seconds = 50
        // 40 + 15 s is a minute; 50 + 15 s is two.
        #expect(MobilityBlock.minutes(of: [short]) == 1 && MobilityBlock.minutes(of: [long]) == 2)
        #expect(MobilityBlock.fitted([long], reserved: 1, sizedFrom: [short]) == [short])
        #expect(MobilityBlock.fitted([long], reserved: 2, sizedFrom: [short]) == [long])
        // No time kept (everyone but More mobile): the block is the kept lifts', however long.
        #expect(MobilityBlock.fitted([long], reserved: nil, sizedFrom: []) == [long])
    }

    @Test func theWeakestAreasDrillsSayWhy() throws {
        let plain = ProgramGenerator.generate(Fixture.input(Fixture.profile()))
        #expect(!plain.days.flatMap(\.slots).contains { ($0.reason ?? "").hasPrefix("Your weakest mobility test") })
        var input = Fixture.input(Fixture.profile())
        input.agility = Agility.analyse([MobilityResult(test: .hip9090, day: Fixture.start, value: 1)], today: Fixture.start)
        let limiter = try #require(input.agility?.limiter)
        for day in ProgramGenerator.generate(input).days {
            let slots = try #require(day.blocks.last { $0.kind == .cooldown }?.slots)
            let drills = Drills.mobility(for: limiter, in: Fixture.catalog.all, availability: nil).prefix(2).map(\.id)
            #expect(slots.prefix(2).map(\.exerciseID) == drills, "\(day.name)")
            #expect(slots.prefix(2).allSatisfy { $0.reason == "Your weakest mobility test: \(limiter.label.lowercased())." })
            #expect(slots.dropFirst(2).filter { $0.role == .stretch }.allSatisfy { $0.reason == nil }, "stretches don't say it")
            // Light work says why it's there: it isn't the weak area's.
            let light = [MobilityBlock.bandWorkReason, MobilityBlock.wristReason]
            #expect(slots.dropFirst(2).filter { $0.role == .mobility }.allSatisfy { light.contains($0.reason ?? "") })
        }
    }

    @Test("more mobile in 30 minutes keeps its time for lifting and gets the block after it")
    func moreMobileInAShortSessionReservesNothing() {
        let profile = Fixture.profile(days: 3, minutes: 30, goals: [.moreMobile])
        let m = ProgramGenerator.generate(Fixture.input(profile))
        var off = LiftSettings()
        off.offersMobility = false
        let without = ProgramGenerator.generate(Fixture.input(profile, settings: off))
        for (day, plain) in zip(m.days, without.days) {
            let drills = day.blocks.last?.slots.filter { Fixture.catalog.resolve($0.exerciseID).kind == .mobility }
            #expect(day.blocks.last?.kind == .cooldown && drills?.count == 3, "\(day.name)")
            // The lifting is what it would be with no mobility at all.
            #expect(day.minutes == plain.minutes, "\(day.name)")
            #expect(day.strengthSlots.map { "\($0.exerciseID) \($0.sets)" } == plain.strengthSlots.map { "\($0.exerciseID) \($0.sets)" })
        }
    }

    // MARK: Planning a stored day

    static let profile = Fixture.profile(days: 4, minutes: 60)

    func context(offersMobility: Bool = true, sauna: Bool = false) -> PlanningContext {
        var settings = LiftSettings()
        settings.offersMobility = offersMobility
        var gym = Gym.preset(Self.profile.equipment, unit: .kg)
        if sauna { gym.apparatus.insert(.sauna) }
        return PlanningContext(
            catalog: Fixture.catalog, gym: gym, profile: Self.profile,
            settings: settings, trust: TrustState(experience: Self.profile.experience), phase: .assumedMaintenance,
            life: LifeModeEffects(), history: [:], bodyweightKg: 84, enduranceScore: 50, sessionIndexInWeek: 0)
    }

    /// A generated block with `day` as its first day, so the plan has a real mesocycle around it.
    func mesocycle(holding day: PlannedDay, minutes: Int = 60) -> Mesocycle {
        var m = ProgramGenerator.generate(Fixture.input(Fixture.profile(days: 4, minutes: minutes)))
        m.days[0] = day
        m.minutesPerSession = minutes
        return m
    }

    @Test func aStoredDayPlansLiftsFirstAndMobilityLast() {
        let m = mesocycle(holding: legacyDay)
        let plan = SessionPlanner.plan(legacyDay, of: m, on: Fixture.start, context: context())
        #expect(plan.items.first?.block == .main)
        #expect(!plan.items.contains { $0.block == .warmup || $0.block == .limiter })
        #expect(plan.items.filter { $0.block != .recovery }.last?.block == .cooldown)
        #expect(plan.items.filter { $0.block == .cooldown }.map(\.slotID) == (limiterSlotIDs + cooldownSlotIDs).map { Optional($0) })
        #expect(plan.minutesBudget == m.minutesPerSession)
    }

    @Test func theSaunaStaysLastAfterMobility() {
        var day = legacyDay
        let sauna = SlotPlan(exerciseID: "sauna", role: .recovery, sets: [1], repRange: RepRange(1, 1), restSeconds: 0, seconds: 600)
        day.blocks.append(SessionBlockPlan(kind: .recovery, minutes: 10, slots: [sauna]))
        let plan = SessionPlanner.plan(day, of: mesocycle(holding: day), on: Fixture.start, context: context(sauna: true))
        let kinds = plan.items.map(\.block)
        let firstRecovery = kinds.firstIndex(of: .recovery)
        #expect(firstRecovery != nil)
        #expect(kinds.lastIndex(of: .cooldown) ?? .max < firstRecovery ?? 0)
        #expect(kinds.drop { $0 != .recovery }.allSatisfy { $0 == .recovery })
        #expect(plan.items.first { $0.block == .recovery }?.slotID == sauna.id)
    }

    @Test func mobilityOffDropsTheBlockAtPlanTime() {
        let plan = SessionPlanner.plan(legacyDay, of: mesocycle(holding: legacyDay), on: Fixture.start, context: context(offersMobility: false))
        #expect(!plan.items.contains { $0.block == .cooldown })
        #expect(plan.mobilityMinutes == 0)
        #expect(plan.items.first?.block == .main)
    }

    @Test func theMinimumDosePlansNoMobility() {
        var ctx = context()
        ctx.life.minimumEffectiveDose = true
        let plan = SessionPlanner.plan(legacyDay, of: mesocycle(holding: legacyDay), on: Fixture.start, context: ctx)
        #expect(!plan.items.isEmpty && plan.items.allSatisfy { $0.block == .main || $0.block == .recovery })
    }

    @Test func aShorterDayCarriesItsOwnBudget() {
        let m = mesocycle(holding: legacyDay)
        let plan = SessionPlanner.plan(legacyDay, of: m, on: Fixture.start, context: context(), budgetMinutes: 45)
        #expect(plan.minutesBudget == 45)
    }

    @Test func mobilityIsOutsideTheEstimate() {
        let m = mesocycle(holding: legacyDay)
        let with = SessionPlanner.plan(legacyDay, of: m, on: Fixture.start, context: context())
        let without = SessionPlanner.plan(legacyDay, of: m, on: Fixture.start, context: context(offersMobility: false))
        #expect(with.estimatedMinutes == without.estimatedMinutes)
        #expect(with.mobilityMinutes > 0)
    }

    @Test func theUnderYourHourNoteCountsMobility() {
        // Lifts and cardio come to about 48 of 60 minutes: under the hour by 12, but with the
        // mobility block's ~10 on top the day is within ten minutes of it, so there's nothing to explain.
        var day = legacyDay
        day.blocks[2].slots = [Self.slot(.main), Self.slot(.main)].enumerated().map {
            var s = $1
            s.sets = [4 - $0]
            return s
        }
        day.blocks[3].slots = [Self.slot(.accessory), Self.slot(.accessory)].enumerated().map {
            var s = $1
            s.sets = [3 - $0]
            return s
        }
        var cardio = Self.slot(.conditioning)
        cardio.conditioning = ConditioningPlan(minutes: 20, zones: 2...2, style: .steady)
        day.blocks[4].slots = [cardio]
        let hold = Self.slot(.stretch)
        day.blocks[5].slots = [hold, hold].map {
            var s = $0
            s.id = UUID()
            s.sets = [1]
            s.seconds = 300
            return s
        }
        day.blocks[1].slots = []
        let m = mesocycle(holding: day)
        let with = SessionPlanner.plan(day, of: m, on: Fixture.start, context: context())
        let without = SessionPlanner.plan(day, of: m, on: Fixture.start, context: context(offersMobility: false))
        #expect((46...50).contains(with.estimatedMinutes), "\(with.estimatedMinutes) min of lifts and cardio")
        #expect((9...11).contains(with.mobilityMinutes), "\(with.mobilityMinutes) min of mobility")
        #expect(!with.notes.contains { $0.contains("minutes today") })
        #expect(without.notes.contains { $0.hasPrefix("About \(without.estimatedMinutes) minutes today, under your 60") })
    }

    @Test func aPlanSavedBeforeTheBudgetReadsWithout() throws {
        let m = mesocycle(holding: legacyDay)
        let plan = SessionPlanner.plan(legacyDay, of: m, on: Fixture.start, context: context())
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(plan)) as? [String: Any])
        #expect(json["minutesBudget"] as? Int == 60)
        json["minutesBudget"] = nil
        let old = try JSONDecoder().decode(SessionPlan.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(old.minutesBudget == nil)
        #expect(old.items.count == plan.items.count)
    }

    // MARK: Asking before mobility runs past the hour

    static let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    static let environment = SessionEnvironment(
        catalog: Fixture.catalog, gym: Gym.preset(.fullGym, unit: .kg), trust: TrustState(prior: 0.5),
        phase: NutritionPhase.assumedMaintenance.effects, bodyweightKg: 80, history: [:], enduranceScore: 50, heartRateGuidedRest: false)
    var environment: SessionEnvironment { Self.environment }

    /// A 60-minute session with about ten minutes of mobility and a sauna, every lift and cardio item skipped
    /// `reachedAfter` minutes in, so the person stands at the start of mobility, reached then.
    func atMobility(budget: Int? = 60, reachedAfter minutes: Double = 0) -> LiveSession {
        var day = legacyDay
        let sauna = SlotPlan(exerciseID: "sauna", role: .recovery, sets: [1], repRange: RepRange(1, 1), restSeconds: 0, seconds: 600)
        day.blocks.append(SessionBlockPlan(kind: .recovery, minutes: 10, slots: [sauna]))
        var plan = SessionPlanner.plan(day, of: mesocycle(holding: day), on: Fixture.start, context: context(sauna: true))
        plan.minutesBudget = budget
        // Ten minutes of mobility, near enough, however the drills were planned: nine sets of a 51 s hold
        // and 15 s to get into it are 594 s.
        let drills = plan.items.indices.filter { plan.items[$0].block == .cooldown }
        let drillSets = drills.map { plan.items[$0].sets.count }.reduce(0, +)
        for index in drills { plan.items[index].seconds = 600 / drillSets - 15 }
        var live = LiveSession(plan: plan, device: "Test", now: Self.t0)
        for index in live.items.indices where !live.items[index].plan.block.isOptionalExtra {
            live.skip(item: index, now: Self.t0 + minutes * 60)
        }
        return live
    }

    @Test func asksOnlyWhenMobilityWouldRunPastTheHour() {
        let live = atMobility()
        #expect(!live.mobilityAsks(now: Self.t0 + 49 * 60))  // 49 + 10 <= 60
        #expect(live.mobilityAsks(now: Self.t0 + 55 * 60))
        #expect(live.mobilityPromptText(now: Self.t0 + 55 * 60) == "You're at 0:55. Mobility is about 10 more minutes.")
        #expect(live.mobilityPromptText(now: Self.t0 + 72 * 60).hasPrefix("You're at 1:12. "))
    }

    @Test func onceStartedItIsntInterrupted() throws {
        var live = atMobility()
        #expect(live.mobilityAsks(now: Self.t0 + 70 * 60))
        let drill = try #require(live.items.firstIndex { $0.plan.block == .cooldown })
        live.log(item: drill, set: 0, reps: 8, loadKg: nil, rating: nil, environment: environment, now: Self.t0 + 56 * 60)
        #expect(!live.mobilityAsks(now: Self.t0 + 70 * 60))
    }

    @Test func skippingOneDrillTurnsTheAskOff() throws {
        var live = atMobility()
        live.skip(item: try #require(live.items.firstIndex { $0.plan.block == .cooldown }), now: Self.t0 + 56 * 60)
        #expect(!live.mobilityAsks(now: Self.t0 + 70 * 60))
    }

    // The question is settled once, when the person reaches mobility (`mobilityReached(since:)`): each
    // device keeps that time and asks `mobilityAsks(now:)` at it.

    @Test("reached with time for it, mobility doesn't ask, however long the rest before it")
    func reachedInsideTheHourNeverAsks() throws {
        var live = atMobility(reachedAfter: 45)
        let reached = try #require(live.mobilityReached(since: nil))
        #expect(reached == Self.t0 + 45 * 60, "the change that brought them there")
        #expect(!live.mobilityAsks(now: reached))  // 45 + 10 <= 60
        // The hour passes before the first drill, and something changes that leaves them there.
        let sauna = try #require(live.items.firstIndex { $0.plan.block == .recovery })
        live.skip(item: sauna, now: Self.t0 + 62 * 60)
        #expect(live.mobilityReached(since: reached) == reached)
        #expect(!live.mobilityAsks(now: reached))
        // Asked on the clock instead, it would stop them now.
        #expect(live.mobilityAsks(now: Self.t0 + 62 * 60))
    }

    @Test("reached past its time, it asks")
    func reachedPastTheHourAsks() throws {
        let live = atMobility(reachedAfter: 55)
        let reached = try #require(live.mobilityReached(since: nil))
        #expect(live.mobilityAsks(now: reached))
        #expect(live.mobilityPromptText(now: reached) == "You're at 0:55. Mobility is about 10 more minutes.")
    }

    @Test("a drill logged after reaching it settles the question")
    func aLoggedDrillAsksNothing() throws {
        var live = atMobility(reachedAfter: 55)
        let reached = try #require(live.mobilityReached(since: nil))
        let drill = try #require(live.items.firstIndex { $0.plan.block == .cooldown })
        live.log(item: drill, set: 0, reps: 8, loadKg: nil, rating: nil, environment: environment, now: Self.t0 + 56 * 60)
        #expect(live.mobilityReached(since: reached) == reached)
        #expect(live.mobilityBegun && !live.mobilityAsks(now: reached))
    }

    @Test("it's reached only at mobility: at a lift or past it there's none, and coming back is a new arrival")
    func reachedOnlyAtMobility() throws {
        var live = atMobility(reachedAfter: 50)
        let reached = try #require(live.mobilityReached(since: nil))
        var back = live
        back.items[0].skipped = false
        #expect(back.mobilityReached(since: reached) == nil)
        back.skip(item: 0, now: Self.t0 + 58 * 60)
        #expect(back.mobilityReached(since: nil) == Self.t0 + 58 * 60)
        live.skipMobility(now: Self.t0 + 51 * 60)
        #expect(live.mobilityReached(since: reached) == nil)
    }

    @Test("mobility counts as done when a set of it was logged, not when its sets were skipped")
    func mobilityDoneIsASetLogged() throws {
        var live = atMobility()
        #expect(!live.loggedMobility && !live.mobilityBegun)
        let drills = live.items.indices.filter { live.items[$0].plan.block == .cooldown }
        let first = try #require(drills.first)
        for set in live.items[first].sets.indices { live.skipSet(item: first, set: set, now: Self.t0 + 50 * 60) }
        #expect(live.items[first].isDone && !live.items[first].skipped)
        #expect(live.mobilityBegun && !live.loggedMobility)
        live.log(item: drills[1], set: 0, reps: 8, loadKg: nil, rating: nil, environment: environment, now: Self.t0 + 51 * 60)
        #expect(live.loggedMobility)
    }

    @Test("a minute or less of mobility left is about 1 more minute, never 0")
    func aMinuteLeftIsOneMinute() throws {
        var live = atMobility()
        let drills = live.items.indices.filter { live.items[$0].plan.block == .cooldown }
        let first = try #require(drills.first)
        for index in drills.dropFirst() { live.skip(item: index, now: Self.t0) }
        for set in live.items[first].sets.indices.dropFirst() { live.skipSet(item: first, set: set, now: Self.t0) }
        live.items[first].plan.seconds = 30
        #expect(live.mobilityPromptText(now: Self.t0 + 59 * 60) == "You're at 0:59. Mobility is about 1 more minute.")
    }

    @Test("the Plan's mobility minutes are the session's, for a day stored before the new order and a new one")
    func planAndSessionAgreeOnMobility() {
        let m = ProgramGenerator.generate(Fixture.input(Fixture.profile(days: 4, minutes: 60)))
        for day in m.days + [legacyDay] {
            let shown = day.inSessionOrder(offeringMobility: true)
            let plan = SessionPlanner.plan(day, of: mesocycle(holding: day), on: Fixture.start, context: context())
            #expect(shown.mobilityMinutes > 0 && shown.mobilityMinutes == plan.mobilityMinutes, "\(day.name)")
        }
    }

    @Test func noBudgetNeverAsks() {
        let live = atMobility(budget: nil)
        #expect(!live.mobilityAsks(now: Self.t0 + 55 * 60))
        #expect(!live.mobilityAsks(now: Self.t0 + 500 * 60))
    }

    @Test func doesntAskWhileLiftsAreOpen() {
        var live = atMobility()
        live.items[0].skipped = false
        #expect(!live.mobilityAsks(now: Self.t0 + 70 * 60))
    }

    @Test func skipGoesToTheSauna() {
        var live = atMobility()
        let skipped = live.skipMobility(now: Self.t0 + 55 * 60)
        #expect(!skipped.isEmpty)
        #expect(live.current.map { live.items[$0.item].plan.block } == .recovery)
        let again = live.skipMobility(now: Self.t0 + 56 * 60)
        #expect(again.isEmpty)
    }

    @Test func watchSkipsReachThePhone() {
        let live = atMobility()
        var watch = live
        var phone = live
        let skipped = watch.skipMobility()
        #expect(!skipped.isEmpty)
        for id in skipped {
            let applied = phone.apply(.skip(item: id), environment: environment)
            #expect(applied)
        }
        #expect(phone.items.filter { $0.plan.block == .cooldown }.allSatisfy { $0.isDone })
        #expect(phone.items.filter { $0.plan.block == .cooldown }.allSatisfy { $0.skipped })
    }

    @Test func theProgressIsSaidInWholePercent() {
        var live = DockSupport.session([DockSupport.curl()])
        live.addSet(item: 0, now: DockSupport.start)
        let work = live.items[0].sets.indices.filter { live.items[0].sets[$0].prescription.kind != .warmup }
        #expect(live.percentDone == 0)
        // One work set in three is 33.3%, and two in three 66.7%: each to the nearest.
        live.skipSet(item: 0, set: work[0], now: DockSupport.start)
        #expect(work.count == 3 && live.percentDone == 33)
        live.skipSet(item: 0, set: work[1], now: DockSupport.start)
        #expect(live.percentDone == 67)
        live.skipSet(item: 0, set: work[2], now: DockSupport.start)
        #expect(live.percentDone == 100)
    }

    @Test func optionalExtrasDontCountTowardProgress() {
        var live = atMobility()
        live = LiveSession(plan: live.plan, device: "Test", now: Self.t0)
        #expect(live.progress == 0)
        for index in live.items.indices where !live.items[index].plan.block.isOptionalExtra {
            for set in live.items[index].sets.indices { live.skipSet(item: index, set: set, now: Self.t0) }
        }
        #expect(live.items.contains { $0.plan.block == .cooldown && !$0.isDone })
        #expect(live.progress == 1)
    }
}
