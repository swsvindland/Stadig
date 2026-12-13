import Foundation
import MealPlanner
import NutritionEngine
import SystemCore
import SystemStore
import Testing

@testable import MacroTrack

/// The week's check-in through the app model: the change to the plan it found, kept or used, and the
/// check-in put away on Today, each as a relaunch over the same store finds it. The rules are
/// NutritionEngine's (`WeeklyCheckInTests`).
@MainActor
struct WeekCheckInAppTests {
    /// The sample person ten days into a cut, with Stadig Lift saying strength is `strength` and
    /// the last check-in on the cut's first day: ten days back, a check-in is due today whatever
    /// day of the week it is.
    func cutting(_ environment: TestEnvironment, strength: Trajectory, lastCheckIn: Int = 10) throws -> AppModel {
        let model = environment.model()
        SampleData.seedIfEmpty(model)
        let lift = AppSummary(app: .liftTrack, stats: [StatReading(stat: .strength, score: 55, label: "Strength", trend: strength)])
        try environment.shared.write(lift, to: .summary(.liftTrack), by: .liftTrack)
        model.readShared()
        let begun = model.today.adding(days: -10)
        let cut = PhasePlan(phases: [PlannedPhase(kind: .cut, weeks: 8, start: begun)], headline: "Cut", reasons: [], confidence: nil, arc: "")
        model.start(cut)
        // As if the cut had been started back then: nothing's been seen of today's check-in.
        model.updateSettings { $0.checkInPutAway = nil }
        for old in model.store.all(CheckIn.self) { model.store.delete(CheckIn.self, id: old.id) }
        let maintenance = try #require(model.analysis?.maintenance.kcal)
        let resting = try #require(model.analysis?.restingKcal)
        model.store.save(
            CheckIns.start(
                cut, today: model.today.adding(days: -lastCheckIn), maintenance: maintenance, weightKg: 84, referenceKg: 80,
                restingKcal: resting))
        model.reload()
        return model
    }

    /// Monday, December 14, 2026: the tests held at a day (`TestEnvironment.model(on:)`) are held
    /// at it or the Sunday before, whatever day they run on.
    static let monday = Day(year: 2026, month: 12, day: 14)
    static let sunday = Day(year: 2026, month: 12, day: 13)

    /// The person's own 12-week cut, from Monday, November 16.
    static let cut = PlannedPhase(
        id: PlannedPhase.stableID(start: Day(year: 2026, month: 11, day: 16)), kind: .cut, weeks: 12,
        start: Day(year: 2026, month: 11, day: 16))

    /// Last Monday's check-in for the cut: 2,450 kcal on a maintenance of 2,600. The weight has held
    /// since, so this week's takes calories down a step, and Monday's numbers aren't today's.
    static let lastWeek = CheckIn(
        id: CheckIn.id(for: Day(year: 2026, month: 12, day: 7)), day: Day(year: 2026, month: 12, day: 7), expenditure: 2_600,
        kcal: 2_450, protein: 165, carbs: 280, fat: 78, status: .updated, reason: "Maintenance holding at about 2,600 kcal.",
        madeFor: PhaseStamp(cut), updatedAt: Day(year: 2026, month: 12, day: 7).date())

    /// Someone eating a steady 2,600 kcal at 84 kg since October, in their own cut (`cut`), with last
    /// Monday's check-in (`lastWeek`) and, when given, Stadig Lift saying strength is `strength`; the
    /// model held at `today`.
    func ownCut(_ environment: TestEnvironment, on today: Day, strength: Trajectory? = nil) throws -> AppModel {
        let model = environment.model(on: today)
        environment.seedSteadyEater(since: Day(year: 2026, month: 10, day: 5), today: today)
        let begun = Self.cut.start
        environment.store.save(
            PhasePlan(phases: [Self.cut], headline: "Cut", reasons: [], confidence: nil, arc: "", created: begun.date(), updatedAt: begun.date()))
        environment.store.save(Self.lastWeek)
        if let strength {
            let lift = AppSummary(app: .liftTrack, stats: [StatReading(stat: .strength, score: 55, label: "Strength", trend: strength)])
            try environment.shared.write(lift, to: .summary(.liftTrack), by: .liftTrack)
        }
        model.reload()
        return model
    }

    @Test func aChangeFoundAtTheCheckInIsOfferedUntilItsKept() throws {
        let environment = TestEnvironment()
        let model = try cutting(environment, strength: .regressing)
        let checkIn = try #require(model.checkIns.last)
        #expect(checkIn.day == model.today && checkIn.planCheck != nil, "the weekly check-in applied itself and looked at the plan")
        let change = try #require(model.analysis?.planCheck)
        #expect(model.analysis?.weekCheckIn == .planCheck(change), "Today shows it")
        #expect(!(model.analysis?.actions.contains { $0.title == "Plan check" } ?? true))

        model.keepPlan()
        #expect(model.analysis?.planCheck == nil && model.analysis?.weekCheckIn == nil && model.checkIns.last?.planCheck == nil)
        #expect(model.plan?.phases.map(\.kind) == [.cut])
        // Kept on every device, and not asked again until the next check-in.
        let again = environment.model()
        #expect(again.analysis?.planCheck == nil && again.checkIns.count == model.checkIns.count)
    }

    @Test func usingItOnMondayStartsTheChangeThatDay() throws {
        let environment = TestEnvironment()
        let monday = Self.monday
        let model = try ownCut(environment, on: monday, strength: .regressing)
        let week = try #require(model.checkIns.last)
        #expect(week.day == monday && week.planCheck != nil, "Monday's check-in, made on the day, looked at the plan")
        let change = try #require(model.analysis?.planCheck)
        #expect(change.phases.last?.kind == .dietBreak && change.phases.last?.start == monday)

        model.start(change, fromPlanCheck: true)
        let plan = try #require(model.plan)
        let diet = try #require(plan.phases.last)
        #expect(diet.kind == .dietBreak && diet.start == monday)
        #expect(model.analysis?.phase?.kind == .dietBreak, "the break's targets from today")
        // On a Monday the change replaces the day's check-in.
        let mondays = environment.store.all(CheckIn.self).filter { $0.day == monday }
        #expect(mondays.count == 1 && mondays.first?.planCheck == nil && mondays.first?.madeFor == PhaseStamp(diet))
        #expect(model.analysis?.planCheck == nil, "the plan's new check-in replaces the one that found it")
        #expect(model.analysis?.weekCheckIn == nil, "choosing the plan saw to the week's check-in")
        #expect(environment.store.all(PhasePlan.self).map(\.id) == [plan.id])
    }

    @Test func usingItMidweekStartsTheChangeOnTheNextMonday() throws {
        let environment = TestEnvironment()
        let model = try ownCut(environment, on: Self.monday, strength: .regressing)
        let week = try #require(model.checkIns.last)
        #expect(week.day == Self.monday && week.planCheck != nil)
        // Seen to on Wednesday.
        let wednesday = Self.monday.adding(days: 2)
        let next = Self.monday.adding(days: 7)
        model.pinnedDay = wednesday
        model.recompute()
        let change = try #require(model.analysis?.planCheck)
        #expect(change.phases.last?.kind == .dietBreak && change.phases.last?.start == next, "a week isn't cut in two")
        let cut = try #require(model.plan?.phase(on: wednesday)?.id)
        let kcal = try #require(model.analysis?.targets.kcal)

        model.start(change, fromPlanCheck: true)
        let plan = try #require(model.plan)
        #expect(plan.phases.last?.kind == .dietBreak && plan.phases.last?.start == next)
        // Today's phase, and so its targets, stay the cut's, and the week's check-in stays as it was made.
        #expect(plan.phase(on: wednesday)?.id == cut && model.analysis?.targets.kcal == kcal)
        #expect(model.checkIns.last?.day == Self.monday && model.checkIns.last?.planCheck != nil)
        #expect(model.analysis?.planCheck == nil, "the change is the plan now")
        #expect(environment.store.all(PhasePlan.self).map(\.id) == [plan.id])
    }

    @Test func aRuleThatHoldsBetweenCheckInsWaits() throws {
        // Checked in yesterday: the next is days away, so the cut stands until then.
        let model = try cutting(TestEnvironment(), strength: .regressing, lastCheckIn: 1)
        #expect(model.checkIns.last?.day == model.today.adding(days: -1))
        #expect(model.analysis?.planCheck == nil && model.analysis?.weekCheckIn == nil)
    }

    @Test func theCheckInIsPutAwayOnEveryDevice() throws {
        let environment = TestEnvironment()
        let model = try cutting(environment, strength: .onPace)
        let checkIn = try #require(model.checkIns.last)
        #expect(checkIn.day == model.today && checkIn.planCheck == nil)
        guard case .targets(let shown, _)? = model.analysis?.weekCheckIn else {
            Issue.record("Today shows the check-in: \(String(describing: model.analysis?.weekCheckIn))")
            return
        }
        #expect(shown == checkIn)

        model.putAwayCheckIn()
        #expect(model.settings.checkInPutAway == model.today && model.analysis?.weekCheckIn == nil)
        #expect(environment.model().analysis?.weekCheckIn == nil)
    }

    @Test func sundayCheckIn() throws {
        let environment = TestEnvironment()
        let sunday = Self.sunday
        let monday = sunday.adding(days: 1)
        let model = try ownCut(environment, on: sunday)

        // Made on Sunday, dated the Monday its targets start; today's are still last week's.
        let made = try #require(model.checkIns.last)
        #expect(made.day == monday && made.id == CheckIn.id(for: monday) && made.madeFor == PhaseStamp(Self.cut))
        #expect(environment.store.all(CheckIn.self).count == 2)
        #expect(made.kcal != Self.lastWeek.kcal, "the week's review moved the calories")
        #expect(model.analysis?.checkIn?.day == Self.lastWeek.day && model.targets(on: sunday)?.kcal == Self.lastWeek.kcal)
        let next = try #require(model.analysis?.nextWeek)
        #expect(next.day == monday && next.targets.kcal == made.kcal && next.phase == nil, "Monday's numbers, the cut running on")
        #expect(made.eyebrow(today: sunday) == "Next week")
        #expect(model.nextCheckIn == sunday.adding(days: 7), "the next is made the Sunday after, not today again")

        // The questions about the week that's ending go on the check-in made for the one ahead.
        #expect(model.answerableCheckIn?.id == made.id)
        model.answer(WeekAnswers(hunger: .aLot))
        #expect(model.weekAnswers == WeekAnswers(hunger: .aLot))
        #expect(environment.store.get(CheckIn.self, id: made.id)?.answers == WeekAnswers(hunger: .aLot))
        #expect(environment.store.get(CheckIn.self, id: Self.lastWeek.id)?.answers == nil, "not on last week's")

        model.answer(WeekAnswers(hunger: .aLot, tiredness: .fine, keepGoing: .yes))
        #expect(model.settings.checkInPutAway == monday && model.analysis?.weekCheckIn == nil, "all three put it away")
        #expect(environment.store.all(CheckIn.self).count == 2, "no other check-in made")
    }

    @Test func choosingAPlanOnSundaySeesToNextWeeksCheckIn() throws {
        let environment = TestEnvironment()
        let model = try ownCut(environment, on: Self.sunday)
        #expect(model.analysis?.weekCheckIn != nil, "next week's check-in, on Today from Sunday")

        model.choose(.maintenance, over: nil)
        #expect(model.plan?.phase(on: Self.monday)?.kind == .maintenance)
        #expect(model.settings.checkInPutAway == Self.monday && model.analysis?.weekCheckIn == nil, "put away, not Sunday's")
    }

    @Test func mealPlanFromSunday() throws {
        let environment = TestEnvironment()
        let model = try ownCut(environment, on: Self.sunday)
        let next = try #require(model.analysis?.nextWeek)
        #expect(next.targets.kcal != model.analysis?.targets.kcal, "Monday's calories aren't Sunday's")

        let start = model.planStart(tomorrow: false)
        #expect(start == next.day && model.planStart(tomorrow: true) == next.day)
        let plan = model.makeMealPlan(preferences: PlanPreferences(slots: [.lunch, .dinner]), start: start)
        let kcal = try #require(next.targets.kcal)
        let protein = try #require(next.targets.protein)
        let carbs = try #require(next.targets.carbs)
        let fat = try #require(next.targets.fat)
        #expect(plan.targets == PlanTargets(kcal: kcal, protein: protein, carbs: carbs, fat: fat), "sized to the week it's eaten in")
    }

    @Test func mealPlanFromSundayAfterADeloadOffTheWeeks() throws {
        let environment = TestEnvironment()
        let model = try ownCut(environment, on: Self.sunday)
        // Stadig Lift's deload from Wednesday to Tuesday: next week's Monday and Tuesday are at maintenance.
        let deload = DayRange(Self.sunday.adding(days: -4), Self.monday.adding(days: 1))
        let calendar = SystemCalendar(currentBlock: nil, deloads: [deload], checkIns: [], updated: Self.sunday.date(), publishedBy: .liftTrack)
        try environment.shared.write(calendar, to: .calendar, by: .liftTrack)
        model.reload()
        let monday = try #require(model.targets(on: Self.monday))
        let cut = try #require(model.targets(on: Self.monday.adding(days: 2)))
        #expect(monday.mode == .dietBreak && cut.mode == .phase && monday.kcal != cut.kcal)

        let plan = model.makeMealPlan(preferences: PlanPreferences(slots: [.lunch, .dinner]), start: model.planStart(tomorrow: false))
        let kcal = try #require(cut.kcal)
        let protein = try #require(cut.protein)
        let carbs = try #require(cut.carbs)
        let fat = try #require(cut.fat)
        #expect(plan.start == Self.monday)
        #expect(
            plan.targets == PlanTargets(kcal: kcal, protein: protein, carbs: carbs, fat: fat), "sized to the cut's five days, not the deload's two")
    }
}
