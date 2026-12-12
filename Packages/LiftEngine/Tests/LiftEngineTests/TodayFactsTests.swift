import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// What Today decides before any words: the hero's facts, the week strip and the day's note.
@Suite("Today's facts")
struct TodayFactsTests {
    let monday = Fixture.start
    let now = Date(timeIntervalSince1970: 1_792_000_000)

    /// A 4-day profile (Monday, Tuesday, Thursday, Friday) in its assessment block from `monday`, as of `today`.
    func snapshot(today: Day) -> LiftSnapshot {
        let profile = Fixture.profile()
        let gym = Gym.preset(profile.equipment, unit: .kg)
        var snapshot = LiftSnapshot(
            profile: profile, settings: LiftSettings(id: LiftSettings.singletonID), gym: gym, catalog: Fixture.catalog, mesocycles: [],
            nutrition: nil, analysis: nil, bodyweightKg: 80, today: today)
        let block = snapshot.generate(kind: .assessment, start: monday)
        let state = LiftState(
            profile: profile, settings: snapshot.settings, gym: gym, catalog: Fixture.catalog, mesocycles: [block], bodyweightKg: 80,
            today: today, now: now)
        snapshot.mesocycles = [block]
        snapshot.analysis = Analyst.analyse(state)
        return snapshot
    }

    func planAndNext(today: Day) throws -> (plan: SessionPlan, next: NextSession, snapshot: LiftSnapshot) {
        let snapshot = snapshot(today: today)
        return (try #require(snapshot.plan()), try #require(snapshot.analysis?.next), snapshot)
    }

    @Test func theEyebrowCountsTodaysSession() throws {
        let (plan, next, _) = try planAndNext(today: monday)
        let eyebrow = HeroFacts.eyebrow(plan: plan, next: next)
        #expect(eyebrow.sessionIndex == 1)
        #expect(eyebrow.sessionCount == next.plannedThisWeek && eyebrow.sessionCount > 0)
        #expect(eyebrow.stage == .assessment)
        #expect(!eyebrow.checkIn)
    }

    @Test func theStageIsTheBlocksWeekOneBased() throws {
        var (plan, next, _) = try planAndNext(today: monday)
        plan.assessment = false
        plan.week = 1
        #expect(HeroFacts.eyebrow(plan: plan, next: next).stage == .week(2))
        plan.deload = true
        #expect(HeroFacts.eyebrow(plan: plan, next: next).stage == .deload)
        plan.deload = false
        plan.week = nil
        #expect(HeroFacts.eyebrow(plan: plan, next: next).stage == nil)
    }

    @Test func aRestDayLooksToTheNext() throws {
        let wednesday = Day(year: 2026, month: 10, day: 21)
        let (plan, next, snapshot) = try planAndNext(today: wednesday)
        #expect(HeroFacts.eyebrow(plan: plan, next: next).sessionIndex == nil)
        let life = try #require(snapshot.analysis?.life)
        #expect(DayNote.note(plan: plan, next: next, life: life) == .restDay(next: Day(year: 2026, month: 10, day: 22)))
    }

    @Test func theContentsCountLiftingSets() throws {
        let (plan, _, _) = try planAndNext(today: monday)
        let lifts = plan.items.filter(\.isStrength).filter { $0.block == .main || $0.block == .accessory }.count
        let contents = HeroFacts.contents(plan: plan, catalog: Fixture.catalog)
        #expect(contents.sets == plan.items.filter(\.isStrength).flatMap(\.workSets).reduce(0) { $0 + $1.volumeSets })
        #expect(contents.liftNames.count == min(3, lifts))
        #expect(contents.moreLifts == lifts - contents.liftNames.count)
        #expect(contents.liftNames.allSatisfy { $0 == $0.lowercased() })
        #expect(contents.exerciseCount == plan.items.count)
        #expect(HeroFacts.contents(plan: plan, catalog: Fixture.catalog, names: 1).liftNames.count == min(1, lifts))
    }

    func withHeat(_ plan: SessionPlan, seconds: Int?) -> SessionPlan {
        var plan = plan
        let none = RestPlan(target: 0, minimum: 0, heartRateGuided: false)
        plan.items.append(
            PlannedItem(
                slotID: nil, block: .recovery, exerciseID: "sauna", role: .recovery,
                sets: [SetPrescription(kind: .working, loadKg: nil, targetReps: 1, targetRIR: 5, seconds: seconds)],
                repRange: RepRange(1, 1), rest: none, seconds: seconds))
        return plan
    }

    @Test func heatNamesTheRoom() throws {
        let (plan, _, _) = try planAndNext(today: monday)
        #expect(HeroFacts.heat(plan: plan, catalog: Fixture.catalog) == nil)
        let sauna = withHeat(plan, seconds: 600)
        #expect(HeroFacts.heat(plan: sauna, catalog: Fixture.catalog) == HeroFacts.Heat(name: "sauna", minutes: 10))
        let untimed = withHeat(plan, seconds: nil)
        #expect(HeroFacts.heat(plan: untimed, catalog: Fixture.catalog) == HeroFacts.Heat(name: "sauna", minutes: nil))
    }

    @Test func theExtrasAreNilWithNothingToShow() throws {
        var (plan, _, _) = try planAndNext(today: monday)
        plan.items.removeAll { $0.block == .cooldown || $0.block == .recovery }
        #expect(plan.mobilityMinutes == 0)
        #expect(HeroFacts.mobilityMinutes(plan: plan) == nil)
        #expect(HeroFacts.extras(plan: plan, catalog: Fixture.catalog) == HeroFacts.Extras(mobilityMinutes: nil, heat: nil))
    }

    @Test func theExtrasAreThereAboveZeroMinutes() throws {
        var (plan, _, _) = try planAndNext(today: monday)
        plan.items.removeAll { $0.block == .cooldown || $0.block == .recovery }
        let none = RestPlan(target: 0, minimum: 0, heartRateGuided: false)
        plan.items.append(
            PlannedItem(
                slotID: UUID(), block: .cooldown, exerciseID: "couch-stretch", role: .stretch,
                sets: [SetPrescription(kind: .working, loadKg: nil, targetReps: 1, targetRIR: 5, seconds: 60)],
                repRange: RepRange(1, 1), rest: none, seconds: 60))
        plan = withHeat(plan, seconds: 600)
        let minutes = try #require(HeroFacts.mobilityMinutes(plan: plan))
        #expect(minutes > 0 && minutes == plan.mobilityMinutes)
        #expect(
            HeroFacts.extras(plan: plan, catalog: Fixture.catalog)
                == HeroFacts.Extras(mobilityMinutes: minutes, heat: .init(name: "sauna", minutes: 10)))
    }

    func record(on day: Day) -> SessionRecord {
        let start = day.date().addingTimeInterval(18 * 3600)
        return SessionRecord(start: start, end: start.addingTimeInterval(55 * 60), title: "Upper", mesocycleID: nil, dayID: nil, exercises: [])
    }

    @Test func theStripRunsMondayToSunday() {
        let today = Day(year: 2026, month: 10, day: 21)
        let trainingDays: [Weekday] = [.monday, .tuesday, .thursday, .friday]
        let strip = ThisWeek.days(sessions: [record(on: monday), record(on: monday.adding(days: 1))], trainingDays: trainingDays, today: today)
        #expect(strip.count == 7)
        #expect(strip.first?.day == monday)
        #expect(strip.map(\.trained) == [true, true, false, false, false, false, false])
        #expect(strip.map(\.planned) == [false, false, false, true, true, false, false])
        #expect(strip.map(\.isToday) == [false, false, true, false, false, false, false])
    }

    @Test func aSundayEndsItsWeek() {
        let sunday = Day(year: 2026, month: 10, day: 25)
        let strip = ThisWeek.days(sessions: [], trainingDays: [.monday], today: sunday)
        #expect(strip.first?.day == monday)
        #expect(strip.last?.day == sunday && strip.last?.isToday == true)
    }

    @Test func aSessionOutsideTheWeekIsNotOnTheStrip() {
        let today = Day(year: 2026, month: 10, day: 21)
        let strip = ThisWeek.days(
            sessions: [record(on: monday.adding(days: -1)), record(on: monday.adding(days: 7))], trainingDays: [], today: today)
        #expect(strip.allSatisfy { !$0.trained })
    }

    @Test func theAssessmentsOwnNoteIsSkipped() throws {
        var (plan, next, snapshot) = try planAndNext(today: monday)
        let life = try #require(snapshot.analysis?.life)
        plan.notes = ["a", "b"]
        plan.assessment = true
        #expect(DayNote.note(plan: plan, next: next, life: life) == .plan("b"))
        plan.assessment = false
        #expect(DayNote.note(plan: plan, next: next, life: life) == .plan("a"))
        plan.notes = []
        #expect(DayNote.note(plan: plan, next: next, life: life) == nil)
    }

    @Test func aDayOffExpectsNothing() throws {
        let (plan, next, snapshot) = try planAndNext(today: monday)
        var life = try #require(snapshot.analysis?.life)
        life.trainingExpected = false
        #expect(DayNote.note(plan: plan, next: next, life: life) == .nothingExpected)
    }
}
