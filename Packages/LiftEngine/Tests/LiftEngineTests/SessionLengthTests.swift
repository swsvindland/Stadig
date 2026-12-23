import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// What a session of each length holds: 30 minutes is the lifts alone, 45 adds cardio, and from an
/// hour mobility and the sauna or steam room are offered after it.
@Suite("Session length")
struct SessionLengthTests {
    func context(_ profile: SharedProfile, settings: LiftSettings = LiftSettings()) -> PlanningContext {
        var gym = Gym.preset(profile.equipment, unit: .kg)
        gym.apparatus.insert(.sauna)
        return PlanningContext(
            catalog: Fixture.catalog, gym: gym, profile: profile, settings: settings, trust: TrustState(experience: profile.experience),
            phase: .assumedMaintenance, life: LifeModeEffects(), history: [:], bodyweightKg: 84, enduranceScore: 50, sessionIndexInWeek: 0)
    }

    /// Every day of a new block at `minutes`, planned for its first day, in a gym with a sauna.
    func plans(minutes: Int, kind: BlockKind = .assessment, goals: [OutcomeGoal] = [.biggerAndStronger]) -> [SessionPlan] {
        let profile = Fixture.profile(days: 3, minutes: minutes, goals: goals, experience: .novice)
        let m = ProgramGenerator.generate(Fixture.input(profile, kind: kind))
        return m.days.map { SessionPlanner.plan($0, of: m, on: Fixture.start, context: context(profile)) }
    }

    func has(_ plan: SessionPlan, _ block: SessionBlockKind) -> Bool { plan.items.contains { $0.block == block } }

    @Test("the rule, length by length")
    func rule() {
        #expect([30, 45, 60, 75, 90].map { SessionLength.hasCardio(minutes: $0) } == [false, true, true, true, true])
        #expect([30, 45, 60, 75, 90].map { SessionLength.offersHeat(minutes: $0) } == [false, false, true, true, true])
        #expect([30, 45, 60].map { SessionLength.offersMobility(minutes: $0, goals: [.leaner]) } == [false, false, true])
        // More mobile keeps the block inside a session with room for cardio.
        #expect([30, 45, 60].map { SessionLength.offersMobility(minutes: $0, goals: [.moreMobile]) } == [false, true, true])
        var off = LiftSettings()
        off.offersMobility = false
        #expect(!off.offersMobility(minutes: 90, goals: [.moreMobile]) && LiftSettings().offersMobility(minutes: 90, goals: []))
    }

    // The first session someone set up for 30 minutes saw: about 34 minutes of lifting, 9 of
    // mobility and 10 of sauna after it, and 20 minutes of Zone 2 for the evening.
    @Test("30 minutes is the lifts alone, inside the 30, with no cardio quest, mobility or sauna", arguments: [BlockKind.assessment, .standard])
    func thirty(kind: BlockKind) {
        for plan in plans(minutes: 30, kind: kind) {
            #expect(plan.estimatedMinutes <= 30, "\(plan.title): \(plan.estimatedMinutes) min")
            #expect(plan.items.allSatisfy { $0.block == .main || $0.block == .accessory }, "\(plan.title)")
            #expect(plan.quests.isEmpty && plan.mobilityMinutes == 0, "\(plan.title)")
        }
    }

    @Test("45 minutes adds cardio, and nothing after")
    func fortyFive() {
        for plan in plans(minutes: 45) {
            #expect(has(plan, .conditioning) && !has(plan, .cooldown) && !has(plan, .recovery), "\(plan.title)")
            #expect(plan.estimatedMinutes <= 45, "\(plan.title): \(plan.estimatedMinutes) min")
        }
    }

    @Test("from an hour, mobility and the sauna are offered after the session", arguments: [60, 75, 90])
    func anHourAndMore(minutes: Int) {
        for plan in plans(minutes: minutes) {
            #expect(has(plan, .conditioning) && has(plan, .cooldown) && has(plan, .recovery), "\(plan.title)")
        }
    }

    @Test("More mobile at 45 minutes keeps the block inside the time; at 30 there's none")
    func moreMobile() {
        let profile = Fixture.profile(days: 3, minutes: 45, goals: [.moreMobile])
        let m = ProgramGenerator.generate(Fixture.input(profile))
        for day in m.days {
            #expect(day.minutes + day.mobilityMinutes <= 45, "\(day.name)")
            let plan = SessionPlanner.plan(day, of: m, on: Fixture.start, context: context(profile))
            #expect(has(plan, .cooldown) && !has(plan, .recovery), "\(plan.title)")
        }
        #expect(plans(minutes: 30, goals: [.moreMobile]).allSatisfy { !has($0, .cooldown) })
    }

    @Test("a day stored with mobility and a cardio quest at 30 minutes plans neither")
    func storedBefore() throws {
        // As the generator built a 30-minute day before: mobility after it and Zone 2 as a quest.
        let profile = Fixture.profile(days: 3, minutes: 30)
        var m = ProgramGenerator.generate(Fixture.input(profile))
        let hour = ProgramGenerator.generate(Fixture.input(Fixture.profile(days: 3, minutes: 60)))
        m.days[0].blocks.append(try #require(hour.days[0].blocks.first { $0.kind == .cooldown }))
        m.days[0].overflow = [OverflowItem(kind: .conditioning, title: "20 min Zone 2", minutes: 20, stat: .endurance)]
        let plan = SessionPlanner.plan(m.days[0], of: m, on: Fixture.start, context: context(profile))
        #expect(!has(plan, .cooldown) && !has(plan, .recovery) && plan.quests.isEmpty)
    }

    @Test("a stored day shows as its length runs it: at 30 no mobility or cardio quest, at 45 the quest stays")
    func storedDayAsShown() throws {
        let hour = ProgramGenerator.generate(Fixture.input(Fixture.profile(days: 3, minutes: 60)))
        var day = hour.days[0]
        day.overflow = [OverflowItem(kind: .conditioning, title: "20 min Zone 2", minutes: 20, stat: .endurance)]
        let thirty = day.inSessionOrder(minutes: 30, settings: LiftSettings(), goals: [])
        #expect(!thirty.blocks.contains { $0.kind == .cooldown } && thirty.overflow.isEmpty)
        let fortyFive = day.inSessionOrder(minutes: 45, settings: LiftSettings(), goals: [])
        #expect(!fortyFive.blocks.contains { $0.kind == .cooldown } && fortyFive.overflow.count == 1)
        #expect(day.inSessionOrder(minutes: 60, settings: LiftSettings(), goals: []).blocks.contains { $0.kind == .cooldown })
    }

    @Test("short on time: an hour's day fitted to 30 minutes today offers nothing after")
    func shortOnTime() {
        let profile = Fixture.profile(days: 3, minutes: 60)
        let input = Fixture.input(profile)
        let m = ProgramGenerator.generate(input)
        let day = ProgramGenerator.refit(m.days[0], minutes: 30, input: input)
        let plan = SessionPlanner.plan(day, of: m, on: Fixture.start, context: context(profile), budgetMinutes: 30)
        #expect(plan.items.allSatisfy { $0.block == .main || $0.block == .accessory } && plan.quests.isEmpty)
        #expect(has(SessionPlanner.plan(m.days[0], of: m, on: Fixture.start, context: context(profile)), .recovery))
    }

    @Test("short on time offers only sessions shorter than the block's own, and the one picked")
    func shortOnTimeOffersLessThanTheBlock() {
        #expect(SessionLength.shortOnTime(budget: 60, picked: nil) == [30, 45])
        #expect(SessionLength.shortOnTime(budget: 90, picked: nil) == [30, 45, 60, 75])
        #expect(SessionLength.shortOnTime(budget: 75, picked: nil) == [30, 45, 60])
        // The block's own length isn't offered, but it stays when it's the one picked.
        #expect(SessionLength.shortOnTime(budget: 45, picked: 45) == [30, 45])
        #expect(SessionLength.shortOnTime(budget: 45, picked: nil) == [30])
        #expect(SessionLength.shortOnTime(budget: 45, picked: 60) == [30, 60])
        // Nothing is shorter than thirty.
        #expect(SessionLength.shortOnTime(budget: 30, picked: nil) == [])
        #expect(SessionLength.shortOnTime(budget: 30, picked: 30) == [30])
        // A budget that isn't one of the lengths (a life mode's cap) offers what is under it.
        #expect(SessionLength.shortOnTime(budget: 50, picked: nil) == [30, 45])
        #expect(SessionLength.shortOnTime(budget: 20, picked: nil) == [])
    }

    @Test("the weakest mobility test's reason says what this length does with it", arguments: [30, 45, 60])
    func limiterReason(minutes: Int) throws {
        var input = Fixture.input(Fixture.profile(minutes: minutes))
        input.agility = Agility.analyse([MobilityResult(test: .hip9090, day: Fixture.start, value: 1)], today: Fixture.start)
        let m = ProgramGenerator.generate(input)
        let reason = try #require(m.priorities.first { $0.source == .agility }?.reason)
        let expected = [
            30: "Hips is your weakest mobility test, so a drill for it goes in a main lift's rests.",
            45: "Hips is your weakest mobility test. Sessions of an hour or more end with a few minutes there.",
            60: "Hips is your weakest mobility test, so every session ends with a few minutes there.",
        ]
        #expect(reason == expected[minutes])
    }

    @Test("a light aerobic base says where cardio would work on it when 30 minutes has none")
    func enduranceReason() throws {
        // Under an hour of cardio a week: the engine is lagging, the benchmark isn't.
        let lagging = Endurance.analyse(
            vo2Max: nil, restingHeartRate: nil, benchmarks: [], hrrTrend: nil, weeklyConditioningMinutes: 20, sex: .male, age: 34)
        let thirty = ProgramGenerator.generate(Fixture.input(Fixture.profile(minutes: 30), endurance: lagging))
        #expect(
            thirty.priorities.first { $0.source == .endurance }?.reason
                == "Your aerobic base is light. Sessions of 45 minutes or more give cardio time for it.")
        let fortyFive = ProgramGenerator.generate(Fixture.input(Fixture.profile(minutes: 45), endurance: lagging))
        #expect(
            fortyFive.priorities.first { $0.source == .endurance }?.reason == "Your aerobic base is light, so cardio can run five minutes longer.")
    }

    @Test("the length set is the most a session runs: past an hour it aims for the hour")
    func aim() {
        #expect([30, 45, 60, 75, 90].map { SessionLength.aim(ceiling: $0) } == [30, 45, 60, 60, 60])
    }

    @Test("90 minutes: the first weeks aim for the hour, the weeks the block builds to run longer but never past 90")
    func ceiling() {
        let profile = Fixture.profile(days: 4, minutes: 90)
        let m = ProgramGenerator.generate(Fixture.input(profile))
        let hour = ProgramGenerator.generate(Fixture.input(Fixture.profile(days: 4, minutes: 60)))
        #expect(m.minutesPerSession == 90)
        var settings = LiftSettings()
        settings.offersMobility = false
        func minutes(_ m: Mesocycle, week: Int) -> [Int] {
            let day = Fixture.start.adding(weeks: week)
            return m.days.map { SessionPlanner.plan($0, of: m, on: day, context: context(profile, settings: settings)).estimatedMinutes }
        }
        let building = m.block.loadingWeeks / 2
        for week in 0..<m.block.loadingWeeks {
            #expect(minutes(m, week: week).allSatisfy { $0 <= 90 }, "week \(week + 1)")
            if week < building {
                #expect(minutes(m, week: week) == minutes(hour, week: week), "week \(week + 1) is an hour's")
            } else {
                #expect(minutes(m, week: week).reduce(0, +) > minutes(hour, week: week).reduce(0, +), "week \(week + 1) runs longer")
            }
        }
        // Lifts the block has, at more sets: never another exercise.
        #expect(m.days.map { $0.strengthSlots.map(\.exerciseID) } == hour.days.map { $0.strengthSlots.map(\.exerciseID) })
        #expect(m.rationale.reasons.contains("Upper / lower, 4 days a week, about an hour each, running up to 90 minutes as the block builds."))
    }

    @Test("an assessment past an hour aims for the hour every week: its weeks are alike")
    func assessmentDoesNotStretch() {
        let m = ProgramGenerator.generate(Fixture.input(Fixture.profile(days: 3, minutes: 90), kind: .assessment))
        let hour = ProgramGenerator.generate(Fixture.input(Fixture.profile(days: 3, minutes: 60), kind: .assessment))
        func shape(_ m: Mesocycle) -> [[String]] { m.days.map { $0.strengthSlots.map { "\($0.exerciseID) \($0.sets)" } } }
        #expect(shape(m) == shape(hour))
        #expect(m.rationale.reasons.contains("Full body, 3 days a week, about an hour each, within your 90 minutes."))
    }

    @Test("setup's hint says what a session of each length holds")
    func summary() {
        #expect(SessionLength.summary(minutes: 30, goals: []) == "The lifts alone: two big lifts, with a mobility drill in their rests.")
        #expect(SessionLength.summary(minutes: 45, goals: []) == "Lifts, then up to 12 minutes of cardio.")
        #expect(
            SessionLength.summary(minutes: 45, goals: [.moreMobile])
                == "Lifts, up to 12 minutes of cardio, then mobility, all inside the 45 minutes.")
        #expect(
            SessionLength.summary(minutes: 60, goals: [.fitter])
                == "Lifts, then up to 25 minutes of cardio. Mobility, and a sauna if your gym has one, are offered after.")
        #expect(
            SessionLength.summary(minutes: 90, goals: [])
                == "Sessions aim for about an hour, running up to 90 minutes as a block builds. Lifts, then up to 20 minutes of cardio. Mobility, and a sauna if your gym has one, are offered after."
        )
        #expect(
            SessionLength.summary(minutes: 75, goals: [.moreMobile])
                == "Sessions aim for about an hour, running up to 75 minutes as a block builds. Lifts, up to 20 minutes of cardio, then mobility, all inside the hour. A sauna, if your gym has one, is offered after."
        )
    }

    @Test("Settings' hint leaves out cardio and mobility when they're turned off")
    func summaryFollowsTheSettings() {
        var settings = LiftSettings()
        settings.includeConditioning = false
        #expect(SessionLength.summary(minutes: 45, goals: [], settings: settings) == "The lifts alone.")
        #expect(
            SessionLength.summary(minutes: 45, goals: [.moreMobile], settings: settings) == "Lifts, then mobility, all inside the 45 minutes.")
        settings.offersMobility = false
        #expect(
            SessionLength.summary(minutes: 60, goals: [], settings: settings) == "The lifts alone. A sauna, if your gym has one, is offered after.")
        settings.includeConditioning = true
        #expect(
            SessionLength.summary(minutes: 60, goals: [.moreMobile], settings: settings)
                == "Lifts, then up to 20 minutes of cardio. A sauna, if your gym has one, is offered after.")
    }

    @Test(
        "a deload says what stays only where the session has it",
        arguments: [(30, ""), (45, " Easy cardio stays."), (60, " Mobility and easy cardio stay.")])
    func deloadNote(minutes: Int, stays: String) throws {
        let profile = Fixture.profile(days: 3, minutes: minutes)
        let m = ProgramGenerator.generate(Fixture.input(profile))
        let deload = Fixture.start.adding(days: m.block.loadingWeeks * 7)
        let plan = SessionPlanner.plan(m.days[0], of: m, on: deload, context: context(profile))
        #expect(plan.notes.contains("Deload: fewer sets, lighter, nowhere near failure.\(stays)"), "\(plan.notes)")
    }
}
