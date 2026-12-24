import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// What Plan's cards say, as facts each app words for itself.
@Suite("What Plan says")
struct PlanFactsTests {
    let monday = Day(year: 2026, month: 12, day: 7)

    func phase(_ kind: PhaseKind = .cut, rate: Double? = nil, weeks: Int, from start: Day? = nil) -> PlannedPhase {
        PlannedPhase(kind: kind, ratePerWeek: rate, weeks: weeks, start: start ?? monday)
    }

    func facts(_ phase: PlannedPhase, day: Int, delivered: Double? = nil) -> PhaseFacts {
        PhaseFacts(phase, today: monday.adding(days: day), deliveredRate: delivered)
    }

    // MARK: The page

    /// A Wednesday ten days into the person's cut, with what Plan's page reads set by hand.
    func found(_ phase: PlannedPhase? = nil, assessment: AssessmentProgress? = nil) -> MacroAnalysis {
        var analysis = PlanStartTests().analysis()
        analysis.phase = phase
        analysis.assessment = assessment
        return analysis
    }

    func assessed(_ day: Int, complete: Bool = false) -> AssessmentProgress {
        AssessmentProgress(day: day, totalDays: 21, learned: [], complete: complete)
    }

    @Test func theLineOverTheTitleIsThePhasesDatesOrHowFarTheAssessmentIs() {
        #expect(found(assessment: assessed(9)).planPlace == .assessment(day: 9, of: 21))
        #expect(found(assessment: assessed(21)).planPlace == .assessment(day: 21, of: 21), "its last day is one of it")
        #expect(found(assessment: assessed(21, complete: true)).planPlace == .plan && found().planPlace == .plan)
        var cut = phase(weeks: 4)
        #expect(found(cut).planPlace == .phase(start: monday, end: monday.adding(days: 27)))
        #expect(found(cut, assessment: assessed(9)).planPlace == .phase(start: monday, end: monday.adding(days: 27)))
        cut.endedEarly = monday.adding(days: 9)
        #expect(found(cut).planPlace == .phase(start: monday, end: monday.adding(days: 9)), "the day it ends, not its weeks'")
    }

    @Test func aRecommendationIsReadyOnceTheAssessmentIsOver() {
        #expect(!found(assessment: assessed(21)).recommendationIsReady)
        #expect(found(assessment: assessed(21, complete: true)).recommendationIsReady)
        #expect(found().recommendationIsReady, "with none to wait for")
    }

    @Test func aPlanCheckComesBeforeWhatFollowsThePlan() {
        var analysis = found()
        let next = plan([8])
        #expect(analysis.planChange(nextPlan: nil) == nil)
        #expect(analysis.planChange(nextPlan: next) == .next(next))
        let check = plan([2, 3])
        analysis.planCheck = check
        #expect(analysis.planChange(nextPlan: nil) == .check(check))
        #expect(analysis.planChange(nextPlan: next) == .check(check), "one of them, never both")
    }

    @Test func ownTargetsGiveWayOnlyToAPlanThatChangesToday() {
        let today = monday.adding(days: 2)
        let cut = phase(weeks: 4)
        let running = PhasePlan(phases: [cut], headline: "", reasons: [], confidence: nil, arc: "")
        let other = PhasePlan(phases: [phase(.maintenance, weeks: 4)], headline: "", reasons: [], confidence: nil, arc: "")
        var analysis = found(cut)
        analysis.plan = running
        func gives(_ plan: PhasePlan, fromPlanCheck: Bool = false) -> Bool {
            analysis.ownTargetsGiveWay(to: plan, fromPlanCheck: fromPlanCheck, today: today)
        }
        #expect(!gives(other) && !gives(other, fromPlanCheck: true), "the targets are the plan's already")
        analysis.own = OwnTargets.InForce(numbers: MacroTargets(kcal: 2_100, protein: 180, carbs: 210, fat: 60), since: monday)
        #expect(gives(other) && gives(running), "Replan starts today, a cut carried on too")
        #expect(!gives(running, fromPlanCheck: true), "the check's change waits for Monday, and yours stay until then")
        #expect(gives(other, fromPlanCheck: true), "its change is today's")
        analysis.plan = nil
        analysis.assessment = assessed(9)
        #expect(!gives(other), "an early look can't be started")
        analysis.assessment = assessed(21, complete: true)
        #expect(gives(other))
    }

    @Test func aPlanCheckShowsThePhasesStillToRun() {
        let plan = plan([2, 5, 6])
        func left(_ day: Day) -> [UUID] { plan.phases(from: day).map(\.id) }
        let ids = plan.phases.map(\.id)
        #expect(left(monday) == ids && left(monday.adding(days: -9)) == ids)
        #expect(left(plan.phases[0].end) == ids, "its last day is still to run")
        #expect(left(plan.phases[1].start) == Array(ids[1...]) && left(plan.phases[2].end) == [ids[2]])
        #expect(left(plan.phases[2].end.adding(days: 1)).isEmpty)
    }

    // MARK: The phase

    @Test func theFirstDayFillsASeventhOfTheFirstWeek() {
        let four = phase(weeks: 4)
        let first = facts(four, day: 0)
        #expect(first.week == 1 && first.weeks == 4 && first.kind == .cut)
        #expect(first.filled == [1.0 / 7, 0, 0, 0])
        #expect(facts(four, day: 6).filled == [1, 0, 0, 0])
        #expect(facts(four, day: 7).filled == [1, 8.0 / 7 - 1, 0, 0])
        #expect(facts(four, day: 27).filled == [1, 1, 1, 1])
        #expect(facts(four, day: 40).filled == [1, 1, 1, 1], "over, it stays full")
        #expect([6, 7, 27, 40].map { facts(four, day: $0).week } == [1, 2, 4, 4])
    }

    @Test func aPhaseUnderAFortnightAwayIsStillWeekOne() {
        for day in [-20, -13, -7, -1] {
            let ahead = facts(phase(weeks: 6), day: day)
            #expect(ahead.week == 1, "\(day)")
            #expect(ahead.filled == Array(repeating: 0, count: 6), "\(day)")
        }
    }

    @Test func overTwelveWeeksTwoAreLabelled() {
        #expect(facts(phase(weeks: 12), day: 30).labels == Array(1...12) && !facts(phase(weeks: 12), day: 30).sparse)
        #expect(facts(phase(weeks: 13), day: 30).labels == [1, 5] && facts(phase(weeks: 13), day: 30).sparse)
        #expect(!facts(phase(weeks: 1), day: 0).sparse, "one label of one is all of them")
        #expect(facts(phase(weeks: 16), day: 0).labels == [1])
        #expect(facts(phase(weeks: 16), day: 200).labels == [1, 16])
    }

    @Test func inWeekTwoTheFirstLabelGivesWay() {
        let long = phase(weeks: 16)
        #expect(facts(long, day: 7).labels == [2])
        #expect(facts(long, day: 20).labels == [3])
        #expect(facts(long, day: 21).labels == [1, 4])
        #expect(facts(phase(weeks: 12), day: 7).labels == Array(1...12), "with them all shown there's nothing to run into")
    }

    @Test func aCutHeldAtMaintenanceShowsZero() {
        #expect(facts(phase(weeks: 8), day: 0, delivered: 0).pace == 0)
        #expect(facts(phase(.miniCut, weeks: 4), day: 0, delivered: 0.002).pace == 0, "never shown as a gain")
        #expect(facts(phase(rate: 0, weeks: 8), day: 0).pace == 0)
    }

    @Test func maintenanceShowsNoPace() {
        for kind in [PhaseKind.maintenance, .dietBreak, .recomp] {
            #expect(facts(phase(kind, rate: 0, weeks: 8), day: 0).pace == nil, "\(kind)")
        }
        #expect(facts(phase(.leanBulk, rate: 0.0025, weeks: 8), day: 0).pace == 0.0025)
        #expect(facts(phase(.leanBulk, rate: 0, weeks: 8), day: 0).pace == nil)
    }

    @Test func theDeliveredPaceIsToAFifthOfATenth() {
        let cut = phase(rate: -0.0075, weeks: 8)
        #expect(facts(cut, day: 0).pace == -0.0075, "its own, with nothing delivered to go by")
        #expect(PhaseFacts.pace(cut, deliveredRate: nil) == -0.0075)
        #expect(PhaseFacts.pace(cut, deliveredRate: -0.00512) == -10 * 0.0005)
        #expect(PhaseFacts.pace(cut, deliveredRate: -0.0053) == -11 * 0.0005)
        #expect(facts(cut, day: 0, delivered: -0.0053).pace == -11 * 0.0005)
        #expect(facts(cut, day: 0, delivered: -0.0002).pace == 0)
    }

    /// Rounding a loss too small to show leaves −0, which is equal to 0 but goes into JSON as "-0".
    @Test func aPaceOfNothingIsPlainZero() throws {
        for delivered in [0, -0.0, -0.0002, 0.002] {
            let pace = PhaseFacts.pace(phase(weeks: 8), deliveredRate: delivered)
            let shown = try #require(facts(phase(weeks: 8), day: 0, delivered: delivered).pace)
            #expect(pace == 0 && pace.sign == .plus && shown == 0 && shown.sign == .plus, "\(delivered)")
            #expect(String(decoding: try JSONEncoder().encode([shown]), as: UTF8.self) == "[0]", "\(delivered)")
        }
    }

    // MARK: The year

    func plan(_ weeks: [Int]) -> PhasePlan {
        var start = monday
        let phases = weeks.enumerated().map { index, weeks in
            defer { start = start.adding(days: weeks * 7) }
            return phase(PhaseKind.allCases[index % PhaseKind.allCases.count], weeks: weeks, from: start)
        }
        return PhasePlan(phases: phases, headline: "", reasons: [], confidence: nil, arc: "")
    }

    @Test func aShortPhaseKeepsRoomForItsName() {
        let plan = plan([2, 5, 6, 12])
        let year = YearFacts(plan, today: monday)
        #expect(year.parts.map(\.weight) == [5, 5, 6, 12] && year.parts.map(\.weeks) == [2, 5, 6, 12])
        #expect(year.parts.map(\.id) == plan.phases.map(\.id) && year.parts.map(\.kind) == plan.phases.map(\.kind))
        #expect(year.parts.map(\.start) == plan.phases.map(\.start) && year.parts.map(\.now) == [true, false, false, false])
        #expect(YearFacts(plan, today: monday.adding(days: -1)).parts.allSatisfy { !$0.now }, "one that starts tomorrow isn't now")
    }

    @Test func aPhaseWithin45DaysHasItsDate() {
        let plan = plan([8, 4])
        #expect(YearFacts(plan, today: monday.adding(days: 11)).parts.map(\.near) == [true, true], "45 days off")
        #expect(YearFacts(plan, today: monday.adding(days: 10)).parts.map(\.near) == [true, false], "46")
    }

    @Test func onePhaseHasNoEndMonth() {
        #expect(YearFacts(plan([8]), today: monday).until == nil)
        let two = plan([8, 4])
        #expect(YearFacts(two, today: monday).until == two.phases[1].end)
        // Those over are gone, from the day after.
        let last = YearFacts(two, today: two.phases[0].end)
        #expect(last.parts.map(\.now) == [true, false])
        let after = YearFacts(two, today: two.phases[1].start)
        #expect(after.parts.map(\.id) == [two.phases[1].id] && after.parts.map(\.now) == [true] && after.until == nil)
        #expect(YearFacts(two, today: two.phases[1].end.adding(days: 1)).parts.isEmpty)
    }

    /// A review can end a phase partway through a week, before its weeks are up, and what counts from
    /// then on is the day it ended.
    @Test func aPhaseEndedEarlyIsGoneFromTheDayAfter() {
        var plan = plan([8, 4])
        let ended = monday.adding(days: 30)
        plan.phases[0].endedEarly = ended
        plan.phases[1].start = ended.adding(days: 1)
        #expect(YearFacts(plan, today: ended).parts.map(\.now) == [true, false])
        let after = YearFacts(plan, today: ended.adding(days: 1))
        #expect(after.parts.map(\.id) == [plan.phases[1].id] && after.parts.map(\.now) == [true] && after.until == nil)
        // The last one's end is the day it ends, not the end of its weeks.
        let last = plan.phases[1].start.adding(days: 17)
        plan.phases[1].endedEarly = last
        #expect(YearFacts(plan, today: monday).until == last)
        #expect(YearFacts(plan, today: last).parts.count == 1 && YearFacts(plan, today: last.adding(days: 1)).parts.isEmpty)
    }

    // MARK: Next week

    func nextWeek(kcal: Double?, protein: Double?, carbs: Double?, fat: Double?) -> MacroAnalysis.NextWeek {
        var targets = PlanStartTests().analysis().targets
        targets.kcal = kcal
        targets.protein = protein
        targets.carbs = carbs
        targets.fat = fat
        return MacroAnalysis.NextWeek(day: monday, targets: targets, phase: nil)
    }

    @Test func aTripFromMondayHasNoNumbersToShow() {
        #expect(nextWeek(kcal: nil, protein: nil, carbs: nil, fat: nil).shown(allMacros: true) == nil)
        let hidden = nextWeek(kcal: nil, protein: nil, carbs: 200, fat: 60)
        #expect(hidden.shown(allMacros: false) == nil && hidden.shown(allMacros: true) != nil)
    }

    @Test func carbsAndFatOnlyWhereTheyAreShown() {
        let next = nextWeek(kcal: 2_300, protein: 180, carbs: 230, fat: 60)
        #expect(next.shown(allMacros: true) == .init(kcal: 2_300, protein: 180, carbs: 230, fat: 60))
        #expect(next.shown(allMacros: false) == .init(kcal: 2_300, protein: 180))
        #expect(nextWeek(kcal: nil, protein: 180, carbs: nil, fat: nil).shown(allMacros: true) == .init(protein: 180), "a crunch's protein alone")
    }

    // MARK: The notes and the person's own targets

    @Test func planLeavesOutTheNotesItsOtherLinesSay() {
        func targets(_ mode: DailyTargets.Mode, note: String = "A note.") -> DailyTargets {
            DailyTargets(mode: mode, kcal: 2_300, protein: 180, carbs: 230, fat: 60, note: note)
        }
        for mode in [DailyTargets.Mode.assessment, .dietBreak, .bulkDeload, .crunch, .illness, .vacation] {
            #expect(targets(mode).noteOnPlan == "A note." && targets(mode).noteOnToday == "A note.", "\(mode)")
            #expect(targets(mode, note: "").noteOnPlan == nil && targets(mode, note: "").noteOnToday == nil, "\(mode)")
        }
        #expect(targets(.phase).noteOnPlan == nil && targets(.phase).noteOnToday == nil)
        // Plan has a line of its own for them; Today has only the note.
        #expect(targets(.own).noteOnPlan == nil && targets(.own).noteOnToday == "A note.")
    }

    @Test func ownTargetsFromTodayHaveNoDayToName() {
        let own = OwnTargets.InForce(numbers: MacroTargets(kcal: 2_100, protein: 180, carbs: 210, fat: 60), since: monday)
        #expect(own.saidSince(on: monday) == nil)
        #expect(own.saidSince(on: monday.adding(days: 1)) == monday && own.saidSince(on: monday.adding(days: 40)) == monday)
    }

    @Test func underOwnTargetsTheLineSaysThePlansNumbersOrMaintenance() {
        var analysis = PlanStartTests().analysis()
        analysis.planNumbers = MacroTargets(kcal: 2_150, protein: 165, carbs: 230, fat: 60)
        analysis.maintenance.kcal = 2_610
        analysis.planSource = .plan
        #expect(analysis.ownTargetsLine == .plan(kcal: 2_150, protein: 165))
        analysis.planSource = .maintenance
        #expect(analysis.ownTargetsLine == .maintenance(kcal: 2_610), "the assessment sets no calories")
        analysis.planSource = .startingPoint
        #expect(analysis.ownTargetsLine == .maintenance(kcal: 2_610), "nor does setup")
    }

    // MARK: The history

    @Test func theHistoryIsTheLastEightNewestFirst() {
        let person = WeeklyCheckInTests()
        let checkIns = (0..<10).map { person.checkIn(on: monday.adding(days: $0 * 7)) }
        let ten = CheckInHistoryFacts(checkIns)
        #expect(ten.rows.map(\.day) == checkIns[2...].reversed().map(\.day) && ten.more)
        let eight = CheckInHistoryFacts(Array(checkIns.prefix(8)))
        #expect(eight.rows.map(\.day) == checkIns[..<8].reversed().map(\.day) && !eight.more, "all there are")
        #expect(CheckInHistoryFacts(Array(checkIns.prefix(9))).more)
        #expect(CheckInHistoryFacts([]).rows.isEmpty && !CheckInHistoryFacts([]).more)
    }

    // MARK: The trend and the finish line

    @Test func theTrendUnderOwnTargetsWaitsForAVerdict() {
        var analysis = PlanStartTests().analysis()
        func line(_ change: Double?, _ pace: PhasePace.Verdict?, aim: Double?) -> TrendLine {
            analysis.weeklyChange = change
            analysis.pace = pace
            analysis.ownAim = aim
            return analysis.trendLine
        }
        #expect(line(-0.6, nil, aim: -0.5) == .aims(-0.6, -0.5))
        #expect(line(-0.6, nil, aim: 0) == .aims(-0.6, 0), "0 holds, which is still an aim")
        #expect(line(-0.6, .onPace, aim: -0.5) == .change(-0.6, .onPace, own: true))
        #expect(line(-0.6, .slower, aim: nil) == .change(-0.6, .slower, own: false))
        #expect(line(-0.6, nil, aim: nil) == .change(-0.6, nil, own: false), "the plan's, with no phase to judge by")
        #expect(line(nil, .onPace, aim: -0.5) == .none && line(nil, nil, aim: nil) == .none)
    }

    @Test func aWeeklyChangeHasASignOnceItReadsAsOne() {
        // Two decimals are shown, so anything up to half of the last of them is "0.00", which goes neither way.
        #expect([0.0051, 0.44, 12].allSatisfy { TrendLine.sign(of: $0) == .plus })
        #expect([-0.0051, -1.09, -12].allSatisfy { TrendLine.sign(of: $0) == .minus })
        #expect([0.005, 0.004, 0, -0.0, -0.004, -0.005].allSatisfy { TrendLine.sign(of: $0) == nil })
    }

    @Test func theFinishLineIsSaidInACutAlone() throws {
        let person = WeeklyCheckInTests()
        let today = person.cutStart.adding(days: 9)
        func analysis(_ kind: PhaseKind, goals: [OutcomeGoal] = [.leaner]) -> MacroAnalysis {
            var state = person.state(today: today, strength: .onPace, checkIns: [person.checkIn(on: person.cutStart)])
            state.plan = PlanStartTests().plan(kind, from: person.cutStart)
            state.profile.goals = goals
            state.lift?.measurements = BodyMeasurements(day: today, waistCm: 89)
            return MacroAnalyst.analyse(state)
        }
        #expect(analysis(.cut).finishLineProgress(in: .cm) == "6 cm to your finish line")
        #expect(analysis(.miniCut).finishLineProgress(in: .inch) == "2.5 in to your finish line")
        #expect(analysis(.leanBulk).finishLineProgress(in: .cm) == nil)
        #expect(analysis(.cut, goals: [.stronger]).finishLineProgress(in: .cm) == nil)
    }

    @Test func theFinishLineIsForLeanerWhereATapeCanBeHad() throws {
        let person = WeeklyCheckInTests()
        let today = person.cutStart.adding(days: 9)
        var profile = person.state(today: today, strength: .onPace, checkIns: []).profile
        func shown(_ goals: [OutcomeGoal], readsLift: Bool, tape: Bool = false, own: Double? = nil) -> FinishWaist? {
            var checkIn = person.checkIn(on: person.cutStart)
            checkIn.waist = tape ? TapeReading(cm: 89, day: person.cutStart) : nil
            var state = person.state(today: today, strength: .onPace, checkIns: [checkIn])
            state.profile.goals = goals
            state.readsLift = readsLift
            profile.goals = goals
            return MacroAnalyst.analyse(state).finishWaist(own: own, profile: profile)
        }
        #expect(shown([.leaner], readsLift: true) == FinishWaist(own: nil, profile: profile))
        #expect(shown([.stronger, .leaner], readsLift: true, own: 86) == FinishWaist(own: 86, profile: profile))
        #expect(shown([.stronger], readsLift: true) == nil && shown([], readsLift: true, own: 86) == nil)
        // Where Stadig Lift's measurements can't be had it's a waist nothing is measured against, until a check-in has a tape.
        #expect(shown([.leaner], readsLift: false) == nil && shown([.leaner], readsLift: false, own: 86) == nil)
        #expect(shown([.leaner], readsLift: false, tape: true) == FinishWaist(own: nil, profile: profile))
        #expect(shown([.stronger], readsLift: false, tape: true) == nil)
    }

    /// Goals, height and units change in Settings, or in Stadig Lift, before the next analysis is in. Plan's line is of the
    /// person as they are now, so it follows the profile it's given and not the one the analysis was made with.
    @Test func theFinishLineIsForTheProfileItsGiven() throws {
        let person = WeeklyCheckInTests()
        var state = person.state(today: person.cutStart.adding(days: 9), strength: .onPace, checkIns: [person.checkIn(on: person.cutStart)])
        state.profile.goals = [.leaner]
        let leaner = MacroAnalyst.analyse(state)
        var now = state.profile
        now.heightCm = 200
        now.units.length = .inch
        // 0.46 of 200 cm is 92 cm: 36.2 inches, to the quarter.
        #expect(leaner.finishWaist(own: nil, profile: now) == FinishWaist(value: 36.25, unit: .inch, isDefault: true))
        #expect(leaner.finishWaist(own: nil, profile: state.profile) != leaner.finishWaist(own: nil, profile: now))
        now.goals = [.stronger]
        #expect(leaner.finishWaist(own: nil, profile: now) == nil, "Leaner was given up since")
        state.profile.goals = [.stronger]
        now.goals = [.leaner]
        #expect(MacroAnalyst.analyse(state).finishWaist(own: nil, profile: now) != nil, "Leaner was chosen since")
    }

    // MARK: Maintenance

    func estimate(_ kcal: Double, low: Double, high: Double, formula: Double) -> MaintenanceEstimate {
        MaintenanceEstimate(kcal: kcal, low: low, high: high, basis: .blended, days: 12, formula: formula)
    }

    @Test func surenessTurnsAt200And350() {
        func sureness(_ spread: Double) -> (MaintenanceEstimate.Sureness, String) {
            let estimate = estimate(2_400, low: 2_400 - spread, high: 2_400 + spread, formula: 2_400)
            return (estimate.sureness, estimate.label)
        }
        #expect(sureness(199.5) == (.good, "Solid"))
        #expect(sureness(200) == (.fair, "Getting there") && sureness(349.5) == (.fair, "Getting there"))
        #expect(sureness(350) == (.wide, "Early estimate, still learning"))
    }

    /// The bar's places, by kcal along a ruler `width` across.
    func bar(_ low: Double, _ high: Double, value: Double, formula: Double, of width: Double) -> MaintenanceEstimate.Bar {
        .init(low: low / width, high: high / width, value: value / width, formula: formula / width)
    }

    @Test func theBarKeepsTheFormulaInside() {
        // 150 kcal of room either side of 2,000 and 3,000: 1,300 across.
        let above = estimate(2_300, low: 2_000, high: 2_600, formula: 3_000).bar
        #expect(above == bar(150, 750, value: 450, formula: 1_150, of: 1_300))
        let below = estimate(2_300, low: 2_000, high: 2_600, formula: 1_500).bar
        #expect(below == bar(650, 1_250, value: 950, formula: 150, of: 1_400))
        let inside = estimate(2_300, low: 2_000, high: 2_600, formula: 2_300).bar
        #expect(inside == bar(150, 750, value: 450, formula: 450, of: 900))
        // An estimate outside its own range stays on the ruler.
        #expect(estimate(9_000, low: 2_000, high: 2_600, formula: 2_300).bar.value == 1)
    }

    // MARK: The next check-in

    @Test func theNextCheckInAWeekOnIsAWeekday() {
        let person = WeeklyCheckInTests()
        let sunday = person.cutStart.adding(days: 6)
        let last = person.checkIn(on: person.cutStart)
        #expect(NextCheckInFacts([last], today: person.cutStart) == facts(sunday, .week))
        #expect(NextCheckInFacts([last], today: sunday.adding(days: -1)) == facts(sunday, .week))
        #expect(NextCheckInFacts([last], today: sunday) == facts(sunday, .today), "due")
        // Made: the Sunday after, a week on, by the newest and not the one in force.
        let made = person.checkIn(on: person.cutStart.adding(days: 7))
        #expect(NextCheckInFacts([last, made], today: sunday) == facts(sunday.adding(days: 7), .week))
        #expect(NextCheckInFacts([], today: sunday) == facts(sunday, .today))
    }

    func facts(_ day: Day, _ when: NextCheckInFacts.When) -> NextCheckInFacts {
        var facts = NextCheckInFacts([], today: day)
        facts.when = when
        return facts
    }

    @Test func eightDaysOnIsADate() {
        #expect(NextCheckInFacts.When(monday.adding(days: -1), today: monday) == .today, "late")
        #expect(NextCheckInFacts.When(monday, today: monday) == .today)
        #expect(NextCheckInFacts.When(monday.adding(days: 1), today: monday) == .week)
        #expect(NextCheckInFacts.When(monday.adding(days: 7), today: monday) == .week)
        #expect(NextCheckInFacts.When(monday.adding(days: 8), today: monday) == .later)
        // Made late, on a Friday: ten days to the next Monday, nine to its Sunday.
        let person = WeeklyCheckInTests()
        let friday = person.cutStart.adding(days: 11)
        #expect(NextCheckInFacts([person.checkIn(on: friday)], today: friday) == facts(friday.adding(days: 9), .later))
    }
}
