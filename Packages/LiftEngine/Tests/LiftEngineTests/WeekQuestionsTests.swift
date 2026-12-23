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

/// The taps on the week's card, each giving the answers to save, and the class Went logs.
@Suite("The week's answers")
struct WeekAnswersTests {
    static let oslo = TimeZone(identifier: "Europe/Oslo") ?? .gmt
    /// A Monday.
    let week = Day(year: 2026, month: 12, day: 7)
    let first = UUID()

    @Test func aTapSetsTheEffort() {
        let second = UUID()
        let answers = WeekAnswers(week: week).tapping(.hard, for: first).tapping(.easy, for: second)
        #expect(answers.effort(for: first) == .hard && answers.effort(for: second) == .easy)
        #expect(answers.tapping(.easy, for: first).effort(for: first) == .easy, "another answer replaces it")
    }

    @Test func aSecondTapTakesTheEffortBack() {
        let hard = WeekAnswers(week: week).tapping(.hard, for: first)
        #expect(hard.tapping(.hard, for: first).effort(for: first) == nil)
    }

    @Test func recoveredTogglesTheSameWay() {
        let mostly = WeekAnswers(week: week).tapping(.mostly)
        #expect(mostly.recovered == .mostly)
        #expect(mostly.tapping(.yes).recovered == .yes)
        #expect(mostly.tapping(.mostly).recovered == nil)
    }

    @Test func didntOnceIsEnough() {
        let tuesday = ClassDay(recurringID: UUID(), day: week.adding(days: 1))
        let thursday = ClassDay(recurringID: tuesday.recurringID, day: week.adding(days: 3))
        let skipped = WeekAnswers(week: week).skipping(tuesday).skipping(thursday)
        #expect(skipped.skipped == [tuesday, thursday])
        #expect(skipped.skipping(tuesday).skipped == [tuesday, thursday])
    }

    @Test func doneIsPutAway() {
        let answers = WeekAnswers(week: week, recovered: .yes)
        #expect(!answers.putAway && answers.puttingAway().putAway && answers.puttingAway().recovered == .yes)
    }

    @Test func savedIsTheNewestForTheWeek() {
        func answers(_ hour: Int, _ recovered: Recovered, week: Day) -> WeekAnswers {
            WeekAnswers(week: week, recovered: recovered, updatedAt: Self.today.at(hour: hour, minute: 0, timeZone: Self.oslo))
        }
        let ten = answers(10, .yes, week: week)
        let eleven = answers(11, .mostly, week: week)
        let before = answers(12, .notReally, week: week.adding(days: -7))
        #expect(WeekAnswers.saved(for: week, in: [ten, eleven, before]) == eleven)
        #expect(WeekAnswers.saved(for: week, in: [eleven, before, ten]) == eleven, "whatever order they're read in")
        let new = WeekAnswers.saved(for: week, in: [before])
        #expect(new.week == week && new.recovered == nil && new.efforts.isEmpty && new.skipped.isEmpty && !new.putAway)
    }

    /// The Tuesday after.
    static let today = Day(year: 2026, month: 12, day: 15)

    @Test func logSomethingElseStartsOnTheWeeksLastEvening() {
        let review = WeekReview(week: week, sessions: [], classes: [], answers: WeekAnswers(week: week))
        let sunday = Day(year: 2026, month: 12, day: 13)
        let evening = sunday.at(hour: 18, minute: 0, timeZone: Self.oslo)
        #expect(review.logOtherStart(now: Self.today.at(hour: 10, minute: 0, timeZone: Self.oslo), timeZone: Self.oslo) == evening)
        let noon = sunday.at(hour: 12, minute: 0, timeZone: Self.oslo)
        #expect(review.logOtherStart(now: noon, timeZone: Self.oslo) == noon, "still Sunday, before the evening: now")
    }

    @Test func aClassLoggedTheDayAfterCounts() {
        let bjj = RecurringActivity(activity: .bjj, weekdays: [.thursday])
        let thursday = Day(year: 2026, month: 12, day: 10)
        let item = WeekReview.Class(classDay: ClassDay(recurringID: bjj.id, day: thursday), activity: bjj)
        func isLogged(_ day: Day, _ type: ActivityType = .bjj, hour: Int = 19, minute: Int = 0, timeZone: TimeZone = Self.oslo) -> Bool {
            let log = ActivityLog(type: type, start: day.at(hour: hour, minute: minute, timeZone: Self.oslo), minutes: 60)
            return item.isLogged(in: [log], timeZone: timeZone)
        }
        #expect(isLogged(thursday) && isLogged(thursday.adding(days: 1)) && isLogged(thursday.adding(days: -1)))
        #expect(!isLogged(thursday.adding(days: 2)) && !isLogged(thursday.adding(days: -2)))
        #expect(!isLogged(thursday, .judo), "another kind of class isn't it")
        #expect(!item.isLogged(in: [], timeZone: Self.oslo))
        // Half past midnight on Saturday in Oslo is still Friday in London: the zone passed decides.
        #expect(!isLogged(thursday.adding(days: 2), hour: 0, minute: 30))
        #expect(isLogged(thursday.adding(days: 2), hour: 0, minute: 30, timeZone: .gmt))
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
}
