import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// A Stadig Lift session on a day with one work set of bench, enough to count as training.
private func session(on day: Day, feedback: SessionFeedback? = nil, title: String = "Upper A") -> SessionRecord {
    let start = day.at(hour: 18, minute: 0)
    let set = LoggedSet(exerciseID: "barbell-bench-press", date: start, kind: .working, loadKg: 60, reps: 8, targetReps: 8, rating: .orange)
    return SessionRecord(
        start: start, end: start.addingTimeInterval(3600), title: title, exercises: [ExerciseLog(exerciseID: set.exerciseID, sets: [set])],
        feedback: feedback)
}

private let cut = NutritionPhase(kind: .cut, source: .macroTrack)
private let bulk = NutritionPhase(kind: .leanBulk, source: .macroTrack)

@Suite("The week's questions")
struct WeekReviewTests {
    /// Monday 19 October 2026.
    let monday = Fixture.start
    let bjj = RecurringActivity(activity: .bjj, weekdays: [.tuesday, .thursday], minutes: 90, intensity: 8, timeOfDay: .evening)

    @Test("Sunday asks about the week ending that day; every other day about the week before")
    func whichWeek() {
        #expect(WeekReview.weekAsked(on: monday.adding(days: 6)) == monday)
        #expect(WeekReview.weekAsked(on: monday.adding(days: 7)) == monday)
        #expect(WeekReview.weekAsked(on: monday.adding(days: 12)) == monday)
        #expect(WeekReview.weekAsked(on: monday.adding(days: 13)) == monday.adding(days: 7))
    }

    @Test("Each session in order, and each regular class with nothing logged within a day of it")
    func whatsAsked() throws {
        let today = monday.adding(days: 8)
        let sessions = [session(on: monday.adding(days: 3)), session(on: monday), session(on: monday.adding(days: 9))]
        // Thursday's class logged on Friday counts, as Discipline reads it; Tuesday's has nothing.
        let logged = ActivityLog(type: .bjj, start: monday.adding(days: 4).at(hour: 19, minute: 0), minutes: 60)
        let review = try #require(
            WeekReview.due(
                today: today, sessions: sessions, activities: [logged], recurring: [bjj], answers: [], since: monday.adding(days: -30)))
        #expect(review.week == monday)
        #expect(review.sessions.map(\.day) == [monday, monday.adding(days: 3)])
        #expect(review.classes.map(\.day) == [monday.adding(days: 1)])
        #expect(review.asksRecovered && !review.complete)

        // Went logs the class as declared: its minutes and effort, that evening, from the declaration.
        let went = try #require(review.classes.first).log(timeZone: .current)
        #expect(went.type == .bjj && went.minutes == 90 && went.intensity == 8 && went.day == monday.adding(days: 1))
        #expect(went.source == .declared(bjj.id))
    }

    @Test("A class said Didn't, a week put away, or every question answered isn't asked again")
    func answered() throws {
        let today = monday.adding(days: 8)
        let sessions = [session(on: monday)]
        func due(_ answers: WeekAnswers) -> WeekReview? {
            WeekReview.due(today: today, sessions: sessions, activities: [], recurring: [bjj], answers: [answers], since: monday)
        }
        var answers = WeekAnswers(week: monday.adding(days: 3))
        #expect(answers.week == monday, "kept against its Monday")
        answers.skipped = [ClassDay(recurringID: bjj.id, day: monday.adding(days: 1))]
        #expect(try #require(due(answers)).classes.map(\.day) == [monday.adding(days: 3)])

        answers.skipped.append(ClassDay(recurringID: bjj.id, day: monday.adding(days: 3)))
        answers = answers.setting(.hard, for: sessions[0].id)
        #expect(due(answers) != nil, "recovering is still unanswered")
        answers.recovered = .mostly
        #expect(due(answers) == nil, "all answered puts it away")

        #expect(due(WeekAnswers(week: monday, putAway: true)) == nil)
        // A tap on the chosen answer takes it back.
        #expect(answers.setting(nil, for: sessions[0].id).effort(for: sessions[0].id) == nil)
    }

    @Test("A week with nothing in it isn't asked about, nor classes from before the person started")
    func nothing() {
        let today = monday.adding(days: 8)
        #expect(WeekReview.due(today: today, sessions: [], activities: [], recurring: [], answers: [], since: monday) == nil)
        #expect(
            WeekReview.due(today: today, sessions: [], activities: [], recurring: [bjj], answers: [], since: monday.adding(days: 7)) == nil)
        let late = WeekReview.due(today: today, sessions: [], activities: [], recurring: [bjj], answers: [], since: monday.adding(days: 2))
        #expect(late?.classes.map(\.day) == [monday.adding(days: 3)])
        #expect(late?.asksRecovered == false)
    }

    @Test("One record a week, whichever device answers")
    func oneID() {
        #expect(WeekAnswers(week: monday).id == WeekAnswers(week: monday.adding(days: 5), recovered: .yes).id)
        #expect(WeekAnswers(week: monday).id != WeekAnswers(week: monday.adding(days: 7)).id)
    }
}

@Suite("Sets that climb")
struct VolumeStepsTests {
    let monday = Fixture.start

    func answers(_ recovered: Recovered?, _ efforts: [SessionEffort], for sessions: [SessionRecord]) -> WeekAnswers {
        var answers = WeekAnswers(week: monday, recovered: recovered)
        for (session, effort) in zip(sessions, efforts) { answers = answers.setting(effort, for: session.id) }
        return answers
    }

    @Test("How a week reads, outside a cut and in one")
    func reading() {
        let week = [session(on: monday), session(on: monday.adding(days: 2))]
        func read(_ recovered: Recovered?, _ efforts: [SessionEffort], deficit: Bool = false, sessions: [SessionRecord]? = nil) -> WeekReading {
            VolumeSteps.reading(answers(recovered, efforts, for: sessions ?? week), sessions: sessions ?? week, deficit: deficit)
        }
        #expect(read(.yes, [.aboutRight, .hard]) == .good)
        #expect(read(.mostly, [.aboutRight, .easy]) == .good)
        #expect(read(.mostly, [.aboutRight, .hard]) == .hold)
        #expect(read(.notReally, [.easy, .easy]) == .poor)
        #expect(read(.yes, [.tooMuch, .easy]) == .poor)
        #expect(read(nil, [.easy, .easy]) == .unknown, "nothing said about recovering")
        #expect(VolumeSteps.reading(nil, sessions: week, deficit: false) == .unknown)
        #expect(read(.yes, [], sessions: []) == .unknown, "no session to recover from")
        // A cut climbs only on a plain yes with nothing hard.
        #expect(read(.yes, [.aboutRight, .easy], deficit: true) == .good)
        #expect(read(.yes, [.aboutRight, .hard], deficit: true) == .hold)
        #expect(read(.mostly, [.easy, .easy], deficit: true) == .hold)
        // What "How was it?" said that week: beat up after half the sessions is poor; joint pain holds.
        let beaten = [
            session(on: monday, feedback: SessionFeedback(soreness: 3, energy: 1)), session(on: monday.adding(days: 2), feedback: SessionFeedback()),
        ]
        #expect(read(.yes, [.easy, .easy], sessions: beaten) == .poor)
        let sore = [session(on: monday, feedback: SessionFeedback(jointPain: [.knee])), session(on: monday.adding(days: 2))]
        #expect(read(.yes, [.easy, .easy], sessions: sore) == .hold)
    }

    @Test("Good weeks climb to the phase's cap, a poor one steps back, and only the block's finished loading weeks count")
    func steps() {
        // Starts on a Wednesday: its first Monday is the 26th.
        let block = TrainingBlock(kind: .standard, start: monday.adding(days: 2), loadingWeeks: 5)
        var readings: [Day: WeekReading] = [:]
        func steps(on today: Day, cap: Int) -> Int { VolumeSteps.steps(in: block, today: today, cap: cap) { readings[$0] ?? .unknown } }
        readings[monday] = .poor  // before the block: never read
        for week in 1...4 { readings[monday.adding(weeks: week)] = .good }
        #expect(steps(on: monday.adding(weeks: 1).adding(days: 6), cap: 3) == 0, "this week's own answers count from next week")
        #expect(steps(on: monday.adding(weeks: 2), cap: 3) == 1)
        #expect(steps(on: monday.adding(weeks: 4), cap: 3) == 3)
        #expect(steps(on: monday.adding(weeks: 4), cap: 2) == 2)
        #expect(steps(on: monday.adding(weeks: 4), cap: 1) == 1)
        readings[monday.adding(weeks: 3)] = .poor
        #expect(steps(on: monday.adding(weeks: 4), cap: 3) == 1, "good, good, then poor")
        #expect(steps(on: monday.adding(weeks: 5), cap: 3) == 2)
        #expect(VolumeSteps.steps(in: block, today: monday.adding(weeks: 5), cap: 0) { _ in .good } == 0)
        // Phase caps: a cut climbs one step, maintenance two, a surplus three.
        #expect(VolumeSteps.cap(for: cut) == 1 && VolumeSteps.cap(for: .assumedMaintenance) == 2 && VolumeSteps.cap(for: bulk) == 3)
    }

    @Test("Stalled lifts first outside a cut, then the main lifts; in a cut the accessories first; one set each, under the caps")
    func choosing() {
        let ids = (0..<5).map { _ in UUID() }
        let candidates = [
            VolumeSteps.Candidate(slotID: ids[0], exerciseID: "squat", role: .main, sets: 3),
            VolumeSteps.Candidate(slotID: ids[1], exerciseID: "bench", role: .main, sets: 5),
            VolumeSteps.Candidate(slotID: ids[2], exerciseID: "row", role: .accessory, sets: 3),
            VolumeSteps.Candidate(slotID: ids[3], exerciseID: "curl", role: .accessory, sets: 4),
            VolumeSteps.Candidate(slotID: ids[4], exerciseID: "plank", role: .accessory, sets: 2),
        ]
        #expect(VolumeSteps.chosen(candidates, steps: 2, stalled: [], deficit: false) == [ids[0], ids[2]], "bench and curls are at their caps")
        #expect(VolumeSteps.chosen(candidates, steps: 2, stalled: ["plank"], deficit: false) == [ids[4], ids[0]])
        #expect(VolumeSteps.chosen(candidates, steps: 2, stalled: ["plank"], deficit: true) == [ids[2], ids[4]], "a cut's stall isn't a reason")
        #expect(VolumeSteps.chosen(candidates, steps: 9, stalled: [], deficit: false).count == 3)
        #expect(VolumeSteps.chosen(candidates, steps: 0, stalled: [], deficit: false).isEmpty)
    }
}

@Suite("Rests from how you rest")
struct RestHabitsTests {
    let start = Fixture.start.at(hour: 18, minute: 0)

    /// One session's work sets of a lift, each after `rest` seconds, on target unless `missed`.
    func sets(_ id: String, at start: Date, rests: [Int], missed: Set<Int> = []) -> [LoggedSet] {
        var date = start
        var sets = [LoggedSet(exerciseID: id, date: date, kind: .working, loadKg: 60, reps: 8, targetReps: 8, rating: .orange)]
        for (i, rest) in rests.enumerated() {
            date = date.addingTimeInterval(TimeInterval(rest + 30))
            sets.append(
                LoggedSet(
                    exerciseID: id, date: date, kind: .working, loadKg: 60, reps: missed.contains(i) ? 6 : 8, targetReps: 8,
                    rating: missed.contains(i) ? .red : .orange, restBeforeSeconds: rest + 24))
        }
        return sets
    }

    @Test("The median rest of the last two sessions, rounded up to 15 seconds, once the sets hold up")
    func learned() {
        let older = sets("row", at: start.addingTimeInterval(-7 * 86_400), rests: [200, 200, 200])
        let last = sets("row", at: start.addingTimeInterval(-3 * 86_400), rests: [95, 100])
        let latest = sets("row", at: start, rests: [100, 110])
        #expect(RestHabits.learned(history: ["row": older + last + latest]) == ["row": 105])
        // Too few rests to go on.
        #expect(RestHabits.learned(history: ["row": latest]).isEmpty)
        // Short rests that cost reps teach nothing, so the plan goes back to its own.
        let costly = sets("row", at: start, rests: [90, 90, 90, 90], missed: [1, 2])
        #expect(RestHabits.learned(history: ["row": costly]).isEmpty)
        // Sets logged together after the fact weren't rested for.
        let batch = sets("row", at: start, rests: [0, 0, 0, 0])
        #expect(RestHabits.learned(history: ["row": batch]).isEmpty)
    }

    @Test("Only ever shorter, by 15 seconds or more, and never under the lift's minimum")
    func adjusted() {
        let plan = RestPlan(target: 180, minimum: 120, heartRateGuided: false)
        #expect(RestHabits.adjusted(plan, learned: 135).target == 135)
        #expect(RestHabits.adjusted(plan, learned: 90).target == 120)
        #expect(RestHabits.adjusted(plan, learned: 170).target == 180, "less than a step of the timer")
        #expect(RestHabits.adjusted(plan, learned: 240).target == 180, "a long rest changes nothing")
        #expect(RestHabits.adjusted(plan, learned: nil) == plan)
    }
}

@Suite("Planning with the week's questions")
struct WeekPlanningTests {
    func context(_ profile: SharedProfile, phase: NutritionPhase = .assumedMaintenance) -> PlanningContext {
        PlanningContext(
            catalog: Fixture.catalog, gym: Gym.preset(profile.equipment, unit: .kg), profile: profile, settings: LiftSettings(),
            trust: TrustState(experience: profile.experience), phase: phase, life: LifeModeEffects(), history: [:], bodyweightKg: 80,
            enduranceScore: 50, sessionIndexInWeek: 0)
    }

    func workSets(_ plan: SessionPlan) -> [String: Int] {
        // As volume counts them: a rest-pause or drop set is the two sets it stands in for.
        Dictionary(plan.items.filter(\.isStrength).map { ($0.exerciseID, $0.workSets.reduce(0) { $0 + $1.volumeSets }) }, uniquingKeysWith: +)
    }

    @Test("Steps add a set to that many lifts, say so, and are dropped when the session wouldn't fit")
    func extraSets() throws {
        let profile = Fixture.profile(minutes: 90)
        let m = ProgramGenerator.generate(Fixture.input(profile))
        let day = Fixture.start.adding(weeks: 1)
        var context = context(profile)
        let base = SessionPlanner.plan(m.days[0], of: m, on: day, context: context, budgetMinutes: 240)
        context.volumeSteps = 2
        let more = SessionPlanner.plan(m.days[0], of: m, on: day, context: context, budgetMinutes: 240)
        let before = workSets(base)
        let after = workSets(more)
        #expect(after.values.reduce(0, +) == before.values.reduce(0, +) + 2)
        #expect(after.filter { before[$0.key] != $0.value }.count == 2, "one set on each of two lifts")
        #expect(more.notes.contains { $0.hasPrefix("One more set on ") && $0.hasSuffix("you've been recovering well.") })
        #expect(more.estimatedMinutes > base.estimatedMinutes)

        // Time decides: with no room past the plan as it was, nothing is added.
        let tight = SessionPlanner.plan(m.days[0], of: m, on: day, context: context, budgetMinutes: base.estimatedMinutes)
        #expect(workSets(tight) == before)
        #expect(!tight.notes.contains { $0.hasPrefix("One more set") })

        // Not in the deload, nor the block's assessment.
        let deload = SessionPlanner.plan(m.days[0], of: m, on: m.block.effectiveDeloadStart, context: context, budgetMinutes: 240)
        #expect(!deload.notes.contains { $0.hasPrefix("One more set") })
        let assessment = ProgramGenerator.generate(Fixture.input(profile, kind: .assessment))
        let finding = SessionPlanner.plan(assessment.days[0], of: assessment, on: day, context: context, budgetMinutes: 240)
        #expect(!finding.notes.contains { $0.hasPrefix("One more set") })
    }

    @Test("In a cut the extra set goes to an accessory, and a stall outside one puts its lift first")
    func whichLift() throws {
        let profile = Fixture.profile(minutes: 90)
        let m = ProgramGenerator.generate(Fixture.input(profile))
        let day = Fixture.start.adding(weeks: 1)
        func added(phase: NutritionPhase, stalled: Set<String> = []) -> [String] {
            var context = context(profile, phase: phase)
            let before = workSets(SessionPlanner.plan(m.days[0], of: m, on: day, context: context, budgetMinutes: 240))
            context.volumeSteps = 1
            context.stalled = stalled
            let after = workSets(SessionPlanner.plan(m.days[0], of: m, on: day, context: context, budgetMinutes: 240))
            return after.filter { before[$0.key] != $0.value }.map(\.key)
        }
        let items = SessionPlanner.plan(m.days[0], of: m, on: day, context: context(profile), budgetMinutes: 240).items.filter(\.isStrength)
        let mains = Set(items.filter { $0.role == .main }.map(\.exerciseID))
        let accessories = items.filter { $0.role == .accessory }.map(\.exerciseID)
        #expect(added(phase: .assumedMaintenance).allSatisfy(mains.contains))
        #expect(added(phase: cut).allSatisfy { accessories.contains($0) })
        let last = try #require(accessories.last)
        #expect(added(phase: bulk, stalled: [last]) == [last])
    }

    @Test("A learned rest shortens the planned one, to its floor, and the plan says why")
    func learnedRest() throws {
        let profile = Fixture.profile(minutes: 90)
        let m = ProgramGenerator.generate(Fixture.input(profile))
        let day = Fixture.start.adding(weeks: 1)
        var context = context(profile)
        // The first day with a lift whose rest has room to come down.
        let (planned, base, lift) = try #require(
            m.days.lazy.compactMap { planned -> (PlannedDay, SessionPlan, PlannedItem)? in
                let base = SessionPlanner.plan(planned, of: m, on: day, context: context)
                return base.items.first { $0.isStrength && $0.rest.target - $0.rest.minimum >= 30 }.map { (planned, base, $0) }
            }.first)
        context.learnedRests = [lift.exerciseID: 1]
        let shorter = SessionPlanner.plan(planned, of: m, on: day, context: context)
        let after = try #require(shorter.items.first { $0.exerciseID == lift.exerciseID })
        #expect(after.rest.target == lift.rest.minimum)
        #expect(shorter.estimatedMinutes <= base.estimatedMinutes)
        #expect(shorter.notes.contains { $0.hasPrefix("Shorter rests on ") })
    }
}

@Suite("A lifter answering the week's questions")
struct WeekQuestionsSimulationTests {
    let gym = Gym.preset(.fullGym, unit: .kg)

    /// Four sessions a week from the block's start to the day before `today`, with the answers given
    /// for each finished week.
    func state(_ m: Mesocycle, today: Day, phase: SelfReportedPhase = .maintaining, answer: (Int) -> Recovered?) -> LiftState {
        var sessions: [SessionRecord] = []
        var weeks: [WeekAnswers] = []
        var monday = m.block.start
        var index = 0
        while monday < today.startOfWeek {
            let held = [0, 1, 3, 4].map { session(on: monday.adding(days: $0)) }
            sessions += held
            var answers = WeekAnswers(week: monday, recovered: answer(index))
            for s in held { answers = answers.setting(.aboutRight, for: s.id) }
            weeks.append(answers)
            monday = monday.adding(days: 7)
            index += 1
        }
        return LiftState(
            profile: Fixture.profile(), settings: LiftSettings(selfReportedPhase: phase), gym: gym, catalog: Fixture.catalog,
            sessions: sessions, mesocycles: [m], bodyweightKg: 80, weeks: weeks, today: today)
    }

    @Test("Saying yes every week climbs to maintenance's two steps; a week not recovered steps back; the deload has none")
    func climbs() throws {
        let m = ProgramGenerator.generate(Fixture.input(Fixture.profile()))
        let start = m.block.start
        let steps = (1...4).map { week in Analyst.analyse(state(m, today: start.adding(weeks: week)) { _ in .yes }).volumeSteps }
        #expect(steps == [1, 2, 2, 2])
        let backOff = Analyst.analyse(state(m, today: start.adding(weeks: 4)) { $0 == 3 ? .notReally : .yes })
        #expect(backOff.volumeSteps == 1)
        let silent = Analyst.analyse(state(m, today: start.adding(weeks: 3)) { _ in nil })
        #expect(silent.volumeSteps == 0, "unanswered weeks add nothing")
        let cutting = Analyst.analyse(state(m, today: start.adding(weeks: 3), phase: .cutting) { _ in .yes })
        #expect(cutting.volumeSteps == 1)

        // Today's session carries them, as far as its minutes allow.
        let a = Analyst.analyse(state(m, today: start.adding(weeks: 2)) { _ in .yes })
        let next = try #require(a.next)
        var context = PlanningContext(
            catalog: Fixture.catalog, gym: gym, profile: Fixture.profile(), settings: LiftSettings(), trust: a.trust, phase: a.phase,
            life: a.life, history: a.history, bodyweightKg: 80, enduranceScore: nil, sessionIndexInWeek: next.doneThisWeek)
        context.adopt(a)
        #expect(context.volumeSteps == 2)
        let plan = SessionPlanner.plan(next.day, of: next.mesocycle, on: start.adding(weeks: 2), context: context, budgetMinutes: 240)
        #expect(plan.notes.contains { $0.hasPrefix("One more set on ") })

        let deload = Analyst.analyse(state(m, today: m.block.effectiveDeloadStart) { _ in .yes })
        let deloadNext = try #require(deload.next)
        context.adopt(deload)
        let deloadPlan = SessionPlanner.plan(
            deloadNext.day, of: deloadNext.mesocycle, on: m.block.effectiveDeloadStart, context: context, budgetMinutes: 240)
        #expect(!deloadPlan.notes.contains { $0.hasPrefix("One more set") })
    }

    @Test("Last week's questions are on the analysis until they're answered")
    func asked() throws {
        let m = ProgramGenerator.generate(Fixture.input(Fixture.profile()))
        let today = m.block.start.adding(weeks: 1).adding(days: 2)
        let open = Analyst.analyse(state(m, today: today) { _ in nil })
        let review = try #require(open.week)
        #expect(review.week == m.block.start && review.sessions.count == 4)
        let done = Analyst.analyse(state(m, today: today) { _ in .yes })
        #expect(done.week == nil)
    }
}
