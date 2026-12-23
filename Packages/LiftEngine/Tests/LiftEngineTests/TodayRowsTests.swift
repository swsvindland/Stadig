import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// Which rows Today shows, and what its next steps change in a block.
@Suite("Today's rows")
struct TodayRowsTests {
    static let oslo = TimeZone(identifier: "Europe/Oslo") ?? .gmt
    /// A Tuesday.
    static let today = Day(year: 2026, month: 12, day: 15)

    // MARK: The card

    private func action(_ id: String) -> NextAction {
        NextAction(id: id, kind: .stall, stat: .strength, title: id, detail: "", action: "", priority: 0)
    }

    @Test func todayShowsTheFirstThreeNextSteps() {
        #expect(TodayRows.actions(["a", "b", "c", "d", "e"].map(action)).map(\.id) == ["a", "b", "c"])
        #expect(TodayRows.actions(["a", "b"].map(action)).map(\.id) == ["a", "b"])
    }

    @Test func todayDoesThreeKindsItself() {
        for kind in [NextAction.Kind.deloadEarly, .checkIn, .measure] { #expect(TodayRows.actionable(kind), "\(kind)") }
        for kind in [NextAction.Kind.stall, .mobility, .conditioning, .smallerPlan, .physio, .generate, .fasting] {
            #expect(!TodayRows.actionable(kind), "\(kind)")
        }
    }

    /// The card's cells, in the order every platform draws them.
    @Test func theScoresAreFour() {
        #expect(TodayRows.scores == [.strength, .endurance, .agility, .discipline])
    }

    private func plan(assessment: Bool = false, notes: [String] = [], quests: [Quest] = []) -> SessionPlan {
        SessionPlan(
            day: Self.today, title: "Upper A", mesocycleID: nil, dayID: nil, week: nil, deload: false, checkIn: false, assessment: assessment,
            minimumEffectiveDose: false, items: [], notes: notes, quests: quests)
    }

    @Test func questsMovedOutOfTheSessionAreTheOnesNotTheDays() {
        func quest(_ id: String, title: String = "Easy cardio") -> Quest {
            Quest(id: id, title: title, stat: .endurance, source: .liftTrack, day: Self.today)
        }
        // The same quest by its id, whatever else the two copies say.
        #expect(TodayRows.moved(plan: plan(quests: [quest("x"), quest("y")]), dayQuests: [quest("y", title: "Ride")]) == [quest("x")])
        #expect(TodayRows.moved(plan: nil, dayQuests: [quest("y")]).isEmpty)
    }

    @Test func theAssessmentsNoteIsThePlansFirst() {
        let notes = ["Find working weights", "Other"]
        #expect(TodayRows.assessmentNote(plan: plan(assessment: true, notes: notes)) == "Find working weights")
        #expect(TodayRows.assessmentNote(plan: plan(notes: notes)) == nil, "a block's notes stay under the hero")
        #expect(TodayRows.assessmentNote(plan: plan(assessment: true)) == nil)
        #expect(TodayRows.assessmentNote(plan: nil) == nil)
    }

    // MARK: Outside the gym

    private let bjj = RecurringActivity(activity: .bjj, weekdays: [.tuesday, .thursday], minutes: 90, intensity: 8, timeOfDay: .evening)

    private func log(_ type: ActivityType, _ day: Day, hour: Int = 19, minute: Int = 0) -> ActivityLog {
        ActivityLog(type: type, start: day.at(hour: hour, minute: minute, timeZone: Self.oslo), minutes: 60)
    }

    private func outside(_ activities: [ActivityLog], timeZone: TimeZone = Self.oslo) -> OutsideToday {
        TodayRows.outside(profile: Fixture.profile(recurring: [bjj]), activities: activities, today: Self.today, timeZone: timeZone)
    }

    @Test func aClassLoggedTodayIsLogged() {
        let declared = { (logged: Bool) in [OutsideToday.Declared(activity: bjj, logged: logged)] }
        #expect(outside([log(.bjj, Self.today)]) == OutsideToday(declared: declared(true), others: []), "said once, by its class")
        #expect(outside([log(.bjj, Self.today.adding(days: -1))]) == OutsideToday(declared: declared(false), others: []))
        let run = log(.running, Self.today)
        #expect(outside([run]) == OutsideToday(declared: declared(false), others: [run]))
        #expect(outside([]) == OutsideToday(declared: declared(false), others: []))
    }

    @Test func aDayWithNoClassShowsWhatWasLogged() {
        let wednesday = Self.today.adding(days: 1)
        let rolled = log(.bjj, wednesday)
        let profile = Fixture.profile(recurring: [bjj])
        #expect(
            TodayRows.outside(profile: profile, activities: [rolled], today: wednesday, timeZone: Self.oslo)
                == OutsideToday(declared: [], others: [rolled]))
        #expect(
            TodayRows.outside(profile: nil, activities: [rolled], today: wednesday, timeZone: Self.oslo)
                == OutsideToday(declared: [], others: [rolled]))
    }

    @Test func aLogsDayIsTheZonesOwn() {
        // Half past midnight in Oslo is still Monday in London.
        let late = log(.running, Self.today, hour: 0, minute: 30)
        #expect(outside([late]).others == [late])
        #expect(outside([late], timeZone: .gmt).others.isEmpty)
    }

    // MARK: Deload now

    private func block(_ start: Day, kind: BlockKind = .standard, loadingWeeks: Int) -> Mesocycle {
        var input = Fixture.input(Fixture.profile(), kind: kind)
        input.start = start
        input.loadingWeeks = loadingWeeks
        return ProgramGenerator.generate(input)
    }

    @Test func deloadingNowTakesTheOfferedDates() throws {
        let stored = block(Day(year: 2026, month: 11, day: 30), loadingWeeks: 5)
        var offered = stored.block
        offered.deloadStart = Day(year: 2026, month: 12, day: 14)
        offered.endOverride = Day(year: 2026, month: 12, day: 20)

        let deloading = try #require(stored.deloadingNow(suggested: offered, reason: "Fatigue is high"))
        var expected = stored
        expected.block.deloadStart = Day(year: 2026, month: 12, day: 14)
        expected.block.endOverride = Day(year: 2026, month: 12, day: 20)
        expected.block.deloadReason = "Fatigue is high"
        #expect(deloading == expected, "the dates and the reason, and nothing else")
        #expect(deloading.block.week(of: Self.today) == .deload && stored.block.week(of: Self.today) == .loading(2))

        #expect(stored.deloadingNow(suggested: nil, reason: "Fatigue is high") == nil)
    }

    // MARK: The next block

    private func analyse(_ mesocycles: [Mesocycle], today: Day) -> LiftAnalysis {
        let profile = Fixture.profile()
        return Analyst.analyse(
            LiftState(
                profile: profile, settings: LiftSettings(), gym: Gym.preset(profile.equipment, unit: .kg), catalog: Fixture.catalog,
                mesocycles: mesocycles, bodyweightKg: 80, today: today, now: today.at(hour: 12, minute: 0, timeZone: Self.oslo)))
    }

    @Test func theNextBlockIsOfferedNearTheEnd() {
        // 2 to 29 November, its last week the deload.
        let current = block(Day(year: 2026, month: 11, day: 2), loadingWeeks: 3)
        #expect(current.block.end == Day(year: 2026, month: 11, day: 29))
        let waiting = block(Day(year: 2026, month: 12, day: 7), loadingWeeks: 5)
        let days = [
            (Day(year: 2026, month: 11, day: 22), false),  // Loading's last day.
            (Day(year: 2026, month: 11, day: 26), false),  // Three days of the deload left.
            (Day(year: 2026, month: 11, day: 27), true),
            (Day(year: 2026, month: 11, day: 29), true),
            (Day(year: 2026, month: 11, day: 30), true),  // Over.
        ]
        for (day, offered) in days {
            #expect(analyse([current], today: day).nextBlockOffered(today: day) == offered, "\(day)")
            let planned = analyse([current, waiting], today: day)
            #expect(planned.upcoming?.id == waiting.id && !planned.nextBlockOffered(today: day), "\(day), with one waiting")
        }
        #expect(!analyse([], today: Self.today).nextBlockOffered(today: Self.today), "no block to follow")
    }

    @Test func theNextBlockIsOfferedAfterTheAssessment() throws {
        let day = Day(year: 2026, month: 11, day: 11)
        var analysis = analyse([block(Day(year: 2026, month: 11, day: 2), kind: .assessment, loadingWeeks: 4)], today: day)
        let status = try #require(analysis.assessment)
        #expect(!status.complete && !status.canFinishEarly && !analysis.nextBlockOffered(today: day))
        analysis.assessment?.canFinishEarly = true
        #expect(analysis.nextBlockOffered(today: day))
        analysis.assessment = status
        analysis.assessment?.complete = true
        #expect(analysis.nextBlockOffered(today: day))
    }
}
