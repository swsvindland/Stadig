import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// The mobility block as it's worked out for the day it's done: one test, drills that rotate, stretches
/// for what was trained and light work for the shoulders and wrists.
@Suite("Today's mobility block")
struct MobilityTodayTests {
    static let catalog = Fixture.catalog
    static let today = Fixture.start

    static func result(_ test: MobilityTest, _ value: Double, daysAgo: Int = 1, painful: Bool = false) -> MobilityResult {
        MobilityResult(test: test, day: today.adding(days: -daysAgo), value: value, painful: painful)
    }

    /// Every current test at its best, each area measured a day longer ago than the one before it.
    static var allClean: [MobilityResult] {
        MobilityTest.current.enumerated().map { result($1, $1.measure == .seconds ? 60 : 3, daysAgo: $0 + 1) }
    }

    static func context(
        _ results: [MobilityResult], done: [String: Day] = [:], goals: [OutcomeGoal] = [.biggerAndStronger],
        life: LifeModeEffects = LifeModeEffects(),
        avoid: Set<String> = [], on day: Day = today
    ) -> PlanningContext {
        let profile = Fixture.profile(goals: goals)
        var settings = LiftSettings()
        settings.avoid = avoid
        var context = PlanningContext(
            catalog: catalog, gym: Gym.preset(.fullGym, unit: .kg), profile: profile, settings: settings,
            trust: TrustState(experience: profile.experience), phase: .assumedMaintenance, life: life, history: [:], bodyweightKg: 84,
            enduranceScore: 50, sessionIndexInWeek: 0)
        context.mobility = MobilityHistory(agility: Agility.analyse(results, today: day), lastDone: done)
        return context
    }

    static let week = ProgramGenerator.generate(Fixture.input(Fixture.profile()))

    static func block(_ plan: SessionPlan) -> [PlannedItem] { plan.items.filter { $0.block == .cooldown } }
    static func test(_ plan: SessionPlan) -> MobilityTest? { block(plan).compactMap { MobilityTest(exerciseID: $0.exerciseID) }.first }
    static func drills(_ plan: SessionPlan) -> [String] {
        block(plan).map(\.exerciseID).filter { catalog.resolve($0).kind == .mobility && MobilityTest(exerciseID: $0) == nil }
    }
    static func light(_ plan: SessionPlan) -> [String] { block(plan).map(\.exerciseID).filter { catalog.resolve($0).kind == .warmup } }

    static func plan(_ day: PlannedDay, on date: Day = today, of m: Mesocycle = week, _ context: PlanningContext, minutes: Int? = nil) -> SessionPlan
    {
        SessionPlanner.plan(day, of: m, on: date, context: context, budgetMinutes: minutes)
    }

    // MARK: What's in it

    @Test("the weak area's test comes first, then two drills for it, up to three stretches, then light work")
    func composition() throws {
        let context = Self.context([Self.result(.kneeToWallFist, 1)])
        for day in Self.week.days {
            let plan = Self.plan(day, context)
            let items = Self.block(plan)
            #expect(MobilityTest(exerciseID: try #require(items.first).exerciseID) == .kneeToWallFist, "\(day.name)")
            #expect(items.filter { MobilityTest(exerciseID: $0.exerciseID) != nil }.count == 1, "one test a session")
            let drills = Self.drills(plan)
            #expect(drills.count == 2 && drills.allSatisfy { Self.catalog.resolve($0).mobilityTargets.contains(.ankles) }, "\(drills)")
            #expect((1...3).contains(items.filter { $0.role == .stretch && Self.catalog.resolve($0.exerciseID).kind == .stretch }.count))
            #expect((6...11).contains(plan.mobilityMinutes), "\(day.name): \(plan.mobilityMinutes) min")
            #expect(Set(items.map(\.id)).count == items.count && Set(items.map(\.exerciseID)).count == items.count)
        }
    }

    @Test("a hold is planned for its minute, a rated test for one set to rate")
    func testItems() throws {
        let hold = try #require(Self.block(Self.plan(Self.week.days[0], Self.context([Self.result(.deepSquatHold, 20)]))).first)
        #expect(hold.exerciseID == MobilityTest.deepSquatHold.exerciseID && hold.seconds == 60 && hold.sets.count == 1)
        let rated = try #require(Self.block(Self.plan(Self.week.days[0], Self.context([Self.result(.openBook, 1)]))).first)
        #expect(rated.exerciseID == MobilityTest.openBook.exerciseID && rated.seconds == nil && rated.sets.count == 1)
        #expect(hold.reason == "Your weakest area: hips. A test each session shows it moving.")
    }

    @Test("pressing days get a band move and something for the wrists, pulling days two band moves, leg days neither")
    func lightWork() {
        func lifts(_ ids: [String]) -> [Exercise] { ids.map(Self.catalog.resolve) }
        func light(_ ids: [String]) -> [Exercise] {
            MobilityBlock.slots(area: .hips, drills: 2, lifts: lifts(ids), catalog: Self.catalog.all, availability: nil)
                .filter { $0.reason == MobilityBlock.bandWorkReason || $0.reason == MobilityBlock.wristReason }.map {
                    Self.catalog.resolve($0.exerciseID)
                }
        }
        let wrists = Set(Drills.wristWork(in: Self.catalog.all, availability: nil).map(\.id))
        let bands = Set(Drills.bandWork(in: Self.catalog.all, availability: nil).map(\.id))
        let press = light(["barbell-bench-press", "barbell-row"]).map(\.id)
        #expect(press.count == 2 && bands.contains(press[0]) && wrists.contains(press[1]), "\(press)")
        let pull = light(["barbell-row", "pull-up"]).map(\.id)
        #expect(pull.count == 2 && bands.isSuperset(of: pull), "\(pull)")
        #expect(light(["barbell-back-squat", "conventional-deadlift"]).isEmpty)
    }

    @Test("with no analysis to go by, the block the program stored is what runs")
    func withoutHistory() {
        var context = Self.context([])
        context.mobility = nil
        let day = Self.week.days[0]
        #expect(Self.block(Self.plan(day, context)).map(\.slotID) == (day.blocks.last?.slots.map(\.id) ?? []).map(Optional.some))
        #expect(Self.test(Self.plan(day, context)) == nil)
    }

    @Test("sessions of 30 and 45 minutes have no block, so no test")
    func shortSessions() {
        for minutes in [30, 45] { #expect(Self.block(Self.plan(Self.week.days[0], Self.context([]), minutes: minutes)).isEmpty) }
    }

    // MARK: Which test

    @Test("with nothing weak, sessions take the area measured longest ago, and say so")
    func cycle() throws {
        let plan = Self.plan(Self.week.days[0], Self.context(Self.allClean))
        #expect(Self.test(plan) == .openBook)
        #expect(Self.block(plan).first?.reason == "Nothing's weak, so sessions go round the areas. This time: upper back.")
        #expect(Self.drills(plan).allSatisfy { Self.catalog.resolve($0).mobilityTargets.contains(.thoracicSpine) })
        // Nothing taken yet is nothing weak either: the first area.
        let fresh = Self.plan(Self.week.days[0], Self.context([]))
        #expect(Self.test(fresh) == .hip9090 && Self.block(fresh).first?.reason == "Not tested yet: hips.")
    }

    @Test("an injury that loads the weak area's test moves on to the next area, drills and all")
    func injured() {
        var life = LifeModeEffects()
        life.injuries = [Injury(parts: [InjuredPart(.ankle)], severity: .severe)]
        #expect(
            life.excludes(MobilityTest.kneeToWallFist.exercise) && !life.excludes(MobilityTest.openBook.exercise), "the fixture rules the ankle out")
        let plan = Self.plan(
            Self.week.days[0], Self.context(Self.allClean.filter { $0.test != .kneeToWallFist } + [Self.result(.kneeToWallFist, 0)], life: life))
        #expect(Self.test(plan) == .openBook)
        #expect(Self.block(plan).allSatisfy { !life.excludes(Self.catalog.resolve($0.exerciseID)) })
        #expect(!plan.notes.contains { $0.contains("skipped today") }, "a test left out needs no note")
    }

    @Test("no test on a sick day, and an area that hurts is neither tested nor drilled")
    func sickOrSore() {
        var life = LifeModeEffects()
        life.lightOnly = true
        let sick = Self.plan(Self.week.days[0], Self.context([Self.result(.toeTouch, 1)], life: life))
        #expect(Self.test(sick) == nil && !Self.block(sick).isEmpty)
        let everywhere = MobilityTest.current.map { Self.result($0, 1, painful: true) }
        let sore = Self.plan(Self.week.days[0], Self.context(everywhere))
        #expect(Self.test(sore) == nil && Self.drills(sore).isEmpty && Self.block(sore).contains { $0.role == .stretch })
    }

    // MARK: Which drills

    @Test("drills rotate: every one for the area comes round before any repeats, and a day's are always the same")
    func rotation() {
        let all = Drills.mobility(for: .hips, in: Self.catalog.all, availability: nil).map(\.id)
        var done: [String: Day] = [:]
        var seen: [String] = []
        var date = Self.today
        while seen.count < all.count {
            let context = Self.context([Self.result(.hip9090, 1)], done: done)
            let picked = Self.drills(Self.plan(Self.week.days[0], context))
            #expect(picked == Self.drills(Self.plan(Self.week.days[0], context)))
            #expect(picked.count == 2)
            seen += picked
            for id in picked { done[id] = date }
            date = date.adding(days: 2)
        }
        #expect(Set(seen) == Set(all) && seen.count <= all.count + 1, "\(seen.count) picked of \(all.count)")
    }

    @Test("band moves and wrist work rotate too, and what's on the avoid list never comes up")
    func lightWorkRotates() throws {
        let day = Self.week.days[0]
        let first = Self.light(Self.plan(day, Self.context([])))
        try #require(!first.isEmpty, "the first day is an upper day")
        let done = Dictionary(uniqueKeysWithValues: first.map { ($0, Self.today) })
        #expect(Set(Self.light(Self.plan(day, Self.context([], done: done)))).isDisjoint(with: first))
        let avoiding = Set(first).union(Self.drills(Self.plan(day, Self.context([]))))
        let avoided = Self.block(Self.plan(day, Self.context([], avoid: avoiding)))
        #expect(avoiding.isDisjoint(with: avoided.map(\.exerciseID)))
        #expect(avoided.allSatisfy { $0.substitutedFor == nil }, "another is picked, not stood in for")
    }

    // MARK: More mobile

    @Test("more mobile gets three drills and the test, inside the time the session keeps", arguments: [45, 60])
    func moreMobile(minutes: Int) {
        let goals: [OutcomeGoal] = [.moreMobile]
        let m = ProgramGenerator.generate(Fixture.input(Fixture.profile(minutes: minutes, goals: goals)))
        for worst in [MobilityTest.hip9090, .deepSquatHold, .kneeToWallFist, .openBook] {
            let context = Self.context([Self.result(worst, 1)], goals: goals)
            for day in m.days {
                let plan = Self.plan(day, of: m, context, minutes: minutes)
                #expect(Self.test(plan) == worst && Self.drills(plan).count == 3, "\(day.name)")
                #expect(plan.mobilityMinutes <= day.mobilityMinutes, "\(day.name): \(plan.mobilityMinutes) of \(day.mobilityMinutes) min kept")
                #expect(day.minutes + day.mobilityMinutes <= minutes)
            }
        }
    }

    @Test("a block that would run past its time loses its last moves first, never the test")
    func trimming() {
        let lifts = ["barbell-bench-press", "barbell-row"].map(Self.catalog.resolve)
        let whole = MobilityBlock.slots(area: .hips, test: .hip9090, drills: 3, lifts: lifts, catalog: Self.catalog.all, availability: nil)
        let minutes = MobilityBlock.minutes(of: whole)
        #expect(MobilityBlock.trimmed(whole, to: minutes) == whole && MobilityBlock.trimmed(whole, to: nil) == whole)
        let cut = MobilityBlock.trimmed(whole, to: minutes - 2)
        #expect(MobilityBlock.minutes(of: cut) <= minutes - 2 && cut == Array(whole.prefix(cut.count)) && cut.count < whole.count)
        #expect(MobilityBlock.trimmed(whole, to: 0) == Array(whole.prefix(1)))
    }

    // MARK: Days and their screens

    @Test("a day shown ahead has the block a session planned now would")
    func shownAhead() {
        let context = Self.context([Self.result(.toeTouch, 1)])
        for day in Self.week.days {
            let shown = day.inSessionOrder(minutes: 60, context: context)
            let plan = Self.plan(day, context)
            #expect(shown.blocks.last?.slots.map(\.exerciseID) == Self.block(plan).map(\.exerciseID))
            #expect(shown.mobilityMinutes == plan.mobilityMinutes && shown.minutes == day.inSessionOrder(offeringMobility: true).minutes)
        }
    }

    @Test("a platform with no controls for a test yet plans the block without one")
    func withoutTests() {
        var context = Self.context([Self.result(.toeTouch, 1)])
        context.mobility?.offersTest = false
        let plan = Self.plan(Self.week.days[0], context)
        #expect(Self.test(plan) == nil && Self.drills(plan).count == 2)
        #expect(Self.drills(plan).allSatisfy { Self.catalog.resolve($0).mobilityTargets.contains(.hamstrings) })
    }
}
