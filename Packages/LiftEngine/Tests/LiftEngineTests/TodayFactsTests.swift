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
    func snapshot(today: Day, away: [LifeModePeriod] = []) -> LiftSnapshot {
        let profile = Fixture.profile()
        let gym = Gym.preset(profile.equipment, unit: .kg)
        var snapshot = LiftSnapshot(
            profile: profile, settings: LiftSettings(id: LiftSettings.singletonID), gym: gym, catalog: Fixture.catalog, mesocycles: [],
            nutrition: nil, analysis: nil, bodyweightKg: 80, today: today)
        let block = snapshot.generate(kind: .assessment, start: monday)
        let state = LiftState(
            profile: profile, settings: snapshot.settings, gym: gym, catalog: Fixture.catalog, mesocycles: [block], lifeModes: away,
            bodyweightKg: 80, today: today, now: now)
        snapshot.mesocycles = [block]
        snapshot.analysis = Analyst.analyse(state)
        return snapshot
    }

    func planAndNext(today: Day, away: [LifeModePeriod] = []) throws -> (plan: SessionPlan, next: NextSession, snapshot: LiftSnapshot) {
        let snapshot = snapshot(today: today, away: away)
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

    /// A rest day, a Wednesday, before a trip: the days are counted from it, a trip's as its first and last. The next is the first training
    /// day outside it, and nobody's told a weekday that's more than a week away. With none it's still a rest day, not the plan's own note.
    @Test(
        arguments: [
            ([(1, 1)], 2), ([(1, 2)], 5), ([(2, 2)], 1), ([(8, 20)], 1), ([(1, 4)], 5), ([(1, 2), (3, 5)], 6), ([(1, 6)], nil), ([(1, 13)], nil),
            ([(1, nil)], nil), ([(3, nil)], 1),
        ] as [([(Int, Int?)], Int?)])
    func aTripsDaysArentNext(away: [(Int, Int?)], next days: Int?) throws {
        let wednesday = Day(year: 2026, month: 10, day: 21)
        let trips = away.map { from, to in
            LifeModePeriod(
                kind: .vacation, start: wednesday.adding(days: from), end: to.map { wednesday.adding(days: $0) }, createdBy: .liftTrack,
                updatedAt: now)
        }
        let (plan, next, snapshot) = try planAndNext(today: wednesday, away: trips)
        #expect(!next.scheduledToday && next.nextDay == days.map { wednesday.adding(days: $0) })
        let life = try #require(snapshot.analysis?.life)
        #expect(!plan.notes.isEmpty && DayNote.note(plan: plan, next: next, life: life) == .restDay(next: next.nextDay))
    }

    /// On a day of the trip itself nothing is expected, whatever comes after it.
    @Test func inATripNothingIsExpected() throws {
        let wednesday = Day(year: 2026, month: 10, day: 21)
        for (last, expected) in [(0, 1), (2, 5), (6, nil)] as [(Int, Int?)] {
            let trip = LifeModePeriod(
                kind: .vacation, start: monday, end: wednesday.adding(days: last), createdBy: .liftTrack, updatedAt: now)
            let (plan, next, snapshot) = try planAndNext(today: wednesday, away: [trip])
            #expect(next.nextDay == expected.map { wednesday.adding(days: $0) })
            #expect(DayNote.note(plan: plan, next: next, life: try #require(snapshot.analysis?.life)) == .nothingExpected)
        }
    }

    /// Over every number of training days, day of the week and a trip near it, today's session done or not: only the next day differs from
    /// what it is with no trip, and only when a training day of the coming week is in it. That week ends on today's own weekday.
    @Test func onlyATripMovesTheNextDay() {
        var profile = Fixture.profile()
        let m = ProgramGenerator.generate(Fixture.input(profile))
        var moved = 0
        for count in 0...7 {
            profile.schedule.daysPerWeek = count
            let training = profile.schedule.trainingDays
            for (today, done) in (0..<14).map({ (monday.adding(days: $0 / 2), $0 % 2 == 1) }) {
                let noon = today.date().addingTimeInterval(12 * 3600)
                let sessions =
                    done ? [SessionRecord(start: noon, end: noon, title: "", mesocycleID: m.id, dayID: m.days[0].id, exercises: [])] : []
                func next(_ vacations: [DayRange]) -> NextSession {
                    Analyst.nextSession(m, sessions: sessions, profile: profile, vacations: vacations, today: today)
                }
                let home = next([])
                #expect(!done || !home.scheduledToday)
                let week = (1...7).map { today.adding(days: $0) }.filter { training.contains($0.weekday) }
                #expect(home.nextDay == (home.scheduledToday ? nil : week.first))
                for from in -3...9 {
                    for length in [1, 2, 4, 6, 11] {
                        let trip = DayRange(today.adding(days: from), today.adding(days: from + length - 1))
                        var expected = home
                        if !home.scheduledToday { expected.nextDay = week.first { !trip.contains($0) } }
                        #expect(next([trip]) == expected, "\(count) days a week, \(today), away \(trip.start) to \(trip.end)")
                        moved += expected == home ? 0 : 1
                    }
                }
            }
        }
        #expect(moved > 100)
    }

    /// Somebody with no training days has no rest days: they read the plan's own note, as they did.
    @Test func withNoTrainingDaysThePlansNoteStays() throws {
        var (plan, next, snapshot) = try planAndNext(today: Day(year: 2026, month: 10, day: 21))
        (next.nextDay, next.plannedThisWeek) = (nil, 0)
        (plan.notes, plan.assessment) = (["a"], false)
        #expect(DayNote.note(plan: plan, next: next, life: try #require(snapshot.analysis?.life)) == .plan("a"))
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
