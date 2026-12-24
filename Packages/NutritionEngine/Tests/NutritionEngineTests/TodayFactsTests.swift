import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// What Today says in numbers: what's left of the day's targets, where the day is in the plan, and the week's rulers. Each app
/// words them (`TodayWordsTests` on iOS, `MacroTodayTextTest` on Android).
@Suite("Today's facts")
struct TodayFactsTests {
    let calendar = Calendar.gregorian(.newYork)

    // MARK: A day's food

    func food(_ kcal: Double, protein: Double = 0, at date: Date) -> FoodEntry {
        FoodEntry(
            date: date, day: Day(date, calendar: calendar), name: "Food", amountLabel: "1",
            nutrients: Nutrients(kcal: kcal, protein: protein, carbs: 0, fat: 0), source: .search, updatedAt: date)
    }

    @Test func theDaysFoodIsSplitWhereItIsNow() {
        let day = Day(year: 2026, month: 12, day: 14)
        let entries = [
            food(400, protein: 30, at: day.at(hour: 8, minute: 0, calendar: calendar)),
            food(700, at: day.at(hour: 19, minute: 0, calendar: calendar)),
        ]
        let nine = day.at(hour: 9, minute: 0, calendar: calendar)
        let whey = Supplement(
            facts: SupplementFacts(id: "whey", name: "Whey", servingCount: 1, unit: "scoop", ingredients: [], source: .dsld), updatedAt: nine)
        var shake = SupplementLog(supplement: whey, doseID: nil, date: nine, day: day, count: 1, updatedAt: nine)
        shake.nutrients = Nutrients(kcal: 120, protein: 24, carbs: 3, fat: 1)
        let noon = DayIntake(entries, doses: [shake], now: day.at(hour: 12, minute: 0, calendar: calendar))
        #expect(noon.eaten.kcal == 520 && noon.eaten.protein == 54, "a dose taken is eaten")
        #expect(noon.later.kcal == 700)
        #expect(noon.counted.kcal == 1_220)
        let night = DayIntake(entries, doses: [], now: day.at(hour: 19, minute: 0, calendar: calendar))
        #expect(night.eaten.kcal == 1_100 && night.later.kcal == 0, "its time has come")
    }

    // MARK: The hero

    /// 2,200 kcal and 180, 220 and 60 g.
    func targets(_ mode: DailyTargets.Mode = .phase, kcal: Double? = 2_200, note: String = "In a cut.") -> DailyTargets {
        DailyTargets(mode: mode, kcal: kcal, protein: 180, carbs: 220, fat: 60, note: note)
    }

    /// 1,240 kcal eaten, and dinner logged for later.
    func intake(laterKcal: Double = 624, laterFat: Double = 22) -> DayIntake {
        DayIntake(
            eaten: Nutrients(kcal: 1_240, protein: 95, carbs: 130, fat: 38),
            later: Nutrients(kcal: laterKcal, protein: 45, carbs: 60, fat: laterFat))
    }

    func hero(_ targets: DailyTargets?, _ intake: DayIntake, all: Bool = true) -> TodayHeroFacts {
        TodayHeroFacts(targets: targets, intake: intake, showAllMacros: all)
    }

    @Test func whatsLeftCountsWhatsPlanned() throws {
        let hero = hero(targets(), intake())
        #expect(hero.calories == 336 && hero.reading == .left)
        #expect(hero.eaten == 1_240 && hero.planned == 624 && hero.target == 2_200)
        #expect(abs(try #require(hero.fraction) - 0.8473) < 0.0001)
        #expect(hero.macros.map(\.kind) == [.protein, .carbs, .fat])
        #expect(hero.macros.map(\.grams) == [40, 30, 0])
        #expect(hero.macros.map(\.reading) == [.left, .left, .left])
        #expect(hero.macros.map(\.leftToSay) == [40, 30, 0])
        #expect(hero.macros.map(\.target) == [180, 220, 60])
        #expect(zip(hero.macros.map(\.fraction), [140.0 / 180, 190.0 / 220, 1]).allSatisfy { abs($0 - $1) < 1e-9 })
    }

    @Test func aMacroPastItsTargetIsOver() throws {
        let fat = try #require(hero(targets(), intake(laterFat: 27)).macros.last)
        #expect(fat.kind == .fat && fat.grams == 5 && fat.reading == .over)
        #expect(fat.leftToSay == 0, "said aloud it's never less than none")
        #expect(fat.fraction == 1)
    }

    @Test func aDayPastItsCaloriesIsOver() {
        let over = hero(targets(), intake(laterKcal: 1_010))
        #expect(over.calories == 50 && over.reading == .over && over.fraction == 1)
        let exact = hero(targets(), intake(laterKcal: 960))
        #expect(exact.calories == 0 && exact.reading == .left)
    }

    @Test func withoutACalorieTargetItsTheDaysOwn() {
        let logged = hero(targets(.assessment, kcal: nil), intake())
        #expect(logged.calories == 1_864 && logged.reading == .logged)
        #expect(logged.target == nil && logged.fraction == nil && logged.planned == 624)
        let eaten = hero(targets(.assessment, kcal: nil), intake(laterKcal: 0))
        #expect(eaten.calories == 1_240 && eaten.reading == .eaten && eaten.planned == nil)
        #expect(hero(nil, intake(laterKcal: 0)).calories == 1_240, "no analysis yet")
        // Nothing to draw a ruler to, but still a target.
        let none = hero(targets(kcal: 0), intake())
        #expect(none.calories == 1_864 && none.reading == .over && none.target == nil && none.fraction == nil)
    }

    @Test func aMacroWithoutATargetIsTheDaysOwn() {
        let macros = hero(nil, intake()).macros
        #expect(macros.map(\.grams) == [140, 190, 60] && macros.allSatisfy { $0.reading == .logged })
        #expect(macros.allSatisfy { $0.leftToSay == nil && $0.target == nil && $0.fraction == 0 })
        // A target of none is one: said as kept, drawn as the day's own.
        let zero = TodayHeroFacts.MacroGrams(.carbs, counted: 12, target: 0)
        #expect(zero.grams == 12 && zero.reading == .logged && zero.leftToSay == 0 && zero.target == 0 && zero.fraction == 0)
    }

    @Test func lessThanHalfACalorieIsNoPlan() {
        #expect(hero(targets(), intake(laterKcal: 0.4)).planned == nil)
        #expect(hero(targets(), intake(laterKcal: 0.5)).planned == 1)
        #expect(hero(targets(kcal: nil), intake(laterKcal: 0.4)).reading == .eaten)
    }

    @Test func proteinAloneWhileTheOthersAreOff() {
        #expect(hero(targets(), intake(), all: false).macros.map(\.kind) == [.protein])
    }

    @Test func onlyOtherTargetsThanThePhasesHaveANote() {
        #expect(hero(targets(.phase), intake()).note == nil && hero(nil, intake()).note == nil)
        #expect(hero(targets(.own, note: Targets.ownNote), intake()).note == Targets.ownNote)
        #expect(hero(targets(.own, note: ""), intake()).note == nil)
    }

    // MARK: The place

    /// Monday, March 2, 2026: the assessment's first day.
    let start = Day(year: 2026, month: 3, day: 2)

    /// The analysis on a day `offset` from `start`, at ten in the morning.
    func analysis(_ offset: Int, plan: PhasePlan? = nil, lifeModes: [LifeModePeriod] = []) -> (MacroAnalysis, Day) {
        let today = start.adding(days: offset)
        let state = MacroState(
            profile: SharedProfile(
                goals: [.leaner], schedule: TrainingSchedule(daysPerWeek: 4), experience: .intermediate, sex: .male, birthYear: 1990,
                heightCm: 180, units: UnitPreference(weight: .kg, length: .cm), createdBy: .macroTrack, updatedAt: start.date()),
            settings: MacroSettings(assessmentStart: start), weighIns: [WeighIn(date: start.at(hour: 7, minute: 0), kg: 82)], plan: plan,
            lifeModes: lifeModes, today: today, now: today.at(hour: 10, minute: 0))
        return (MacroAnalyst.analyse(state), today)
    }

    func plan(_ kind: PhaseKind, weeks: Int, managed: Bool? = nil) -> PhasePlan {
        PhasePlan(
            phases: [PlannedPhase(id: PlannedPhase.stableID(start: start), kind: kind, weeks: weeks, start: start)], headline: "", reasons: [],
            confidence: nil, arc: "", created: start.date(), updatedAt: start.date(), managed: managed, goals: [.leaner])
    }

    func place(_ found: (analysis: MacroAnalysis, today: Day), _ mode: DailyTargets.Mode? = nil) -> TodayPlace {
        var analysis = found.analysis
        if let mode { analysis.targets.mode = mode }
        return TodayPlace(analysis, today: found.today)
    }

    @Test func thePlaceInTheAssessmentIsItsDay() {
        #expect(place(analysis(2)) == .assessment(day: 3, of: 21))
        var (uncounted, today) = analysis(2)
        uncounted.assessment = nil
        #expect(TodayPlace(uncounted, today: today) == .assessing)
        #expect(TodayPlace(nil, today: today) == TodayPlace.none, "nothing analysed: the date alone")
    }

    @Test func thePlaceInThePlanIsItsPhasesWeek() {
        #expect(place(analysis(0, plan: plan(.cut, weeks: 4))) == .phase("Cut", week: 1, of: 4))
        #expect(place(analysis(27, plan: plan(.cut, weeks: 4))) == .phase("Cut", week: 4, of: 4))
        #expect(place(analysis(2), .phase) == TodayPlace.none, "a plan with no phase today")
    }

    @Test func aManagedMiniCutsLastWeekEndsIt() {
        let last = analysis(21, plan: plan(.miniCut, weeks: 4, managed: true))
        #expect(last.0.targets.mode == .dietBreak)
        #expect(place(last) == .miniCutMaintenance)
        // Any other week at maintenance is a break in it.
        #expect(place(analysis(20, plan: plan(.miniCut, weeks: 4, managed: true)), .dietBreak) == .dietBreak)
        #expect(place(analysis(21, plan: plan(.miniCut, weeks: 4)), .dietBreak) == .dietBreak)
        #expect(place(analysis(21, plan: plan(.cut, weeks: 4, managed: true)), .dietBreak) == .dietBreak)
    }

    @Test(arguments: [
        (DailyTargets.Mode.own, TodayPlace.ownTargets), (.bulkDeload, .deloadWeek), (.crunch, .crunch), (.illness, .ill), (.vacation, .vacation),
    ])
    func thePlaceOfEveryOtherMode(mode: DailyTargets.Mode, place expected: TodayPlace) {
        #expect(place(analysis(2, plan: plan(.cut, weeks: 4)), mode) == expected)
    }

    // MARK: Targets as they stood

    @Test func aDaysTargetsAreTheOnesItHad() {
        let trip = LifeModePeriod(kind: .vacation, start: start.adding(days: 3), end: start.adding(days: 4), createdBy: .macroTrack)
        let today = start.adding(days: 9)
        let state = MacroState(
            profile: SharedProfile(
                goals: [.leaner], schedule: TrainingSchedule(daysPerWeek: 4), experience: .intermediate, sex: .male, birthYear: 1990,
                heightCm: 180, units: UnitPreference(weight: .kg, length: .cm), createdBy: .macroTrack, updatedAt: start.date()),
            settings: MacroSettings(assessmentStart: start), weighIns: [WeighIn(date: start.at(hour: 7, minute: 0), kg: 82)],
            plan: plan(.cut, weeks: 4),
            lifeModes: [trip], today: today, now: today.at(hour: 10, minute: 0))
        var analysis = MacroAnalyst.analyse(state)
        #expect(MacroAnalyst.standing(on: today, state, analysis) == analysis.targets)
        #expect(MacroAnalyst.standing(on: trip.start, state, analysis).mode == .vacation, "worked out again for the day")
        #expect(MacroAnalyst.standing(on: today.adding(days: 1), state, analysis).mode == .phase)
        // One the analysis kept is taken as it is, and today's is always the analysis's own.
        let kept = targets(.crunch, kcal: 1_234)
        analysis.dayTargets[start.adding(days: 6)] = kept
        analysis.dayTargets[today] = kept
        #expect(MacroAnalyst.standing(on: start.adding(days: 6), state, analysis) == kept)
        #expect(MacroAnalyst.standing(on: today, state, analysis) == analysis.targets)
        #expect(analysis.targets != kept)
    }

    // MARK: The week

    /// Monday, December 14, 2026. "Now" is Wednesday at 15:00.
    let monday = Day(year: 2026, month: 12, day: 14)

    /// 2,180 kcal on Monday, nothing on Tuesday, 599 so far today with 640 for tonight, and 1,900 on Thursday to come.
    func week(_ kcal: [Double?], protein: Double? = 150, maintenance: Double? = 2_600) -> WeekCardFacts {
        let days = WeekDesk.days(of: monday)
        let entries = [
            food(2_180, protein: 160, at: days[0].at(hour: 12, minute: 0, calendar: calendar)),
            food(599, protein: 40, at: days[2].at(hour: 9, minute: 0, calendar: calendar)),
            food(640, protein: 50, at: days[2].at(hour: 19, minute: 0, calendar: calendar)),
            food(1_900, protein: 170, at: days[3].at(hour: 12, minute: 0, calendar: calendar)),
        ]
        let byDay = Dictionary(
            uniqueKeysWithValues: zip(days, kcal).map {
                ($0, DailyTargets(mode: .phase, kcal: $1, protein: protein, carbs: nil, fat: nil, note: ""))
            })
        let log = WeekLog(entries: entries, targets: byDay, maintenance: maintenance)
        return WeekCardFacts(WeekDesk.board(log, week: monday, now: days[2].at(hour: 15, minute: 0, calendar: calendar), calendar: calendar))
    }

    @Test func theLineIsOneTargetOrEachDaysOwn() {
        #expect(week(Array(repeating: 2_200, count: 7)).line == .one(2_200))
        #expect(week([2_200, 2_200.4, nil, 0, 2_199.6, 2_200, 2_200]).line == .one(2_200), "as they're rounded")
        #expect(week([2_200, 2_200, 2_600, 2_600, 2_600, 2_600, 2_600]).line == .eachDay)
        #expect(week(Array(repeating: nil, count: 7)).line == WeekCardFacts.Line.none)
        #expect(week(Array(repeating: 0, count: 7)).line == WeekCardFacts.Line.none)
    }

    @Test func eachDaysRulerIsOnOneScale() {
        let days = week(Array(repeating: 2_200, count: 7)).days
        #expect(days.map(\.day) == WeekDesk.days(of: monday))
        #expect(days.map(\.timing) == [.past, .past, .today, .ahead, .ahead, .ahead, .ahead])
        #expect(days.map(\.eaten) == [2_180, 0, 599, 0, 0, 0, 0])
        #expect(days.map(\.planned) == [nil, nil, 640, 1_900, nil, nil, nil])
        #expect(days.allSatisfy { $0.target == 2_200 })
        // The scale's top is a little past maintenance: 2,600 × 1.03, to the next 50.
        let top = 2_700.0
        #expect(days.map(\.eatenShare) == [2_180 / top, 0, 599 / top, 0, 0, 0, 0])
        #expect(days.map(\.totalShare) == [2_180 / top, 0, 1_239 / top, 1_900 / top, 0, 0, 0])
        #expect(days.allSatisfy { $0.targetShare == 2_200 / top })
    }

    @Test func aRulerStaysInItsShares() {
        // A board whose scale is shorter than its days, which the desk's never is.
        let days = WeekDesk.days(of: monday)
        let noon = days[0].at(hour: 12, minute: 0, calendar: calendar)
        var board = WeekDesk.board(
            WeekLog(entries: [food(2_180, at: noon)], targets: [days[0]: targets()]), week: monday, now: noon, calendar: calendar)
        board.scaleTop = 1_000
        let first = WeekCardFacts(board).days[0]
        #expect(first.eatenShare == 1 && first.totalShare == 1 && first.targetShare == 1)
        board.scaleTop = 0
        #expect(WeekCardFacts(board).days[0].eatenShare == 0, "nothing to measure by")
        // A sip that rounds to nothing was still logged.
        let sip = WeekCardFacts(
            WeekDesk.board(WeekLog(entries: [food(0.3, at: noon)]), week: monday, now: noon, calendar: calendar)
        ).days[0]
        #expect(sip.eaten == 0 && sip.eatenShare > 0 && sip.target == nil && sip.targetShare == nil)
    }

    /// Whether anything was logged is the food's to say, not the drawing's.
    @Test func aDayIsLoggedOnceItHasCalories() {
        #expect(week(Array(repeating: 2_200, count: 7)).days.map(\.logged) == [true, false, true, false, false, false, false])
        let noon = monday.at(hour: 12, minute: 0, calendar: calendar)
        func logged(_ kcal: Double, scaleTop: Double? = nil) -> Bool {
            var board = WeekDesk.board(WeekLog(entries: [food(kcal, at: noon)]), week: monday, now: noon, calendar: calendar)
            if let scaleTop { board.scaleTop = scaleTop }
            return WeekCardFacts(board).days[0].logged
        }
        #expect(logged(0.3), "however little it rounds to")
        #expect(!logged(0), "black coffee")
        #expect(logged(2_180, scaleTop: 0), "with nothing to draw it by")
    }

    @Test func theAverageIsOverTheDaysThatSaySomething() {
        let average = week(Array(repeating: 2_200, count: 7)).average
        // Monday's 2,180, today's 1,239 with dinner, and Thursday's 1,900.
        #expect(average?.kcal == 1_773 && average?.logged == 1 && average?.planned == 2)
        #expect(average?.protein == 140 && average?.proteinTarget == 150)
        #expect(week(Array(repeating: 2_200, count: 7), protein: nil).average?.proteinTarget == nil)
        #expect(week(Array(repeating: 2_200, count: 7), protein: 0).average?.proteinTarget == nil)
        let empty = WeekDesk.board(WeekLog(entries: []), week: monday, now: monday.at(hour: 9, minute: 0, calendar: calendar), calendar: calendar)
        #expect(WeekCardFacts(empty).average == nil)
    }
}
