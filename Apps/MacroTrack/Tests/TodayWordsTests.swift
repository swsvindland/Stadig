import Foundation
import NutritionEngine
import SystemCore
import SystemStore
import Testing

@testable import MacroTrack

/// Today's own words, for its hero and This week. The numbers and the choices in them are NutritionEngine's (`TodayFactsTests`);
/// how each is said, and where the day is in the plan, is here.
@MainActor
struct TodayWordsTests {
    // MARK: The eyebrow

    /// A Wednesday, and the day every model here is held at.
    static let today = Day(year: 2026, month: 12, day: 16)

    /// What the eyebrow says after the date, or nil when that's all of it.
    func place(_ model: AppModel) -> String? {
        let day = Format.day(model.today)
        #expect(model.todayEyebrow.hasPrefix(day))
        let rest = model.todayEyebrow.dropFirst(day.count)
        return rest.isEmpty ? nil : String(rest)
    }

    /// Someone who has logged for four weeks, in the first week of a plan's first phase.
    func planned(_ kind: PhaseKind, _ environment: TestEnvironment = TestEnvironment()) -> AppModel {
        let model = environment.model(on: Self.today)
        environment.seedSteadyEater(since: Self.today.adding(days: -28), today: Self.today)
        model.reload()
        let start = model.today.startOfWeek
        model.start(
            PhasePlan(
                phases: [PlannedPhase(id: PlannedPhase.stableID(start: start), kind: kind, weeks: 4, start: start)], headline: "Chosen",
                reasons: [], confidence: nil, arc: ""))
        return model
    }

    @Test func theDateAloneBeforeSetup() {
        #expect(place(TestEnvironment().model(on: Self.today)) == nil)
    }

    @Test func theAssessmentCountsItsDays() {
        let environment = TestEnvironment()
        let since = Self.today.adding(days: -2)
        environment.store.save(ProfileRecord(SharedProfile.sample(updatedAt: since.date())))
        environment.store.save(
            MacroSettings(id: MacroSettings.singletonID, onboardedAt: since.date(), assessmentStart: since, updatedAt: since.date()))
        #expect(place(environment.model(on: Self.today)) == " · Assessment, day 3 of 21")
    }

    @Test func aPhaseCountsItsWeeks() {
        #expect(place(planned(.cut)) == " · Cut, week 1 of 4")
        #expect(place(planned(.leanBulk)) == " · Lean bulk, week 1 of 4")
    }

    @Test(arguments: [(PhaseKind.cut, " · Diet break"), (.leanBulk, " · Deload week")])
    func aDeloadIsNamedForWhatItDoes(kind: PhaseKind, said: String) throws {
        let environment = TestEnvironment()
        let model = planned(kind, environment)
        let week = DayRange(model.today.startOfWeek, model.today.endOfWeek)
        let calendar = SystemCalendar(
            currentBlock: DayRange(week.start.adding(weeks: -4), week.end), deloads: [week], checkIns: [], publishedBy: .liftTrack)
        try environment.shared.write(calendar, to: .calendar, by: .liftTrack)
        model.reload()
        #expect(place(model) == said)
    }

    @Test(arguments: [(LifeModeKind.vacation, " · Vacation"), (.illness(.aboveNeck), " · Ill"), (.crunch(CrunchDials()), " · Crunch")])
    func lifeIsNamedOverThePlan(kind: LifeModeKind, said: String) {
        let model = planned(.cut)
        #expect(model.save(lifeMode: LifeModePeriod(kind: kind, start: model.today, end: model.today.adding(days: 2), createdBy: .macroTrack)))
        #expect(place(model) == said)
    }

    // MARK: The hero

    /// Targets of 2,200 kcal and 180, 220 and 60 g.
    static func targets(kcal: Double? = 2_200, mode: DailyTargets.Mode = .phase, note: String = "In a cut.") -> DailyTargets {
        DailyTargets(mode: mode, kcal: kcal, protein: 180, carbs: 220, fat: 60, note: note)
    }

    static func intake(_ eaten: Double, later: Double = 0) -> DayIntake {
        DayIntake(eaten: Nutrients(kcal: eaten, protein: 0, carbs: 0, fat: 0), later: Nutrients(kcal: later, protein: 0, carbs: 0, fat: 0))
    }

    func hero(_ targets: DailyTargets?, _ intake: DayIntake) -> TodayHero {
        TodayHero(targets: targets, intake: intake, showAllMacros: true)
    }

    @Test func theHeroIsOnePhrase() {
        #expect(hero(Self.targets(), Self.intake(599)).spokenCalories == "1,601 kcal left")
        #expect(hero(Self.targets(), Self.intake(1_240, later: 624)).spokenCalories == "336 kcal left")
        #expect(hero(Self.targets(), Self.intake(2_250)).spokenCalories == "50 kcal over")
        #expect(hero(Self.targets(), Self.intake(2_200)).spokenCalories == "0 kcal left")
        #expect(hero(Self.targets(), Self.intake(2_200.4)).spokenCalories == "0 kcal over")
        #expect(hero(Self.targets(kcal: nil), Self.intake(1_240, later: 624)).spokenCalories == "1,864 kcal logged")
        #expect(hero(nil, Self.intake(1_240)).spokenCalories == "1,240 kcal eaten")
    }

    @Test func underTheRulerIsWhatsEatenAndWhatsPlanned() {
        #expect(TodayHero.eatenAndPlanned(Self.intake(1_240, later: 624)) == "1,240 eaten · 624 planned")
        #expect(TodayHero.eatenAndPlanned(Self.intake(1_240.4, later: 0.5)) == "1,240 eaten · 1 planned")
        #expect(TodayHero.eatenAndPlanned(Self.intake(1_239.5, later: 0.4)) == "1,240 eaten")
        #expect(TodayHero.unit(Self.intake(1_240, later: 0.5)) == "kcal logged")
        #expect(TodayHero.unit(Self.intake(1_240, later: 0.4)) == "kcal eaten")
    }

    @Test func theNoteIsOnlyForOtherTargetsThanThePhases() {
        func note(_ targets: DailyTargets?) -> String? { hero(targets, Self.intake(0)).facts.note }
        #expect(note(nil) == nil && note(Self.targets()) == nil)
        #expect(note(Self.targets(mode: .own, note: Targets.ownNote)) == Targets.ownNote)
        #expect(note(Self.targets(mode: .crunch, note: "Busy stretch.")) == "Busy stretch.")
        #expect(note(Self.targets(mode: .crunch, note: "")) == nil)
    }

    /// One macro's line over a day with `counted` grams of it, for a target.
    func macro(_ counted: Double, of target: Double?) -> MacroLeft {
        let targets = DailyTargets(mode: .phase, kcal: nil, protein: target, carbs: nil, fat: nil, note: "")
        let intake = DayIntake(eaten: Nutrients(kcal: 0, protein: counted, carbs: 0, fat: 0), later: .zero)
        return MacroLeft(facts: TodayHeroFacts(targets: targets, intake: intake, showAllMacros: false).macros[0])
    }

    @Test func aMacrosLineIsWhatsLeftOrOver() {
        #expect(macro(140, of: 180).reading == ("40", "g left"))
        #expect(macro(180, of: 180).reading == ("0", "g left"))
        #expect(macro(65, of: 60).reading == ("5", "g over"))
        #expect(macro(1_240, of: nil).reading == ("1,240", "g"))
        #expect(macro(12, of: 0).reading == ("12", "g"))
    }

    @Test func aMacroSaysWhatsLeftOfItsTarget() {
        #expect(macro(140, of: 180).spoken == "40 g left of 180 g")
        #expect(macro(65, of: 60).spoken == "0 g left of 60 g", "over is no less than none left")
        #expect(macro(129.6, of: nil).spoken == "130 g logged")
        #expect(macro(12, of: 0).spoken == "0 g left of 0 g")
    }

    // MARK: This week

    static let monday = Day(year: 2027, month: 6, day: 14)

    static func food(_ kcal: Double, _ protein: Double = 0, on day: Day, at hour: Int) -> FoodEntry {
        FoodEntry(
            date: day.at(hour: hour, minute: 0), day: day, name: "Food", amountLabel: "1",
            nutrients: Nutrients(kcal: kcal, protein: protein, carbs: 0, fat: 0), source: .quickAdd)
    }

    /// Monday to Sunday with Wednesday at three in the afternoon now: 2,180 kcal on Monday, nothing on Tuesday, 599 so far today
    /// with 640 for tonight, and 1,900 on Thursday to come.
    static func board(_ targets: [Double?] = Array(repeating: 2_200, count: 7), protein: Double? = 150) -> WeekBoard {
        let days = WeekDesk.days(of: monday)
        let entries = [
            food(2_180, 160, on: days[0], at: 12), food(599, 40, on: days[2], at: 9), food(640, 50, on: days[2], at: 19),
            food(1_900, 170, on: days[3], at: 12),
        ]
        let byDay = Dictionary(
            uniqueKeysWithValues: zip(days, targets).map {
                ($0, DailyTargets(mode: .phase, kcal: $1, protein: protein, carbs: nil, fat: nil, note: ""))
            })
        return WeekDesk.board(WeekLog(entries: entries, targets: byDay), week: monday, now: days[2].at(hour: 15, minute: 0))
    }

    func lineNote(_ board: WeekBoard) -> String? { ThisWeekCard.lineNote(WeekCardFacts(board).line) }
    func spoken(_ board: WeekBoard) -> [String] { WeekCardFacts(board).days.map(ThisWeekCard.spoken) }
    func counted(_ board: WeekBoard) -> String? { WeekCardFacts(board).average.map(ThisWeekCard.counted) }

    @Test func theLinesAreExplainedOnce() {
        #expect(lineNote(Self.board()) == "Line is 2,200 target")
        #expect(lineNote(Self.board([2_200, 2_200.4, 2_199.6, 2_200, nil, 0, 2_200])) == "Line is 2,200 target", "as they're rounded")
        #expect(lineNote(Self.board([2_200, 2_200, 2_600, 2_600, 2_600, 2_600, 2_600])) == "Lines are each day's target")
        #expect(lineNote(Self.board(Array(repeating: nil, count: 7))) == nil)
        #expect(lineNote(Self.board(Array(repeating: 0, count: 7))) == nil)
    }

    @Test func aDayIsSaidInFull() {
        #expect(
            spoken(Self.board()) == [
                "Monday, 2,180 kcal, target 2,200", "Tuesday, nothing logged, target 2,200", "Today, 599 kcal so far, 640 planned, target 2,200",
                "Thursday, 1,900 kcal planned, target 2,200", "Friday, nothing yet, target 2,200", "Saturday, nothing yet, target 2,200",
                "Sunday, nothing yet, target 2,200",
            ])
        #expect(
            spoken(Self.board([nil, nil, nil, nil, 0, nil, nil])) == [
                "Monday, 2,180 kcal", "Tuesday, nothing logged", "Today, 599 kcal so far, 640 planned", "Thursday, 1,900 kcal planned",
                "Friday, nothing yet", "Saturday, nothing yet", "Sunday, nothing yet",
            ])
    }

    /// A sip that rounds to nothing was still logged, and one with no calories at all wasn't, whatever else the week holds.
    @Test func aDaysSliverIsSomething() {
        func said(_ kcal: Double?, target: Double? = nil, biggest: Double = 0) -> [String] {
            let entries = [kcal.map { Self.food($0, on: Self.monday, at: 8) }, Self.food(biggest, on: Self.monday.adding(days: 1), at: 0)]
            let targets = target.map { [Self.monday: Self.targets(kcal: $0)] } ?? [:]
            let board = WeekDesk.board(
                WeekLog(entries: entries.compactMap(\.self), targets: targets), week: Self.monday,
                now: Self.monday.adding(days: 1).at(hour: 1, minute: 0))
            return Array(spoken(board).prefix(2))
        }
        #expect(said(0.3) == ["Monday, 0 kcal", "Today, 0 kcal so far"])
        #expect(said(0.3, target: 2_200, biggest: 9_000) == ["Monday, 0 kcal, target 2,200", "Today, 9,000 kcal so far"])
        #expect(said(0.5) == ["Monday, 1 kcal", "Today, 0 kcal so far"])
        #expect(said(0) == ["Monday, nothing logged", "Today, 0 kcal so far"], "black coffee")
        #expect(said(nil) == ["Monday, nothing logged", "Today, 0 kcal so far"])
        #expect(said(nil, target: 0) == ["Monday, nothing logged", "Today, 0 kcal so far"])
    }

    @Test func theAverageSaysItsDays() {
        #expect(counted(Self.board()) == "1 logged, 2 planned")
        let logged = WeekDesk.board(
            WeekLog(entries: [Self.food(2_000, on: Self.monday, at: 8)]), week: Self.monday, now: Self.monday.adding(days: 2).date())
        #expect(counted(logged) == "1 logged")
        #expect(counted(WeekDesk.board(WeekLog(entries: []), week: Self.monday, now: Self.monday.date())) == nil)
    }

    /// The rulers' heights: a calorie is as tall in each, a small day still shows, and none outgrows its ruler.
    @Test func aDaysRulerIsAsTallAsItsCalories() {
        func height(_ kcal: Double, of top: Double) -> CGFloat {
            var board = Self.board()
            board.days[0].eaten.kcal = kcal
            board.scaleTop = top
            return WeekDayRuler.length(WeekCardFacts(board).days[0].eatenShare, in: 92)
        }
        #expect(height(0, of: 2_300) == 0)
        #expect(height(1_150, of: 2_300) == 46)
        #expect(height(10, of: 2_300) == 4)
        #expect(height(2_300, of: 2_300) == 92)
        #expect(height(9_000, of: 2_300) == 92)
    }
}
