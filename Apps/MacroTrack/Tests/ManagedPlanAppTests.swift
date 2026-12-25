import Foundation
import NutritionEngine
import SystemCore
import SystemStore
import Testing

@testable import MacroTrack

/// The managed plan through the app model: the week's answers on its check-in, a deload's decision
/// saved once, Replan, Keep cutting, the finish line's goal change, a mini-cut until a trip and the
/// finish line in the person's units, each as a relaunch over the same store finds it. The rules are
/// NutritionEngine's (`ManagedDecisionTests`, `ManagedPlanTests`).
@MainActor
struct ManagedPlanAppTests {
    /// Stadig Lift's deload week, from two days ago to four days on: a decision week running today.
    static func deload(_ today: Day) -> DayRange { DayRange(today.adding(days: -2), today.adding(days: 4)) }

    /// Thursday, December 10, 2026: the day the deload decision tests are held at. Its deload
    /// (`deload`) runs Tuesday to Monday, off the weeks, so the decision lands on the Monday after
    /// the Sunday nearest its end and the cut ends that Sunday, the 13th, a day before the deload does.
    static let thursday = Day(year: 2026, month: 12, day: 10)

    /// The sample person (Bigger and stronger and Leaner, 180 cm, about 84 kg) in a cut begun `begun`
    /// days ago, Stadig Macro's to run or their own, with a check-in on each of `checkIns` days back,
    /// the latest carrying `answers` and `waist`. With the latest three days back none is due today;
    /// ten days back, one is due and applies itself. 20 days in, without Stadig Lift, the cut's own
    /// decision week (the last of its first five) is a week off. Held at `day`, the person is
    /// someone eating a steady 2,600 kcal at 84 kg for four weeks (`seedSteadyEater`) with the same
    /// goals, rather than the sample data, which follows the clock.
    func cutting(
        _ environment: TestEnvironment, managed: Bool, on day: Day? = nil, begun: Int = 20, checkIns: [Int] = [3],
        answers: WeekAnswers? = nil, waist: TapeReading? = nil
    ) throws -> AppModel {
        let model: AppModel
        if let day {
            model = environment.model(on: day)
            environment.seedSteadyEater(since: day.adding(days: -28), today: day, goals: [.biggerAndStronger, .leaner])
            model.reload()
        } else {
            model = environment.model()
            SampleData.seedIfEmpty(model)
        }
        let start = model.today.adding(days: -begun)
        let cut = PlannedPhase(id: PlannedPhase.stableID(start: start), kind: .cut, ratePerWeek: -0.0075, weeks: 15, start: start)
        model.start(
            PhasePlan(
                phases: [cut], headline: "Cut", reasons: [], confidence: nil, arc: "", managed: managed ? true : nil,
                goals: model.profile?.goals))
        // As if the cut had been running all along: these are its check-ins, and none has been seen.
        model.updateSettings { $0.checkInPutAway = nil }
        for old in model.store.all(CheckIn.self) { model.store.delete(CheckIn.self, id: old.id) }
        let plan = try #require(model.plan)
        let maintenance = try #require(model.analysis?.maintenance.kcal)
        let resting = try #require(model.analysis?.restingKcal)
        for back in checkIns {
            var checkIn = CheckIns.start(
                plan, today: model.today.adding(days: -back), maintenance: maintenance, weightKg: 84, referenceKg: 80, restingKcal: resting)
            if back == checkIns.min() {
                checkIn.answers = answers
                checkIn.waist = waist
            }
            model.store.save(checkIn)
        }
        model.reload()
        return model
    }

    /// Stadig Lift publishing the deload week running today, and its summary with it when given.
    func publishDeload(_ environment: TestEnvironment, today: Day, lift: AppSummary? = nil) throws {
        let week = Self.deload(today)
        let calendar = SystemCalendar(
            currentBlock: DayRange(week.start.adding(weeks: -4), week.end), deloads: [week], checkIns: [], publishedBy: .liftTrack)
        try environment.shared.write(calendar, to: .calendar, by: .liftTrack)
        if let lift { try environment.shared.write(lift, to: .summary(.liftTrack), by: .liftTrack) }
    }

    /// A managed cut at its deload with two tapes under the default finish line (83 cm at 180 cm):
    /// three days ago on the check-in, and Stadig Lift's yesterday.
    func atTheFinish(_ environment: TestEnvironment) throws -> AppModel {
        let today = Day.today
        let model = try cutting(environment, managed: true, waist: TapeReading(cm: 80.5, day: today.adding(days: -3)))
        let tape = BodyMeasurements(day: today.adding(days: -1), waistCm: 80)
        try publishDeload(environment, today: model.today, lift: AppSummary(app: .liftTrack, measurements: tape))
        model.reload()
        return model
    }

    @Test("Answers are saved on the week's check-in and read back after a relaunch")
    func answersSurvive() throws {
        let environment = TestEnvironment()
        let model = try cutting(environment, managed: false, checkIns: [10])
        let week = try #require(model.checkIns.last)
        #expect(week.day == model.today, "the week's check-in applied itself")
        #expect(model.analysis?.asksHowItFelt == true && model.weekAnswers == nil)

        model.answer(WeekAnswers(hunger: .aLot))
        let again = environment.model()
        #expect(again.weekAnswers == WeekAnswers(hunger: .aLot))
        let saved = try #require(again.checkIns.last)
        #expect(saved.id == week.id && saved.kcal == week.kcal, "on the week's check-in, its targets as they were")
    }

    @Test("Answering all three puts the check-in away; changing one later in the week replaces it")
    func answering() throws {
        let environment = TestEnvironment()
        // The week's check-in two days ago, a week after the one before it: on Today still.
        let model = try cutting(environment, managed: false, checkIns: [12, 2])
        let week = try #require(model.checkIns.last)
        #expect(week.day == model.today.adding(days: -2) && model.analysis?.weekCheckIn != nil)

        model.answer(WeekAnswers(hunger: .some, tiredness: .fine))
        #expect(model.settings.checkInPutAway == nil && model.analysis?.weekCheckIn != nil, "two of three leave it on Today")

        let all = WeekAnswers(hunger: .some, tiredness: .fine, keepGoing: .yes)
        model.answer(all)
        #expect(model.settings.checkInPutAway == week.day && model.analysis?.weekCheckIn == nil)
        #expect(model.weekAnswers == all)

        var changed = all
        changed.keepGoing = .notSure
        model.answer(changed)
        let stored = environment.store.all(CheckIn.self)
        #expect(stored.count == 2 && stored.filter { $0.day == week.day }.map(\.id) == [week.id], "the same check-in, not another")
        #expect(model.settings.checkInPutAway == week.day)
        #expect(environment.model().weekAnswers == changed)
    }

    @Test("Two models over one store apply the deload's decision once")
    func decisionOnce() throws {
        let environment = TestEnvironment()
        let first = try cutting(environment, managed: true, on: Self.thursday, answers: WeekAnswers(keepGoing: .no))
        let today = first.today
        let analysed = try #require(first.plan)
        #expect(analysed.decision == nil, "no decision before the deload")
        let second = environment.model(on: today)

        try publishDeload(environment, today: today)
        first.reload()
        let decided = try #require(first.plan)
        #expect(decided.decision?.deload == Self.deload(today))
        #expect(decided.decision?.outcome == .slowGain && decided.decision?.cause == .keepGoing)
        // The decision lands on the Monday after the Sunday nearest the deload's end, so the cut ends
        // that Sunday, not on the deload's last day, a Monday.
        #expect(decided.phases.first?.end == Self.deload(today).end.nearestSunday && decided.phases.dropFirst().first?.kind == .leanBulk)
        #expect(Self.milliseconds(decided.updatedAt) == Self.milliseconds(analysed.updatedAt) + 1, "stamped from the copy it was made from")
        // The second hears of the deload before it reads the first's save, as a device before the
        // two have synced, and works the decision out from its own copy of the plan: an older one
        // than the store's, so it leaves the store's alone.
        second.readShared()
        #expect(environment.store.get(PhasePlan.self, id: decided.id) == decided, "the record as the first saved it, updatedAt and all")
        second.reload()
        #expect(environment.store.get(PhasePlan.self, id: decided.id) == decided)

        let plans = environment.store.all(PhasePlan.self)
        #expect(plans.count == 1)
        #expect(plans.first?.id == decided.id && plans.first?.phases == decided.phases && plans.first?.decision == decided.decision)
        #expect(second.plan?.phases == decided.phases && second.plan?.decision == decided.decision)

        let revision = environment.store.revision(of: PhasePlan.self)
        let third = environment.model(on: today)
        first.reload()
        second.reload()
        #expect(environment.store.revision(of: PhasePlan.self) == revision, "applied once: reloading again saves nothing")
        #expect(third.plan?.phases == decided.phases)
    }

    /// Whole milliseconds, as the store keeps dates.
    static func milliseconds(_ date: Date) -> Double { (date.timeIntervalSince1970 * 1000).rounded() }

    @Test("Two devices that make the deload's decision from the same copy of the plan write the same record")
    func decisionOnTwoDevices() throws {
        let one = TestEnvironment()
        let first = try cutting(one, managed: true, answers: WeekAnswers(keepGoing: .no))
        let analysed = try #require(first.plan)
        // The second device has everything the first has, synced before the deload.
        let two = TestEnvironment()
        _ = try two.store.importBackup(one.store.exportBackup(app: .macroTrack, shared: one.shared), app: .macroTrack, shared: two.shared)
        let second = two.model()
        #expect(second.plan == analysed)

        try publishDeload(one, today: first.today)
        try publishDeload(two, today: first.today)
        first.reload()
        second.reload()
        let mine = try #require(one.store.get(PhasePlan.self, id: analysed.id))
        let theirs = try #require(two.store.get(PhasePlan.self, id: analysed.id))
        #expect(mine.decision?.cause == .keepGoing)
        #expect(mine == theirs, "equal in every field, updatedAt included, so syncing them changes nothing")
        #expect(Self.milliseconds(mine.updatedAt) == Self.milliseconds(analysed.updatedAt) + 1)
    }

    @Test("The week's answers given on one device survive the check-in another device made before the two synced")
    func answersOverAnotherDevicesCheckIn() throws {
        let one = TestEnvironment()
        let first = try cutting(one, managed: true, checkIns: [10])
        let answers = WeekAnswers(hunger: .aLot, tiredness: .fine, keepGoing: .no)
        first.answer(answers)
        // The second device has the plan and the check-in before, synced, and makes the week's
        // check-in for itself, not having heard of the first's.
        let two = TestEnvironment()
        let second = two.model()
        SampleData.seedIfEmpty(second)
        two.store.save(try #require(first.plan))
        two.store.save(one.store.all(CheckIn.self).filter { $0.day < first.today })
        second.reload()
        let id = CheckIn.id(for: first.today)
        let answered = try #require(one.store.get(CheckIn.self, id: id))
        let made = try #require(two.store.get(CheckIn.self, id: id))
        #expect(answered.answers == answers && made.answers == nil)

        // Then they sync, each record going to the other device, where the newer copy wins.
        one.store.save(made)
        two.store.save(answered)
        first.reload()
        second.reload()
        #expect(first.weekAnswers == answers, "the first device keeps its answers")
        #expect(second.weekAnswers == answers, "and the second takes them")
        #expect(one.store.get(CheckIn.self, id: id)?.answers == answers && two.store.get(CheckIn.self, id: id)?.answers == answers)
    }

    @Test("Keep cutting stands against a model that worked the decision out from an older copy")
    func keepCuttingOverAStaleModel() throws {
        let environment = TestEnvironment()
        let first = try cutting(environment, managed: true, on: Self.thursday)
        let second = environment.model(on: first.today)
        let today = first.today
        let falling = AppSummary(app: .liftTrack, stats: [StatReading(stat: .strength, score: 55, label: "Strength", trend: .regressing)])
        try publishDeload(environment, today: today, lift: falling)
        first.reload()
        let input = try #require(first.analysis?.managedInput)
        first.keepCutting()
        let kept = try #require(first.plan)
        #expect(kept.decision?.keptCutting == true)

        // The second hears of the deload with its copy from before the decision, and makes it again.
        second.readShared()
        second.reload()
        let stored = try #require(environment.store.get(PhasePlan.self, id: kept.id))
        #expect(stored == kept, "the person's choice stands")
        #expect(stored.decision?.keptCutting == true)
        // A block past the Sunday the decision ended the cut on (`thursday`).
        #expect(stored.phases.first?.end == Self.deload(today).end.nearestSunday.adding(days: ManagedPlan.blockWeeks(input) * 7))
        #expect(second.plan == kept)
    }

    /// The owner's December, as saved before phases ended on Sundays: a managed reverse diet from
    /// Tuesday, November 3 to Tuesday, December 15 (Stadig Lift's deload ran Wednesday to Tuesday), the
    /// cut from Wednesday the 16th, last Monday's check-in for the reverse diet, a steady 2,600 kcal
    /// at 84 kg since October and Saturday's 92 cm tape; the model held at `today`.
    func owners(_ environment: TestEnvironment, plan: PhasePlan, on today: Day) throws -> AppModel {
        let model = environment.model(on: today)
        environment.seedSteadyEater(since: Day(year: 2026, month: 10, day: 5), today: today)
        environment.store.save(plan)
        let lastWeek = Day(year: 2026, month: 12, day: 7)
        environment.store.save(
            CheckIn(
                id: CheckIn.id(for: lastWeek), day: lastWeek, expenditure: 2_600, kcal: 2_690, protein: 150, carbs: 340, fat: 80, status: .updated,
                reason: "Maintenance holding at about 2,600 kcal.", madeFor: plan.phases.first.map(PhaseStamp.init), updatedAt: lastWeek.date()))
        let deload = DayRange(Day(year: 2026, month: 12, day: 9), Day(year: 2026, month: 12, day: 15))
        let calendar = SystemCalendar(currentBlock: nil, deloads: [deload], checkIns: [], updated: lastWeek.date(), publishedBy: .liftTrack)
        try environment.shared.write(calendar, to: .calendar, by: .liftTrack)
        let tape = BodyMeasurements(day: Day(year: 2026, month: 12, day: 12), waistCm: 92)
        try environment.shared.write(AppSummary(app: .liftTrack, measurements: tape), to: .summary(.liftTrack), by: .liftTrack)
        model.reload()
        return model
    }

    @Test("The owner's Sunday: the plan goes onto the weeks, and Replan offers what's saved")
    func ownersSunday() throws {
        let sunday = Day(year: 2026, month: 12, day: 13)
        let monday = sunday.adding(days: 1)
        let begun = Day(year: 2026, month: 11, day: 3)
        let tuesday = Day(year: 2026, month: 12, day: 15)
        let reverse = PlannedPhase(
            id: PlannedPhase.stableID(start: begun), kind: .reverseDiet, ratePerWeek: ManagedPlan.reverseRate, weeks: 7, start: begun,
            endedEarly: tuesday)
        let cut = PlannedPhase(
            id: PlannedPhase.stableID(start: tuesday.adding(days: 1)), kind: .cut, ratePerWeek: -0.0075, weeks: 15, start: tuesday.adding(days: 1))
        let stored = PhasePlan(
            phases: [reverse, cut], headline: "", reasons: [], confidence: nil, arc: "", created: begun.date(), updatedAt: begun.date(),
            managed: true, goals: [.leaner])
        let environment = TestEnvironment()
        let model = try owners(environment, plan: stored, on: sunday)

        // The reverse diet ends today, on its nearest Sunday, and the cut starts Monday.
        let saved = try #require(environment.store.get(PhasePlan.self, id: stored.id))
        #expect(saved.phase(on: sunday)?.kind == .reverseDiet && saved.phase(on: sunday)?.end == sunday)
        #expect(saved.phase(on: monday)?.kind == .cut && saved.phase(on: monday)?.start == monday)
        #expect(model.plan == saved && environment.store.all(PhasePlan.self).count == 1)
        // Sunday's check-in is Monday's, for the cut, and Plan shows that week from today.
        let week = try #require(model.checkIns.last)
        #expect(week.day == monday && week.madeFor == PhaseStamp(PlannedPhase(kind: .cut, weeks: 1, start: monday)))
        let next = try #require(model.analysis?.nextWeek)
        #expect(next.day == monday && next.phase?.kind == .cut && next.phase?.start == monday)
        #expect(next.targets.mode == .dietBreak, "Monday is the deload's last day but one, at maintenance")

        // Once on the weeks there's nothing to move: loading again saves nothing.
        let revisions = (plans: environment.store.revision(of: PhasePlan.self), checkIns: environment.store.revision(of: CheckIn.self))
        model.reload()
        #expect(environment.store.revision(of: PhasePlan.self) == revisions.plans)
        #expect(environment.store.revision(of: CheckIn.self) == revisions.checkIns)

        // Another device with the same records moves the plan the same way, to the same record.
        let other = TestEnvironment()
        _ = try owners(other, plan: stored, on: sunday)
        #expect(other.store.get(PhasePlan.self, id: stored.id) == saved, "equal in every field, updatedAt included")
        #expect(other.store.get(CheckIn.self, id: week.id) == week)

        // Replan offers the plan as it's saved, and Use this plan saves what it showed.
        model.showReplan = true
        let offer = try #require(model.replanPlan)
        #expect(offer.phase(on: sunday)?.end == sunday && offer.phase(on: monday)?.kind == .cut && offer.phase(on: monday)?.start == monday)
        model.start(offer)
        let started = try #require(environment.store.all(PhasePlan.self).first)
        #expect(environment.store.all(PhasePlan.self).count == 1)
        #expect(started.phases.map(\.range) == offer.phases.map(\.range) && model.plan?.phases.map(\.range) == offer.phases.map(\.range))
        #expect(model.analysis?.nextWeek?.day == monday && model.analysis?.nextWeek?.phase?.start == monday)
        #expect(model.settings.checkInPutAway == monday && model.analysis?.weekCheckIn == nil, "choosing the plan saw to next week's check-in")
    }

    @Test("Replan shows the plan from today and saves nothing until Use this plan")
    func replan() throws {
        let environment = TestEnvironment()
        let model = try cutting(environment, managed: false)
        let mine = try #require(model.plan)
        let revisions = (plans: environment.store.revision(of: PhasePlan.self), checkIns: environment.store.revision(of: CheckIn.self))
        #expect(model.replanPlan == nil, "worked out when Replan opens")

        model.showReplan = true
        let replan = try #require(model.replanPlan)
        #expect(replan.isManaged, "Leaner is among the goals: Replan makes it a plan Stadig Macro runs")
        #expect(replan.inForce(on: model.today) && replan.phases.allSatisfy { $0.end >= model.today })
        #expect(replan.phase(on: model.today)?.kind == .cut && replan.phases.first?.start == mine.phases.first?.start, "the cut carries on")
        model.reload()
        #expect(model.replanPlan == replan, "held while Replan is open, so Use this plan saves the plan shown")
        #expect(environment.store.revision(of: PhasePlan.self) == revisions.plans)
        #expect(environment.store.revision(of: CheckIn.self) == revisions.checkIns)
        #expect(model.plan == mine && environment.model().plan == mine, "nothing saved yet")

        model.showReplan = false
        #expect(model.replanPlan == nil && model.plan == mine, "closed without using it: nothing kept")

        model.showReplan = true
        let shown = try #require(model.replanPlan)
        model.start(shown)
        let started = try #require(model.plan)
        #expect(started.id == shown.id && started.isManaged && environment.store.all(PhasePlan.self).count == 1)
        #expect(!model.showReplan && model.replanPlan == nil, "using it closes Replan")
        #expect(environment.model().plan?.id == shown.id)
    }

    /// The week's check-in, made today with Stadig Lift's tape on it, and answers to save on it.
    func weekToday(_ environment: TestEnvironment) throws -> (model: AppModel, week: CheckIn, answers: WeekAnswers) {
        let tape = BodyMeasurements(day: Day.today.adding(days: -2), waistCm: 90)
        try environment.shared.write(AppSummary(app: .liftTrack, measurements: tape), to: .summary(.liftTrack), by: .liftTrack)
        let model = try cutting(environment, managed: false, checkIns: [10])
        let week = try #require(model.checkIns.last)
        #expect(week.day == model.today && week.waist == TapeReading(cm: 90, day: tape.day), "the week's check-in keeps Stadig Lift's tape")
        return (model, week, WeekAnswers(hunger: .aLot, tiredness: .tired, keepGoing: .notSure))
    }

    @Test("Starting a plan today keeps today's answers and tape")
    func startKeepsAnswers() throws {
        let environment = TestEnvironment()
        let (model, week, answers) = try weekToday(environment)
        model.answer(answers)

        model.showReplan = true
        model.start(try #require(model.replanPlan))
        let todays = environment.store.all(CheckIn.self).filter { $0.day == model.today }
        #expect(todays.count == 1 && todays.first?.reason.hasPrefix("Starting") == true, "the new plan's first targets in the week's place")
        #expect(todays.first?.answers == answers && todays.first?.waist == week.waist)
        let again = environment.model()
        #expect(again.weekAnswers == answers && again.checkIns.last?.waist == week.waist)
    }

    @Test("Setting your own targets today keeps today's answers and tape")
    func ownTargetsKeepAnswers() throws {
        let environment = TestEnvironment()
        let (model, week, answers) = try weekToday(environment)
        model.answer(answers)

        model.setOwnTargets(MacroTargets(kcal: 2_000, protein: 180, carbs: 190, fat: 65))
        let todays = environment.store.all(CheckIn.self).filter { $0.day == model.today }
        #expect(todays.count == 1 && todays.first?.isOwn == true, "the person's numbers in the week's place")
        #expect(todays.first?.answers == answers && todays.first?.waist == week.waist)
        let again = environment.model()
        #expect(again.weekAnswers == answers && again.checkIns.last?.waist == week.waist)
    }

    @Test("Going back to the plan's targets today keeps today's answers and tape")
    func planTargetsKeepAnswers() throws {
        let environment = TestEnvironment()
        let (model, week, answers) = try weekToday(environment)
        model.setOwnTargets(MacroTargets(kcal: 2_000, protein: 180, carbs: 190, fat: 65))
        model.answer(answers)

        model.useThePlansTargets()
        let todays = environment.store.all(CheckIn.self).filter { $0.day == model.today }
        #expect(todays.count == 1 && todays.first?.isOwn == false, "the plan's numbers in the week's place")
        #expect(todays.first?.answers == answers && todays.first?.waist == week.waist)
        let again = environment.model()
        #expect(again.weekAnswers == answers && again.checkIns.last?.waist == week.waist)
    }

    @Test("Keep cutting saves the longer cut")
    func keepCutting() throws {
        let environment = TestEnvironment()
        let model = try cutting(environment, managed: true, on: Self.thursday)
        let today = model.today
        let falling = AppSummary(app: .liftTrack, stats: [StatReading(stat: .strength, score: 55, label: "Strength", trend: .regressing)])
        try publishDeload(environment, today: today, lift: falling)
        model.reload()
        let decided = try #require(model.plan)
        let week = Self.deload(today)
        // The deload ends on a Monday: the cut ends the Sunday before, where the decision lands (`thursday`).
        let sunday = week.end.nearestSunday
        #expect(decided.decision?.cause == .strength && decided.decision?.offersKeepCutting == true)
        #expect(decided.phases.first?.end == sunday, "the data ended the cut at the deload")
        let input = try #require(model.analysis?.managedInput)

        model.keepCutting()
        let kept = try #require(model.plan)
        #expect(kept.id == decided.id && kept.decision?.keptCutting == true && kept.decision?.outcome == .carryOn)
        #expect(kept.phases.first?.kind == .cut && kept.phases.first?.end == sunday.adding(days: ManagedPlan.blockWeeks(input) * 7))
        #expect(model.analysis?.decision?.offersKeepCutting == false)
        #expect(environment.model(on: today).plan?.phases == kept.phases, "saved, and the next analysis leaves it be")
    }

    @Test("Changing the goal at the finish line writes the shared profile and opens Replan")
    func changeGoal() throws {
        let environment = TestEnvironment()
        let model = try atTheFinish(environment)
        #expect(model.analysis?.decision?.outcome == .finish)
        #expect(!model.showReplan)

        model.changeGoalAfterFinish()
        #expect(environment.shared.read(.profile)?.goals == [.biggerAndStronger], "Bigger and stronger in place of Leaner, for Stadig Lift too")
        #expect(model.profile?.goals == [.biggerAndStronger] && model.showReplan)
        #expect(model.analysis?.decision == nil && model.analysis?.goalsChange != nil)
        let replan = try #require(model.replanPlan)
        #expect(!replan.isManaged && replan.goals == [.biggerAndStronger])
    }

    @Test("With the analysis off the main thread, Replan after the goal change offers the plan for the new goals")
    func changeGoalInTheBackground() async throws {
        let environment = TestEnvironment()
        let model = try atTheFinish(environment)
        model.backgroundAnalysis = true

        model.changeGoalAfterFinish()
        #expect(model.showReplan)
        #expect(model.replanPlan?.goals.map { $0 == [.biggerAndStronger] } ?? true, "never the plan made for Leaner")
        await model.analysisFinished(within: .seconds(30))
        let replan = try #require(model.replanPlan)
        #expect(!replan.isManaged && replan.goals == [.biggerAndStronger])
    }

    @Test("With the analysis off the main thread, a plan started over a finished one ends Plan finished at once")
    func startOverAFinishedPlanInTheBackground() async throws {
        let model = TestEnvironment().model()
        SampleData.seedIfEmpty(model)
        // Over, and made for Leaner alone: the sample person's goals are Bigger and stronger and Leaner.
        model.start(
            PhasePlan(
                phases: [PlannedPhase(kind: .maintenance, weeks: 2, start: model.today.adding(days: -30))], headline: "Done", reasons: [],
                confidence: nil, arc: "", goals: [.leaner]))
        let next = try #require(model.nextPlan)
        #expect(model.analysis?.goalsChange != nil && model.planGoalsChange == nil, "Plan finished offers the plan for the goals as they are")
        model.backgroundAnalysis = true

        model.start(next)
        #expect(model.analysis?.goalsChange?.planned == [.leaner], "the new plan's analysis hasn't landed")
        #expect(model.plan?.id == next.id)
        #expect(model.nextPlan == nil, "Plan finished is gone, and its Start with it")
        #expect(model.recommendation == nil)
        #expect(model.planGoalsChange == nil, "nor does the finished plan's goals change take its place")

        await model.analysisFinished(within: .seconds(30))
        #expect(model.plan?.id == next.id)
        #expect(model.nextPlan == nil && model.recommendation == nil && model.planGoalsChange == nil)
    }

    @Test("With the analysis off the main thread, the recommendation goes as soon as it's started")
    func startTheRecommendationInTheBackground() async throws {
        let model = TestEnvironment().model()
        SampleData.seedIfEmpty(model)
        let recommended = try #require(model.recommendation)
        model.backgroundAnalysis = true

        model.start(recommended)
        #expect(model.plan?.id == recommended.id && model.recommendation == nil)
        await model.analysisFinished(within: .seconds(30))
        #expect(model.recommendation == nil && model.nextPlan == nil)
    }

    @Test("Not now on the finish line's offer keeps Plan's explanation for the week")
    func declineFinish() throws {
        let environment = TestEnvironment()
        let model = try atTheFinish(environment)
        #expect(model.analysis?.decision?.outcome == .finish && model.planDecision?.outcome == .finish)

        model.declineFinishOffer()
        #expect(model.analysis?.decision == nil, "Up next stops offering it")
        #expect(model.planDecision?.outcome == .finish && model.planDecision?.offerDeclined == true)
        #expect(model.profile?.goals.contains(.leaner) == true && model.plan?.phases.last?.kind == .maintenance)
        let again = environment.model()
        #expect(again.planDecision?.offerDeclined == true && again.analysis?.decision == nil)
    }

    @Test("A mini-cut until the trip ends the day before it")
    func miniCutUntilTrip() throws {
        let environment = TestEnvironment()
        let model = environment.model()
        SampleData.seedIfEmpty(model)
        let today = model.today
        let trip = LifeModePeriod(kind: .vacation, start: today.adding(days: 20), end: today.adding(days: 27), createdBy: .macroTrack)
        #expect(model.save(lifeMode: trip))
        let range = try #require(model.miniCutTrip)
        #expect(range == DayRange(today, today.adding(days: 19)))

        model.startMiniCut(range)
        let plan = try #require(model.plan)
        #expect(plan.phases.map(\.kind) == [.miniCut])
        #expect(plan.phases.first?.start == today && plan.phases.first?.end == trip.start.adding(days: -1))
        #expect(plan.managed == nil && plan.goals == model.profile?.goals, "the person's own choice, made for their goals")
        #expect(model.analysis?.phase?.kind == .miniCut)
    }

    @Test("Plan's phase card shows the pace the calories deliver, and how far the finish line is, or asks for a tape")
    func phaseCardInACut() throws {
        let environment = TestEnvironment()
        // 89 cm two days ago, 6 cm over the default line at 180 cm (83 cm).
        let tape = BodyMeasurements(day: Day.today.adding(days: -2), waistCm: 89)
        try environment.shared.write(AppSummary(app: .liftTrack, measurements: tape), to: .summary(.liftTrack), by: .liftTrack)
        let model = try cutting(environment, managed: true)
        let delivered = try #require(model.analysis?.deliveredRate)
        #expect(delivered < 0)
        #expect(model.phaseFacts?.pace == (delivered / 0.0005).rounded() * 0.0005, "what the calories deliver, to 0.05%")
        #expect(model.finishLineProgress == "6 cm to your finish line")

        let old = BodyMeasurements(day: Day.today.adding(days: -60), waistCm: 89)
        try environment.shared.write(AppSummary(app: .liftTrack, measurements: old), to: .summary(.liftTrack), by: .liftTrack)
        model.readShared()
        #expect(model.finishLineProgress == "Your last waist measurement is over 8 weeks old. Take a new one in Stadig Lift.")

        // Without Leaner among the goals there's no finish line to speak of.
        var profile = try #require(model.profile)
        profile.goals = [.stronger]
        model.save(profile: profile)
        #expect(model.finishLineProgress == nil)
    }

    @Test("The phase card's pace reads 0% a week, unsigned, when resting burn holds a cut's calories at maintenance")
    func paceAtZero() {
        #expect(PhaseCard.rate(0) == "0% a week")
        #expect(PhaseCard.rate(-0.0) == "0% a week")
        #expect(PhaseCard.rate(-0.0075) == "−0.75% a week")
        #expect(PhaseCard.rate(0.0025) == "+0.25% a week")
    }

    @Test("A finish line set in inches comes back in inches")
    func finishLineUnits() throws {
        let environment = TestEnvironment()
        let model = environment.model()
        SampleData.seedIfEmpty(model)
        var profile = try #require(model.profile)
        profile.units = UnitPreference(weight: .lb, length: .inch)
        model.save(profile: profile)

        // As the finish line sheet saves what's typed.
        model.setFinishLine(cm: FinishWaist.centimetres(32.75, in: .inch))
        #expect(model.settings.finishWaistCm == 32.75 * 2.54)
        #expect(model.leanerFinishWaist == FinishWaist(value: 32.75, unit: .inch, isDefault: false))
        #expect(environment.model().leanerFinishWaist == FinishWaist(value: 32.75, unit: .inch, isDefault: false))

        model.setFinishLine(cm: nil)
        // 0.46 of 180 cm is 83 cm to the half centimetre: 32.68 inches, shown to the quarter.
        #expect(model.settings.finishWaistCm == nil)
        #expect(model.leanerFinishWaist == FinishWaist(value: 32.75, unit: .inch, isDefault: true))
    }

    // MARK: Today

    /// Whether Up next has the week's check-in, which carries its questions while a cut asks them.
    static func hasCheckIn(_ rows: [UpNext.Item]) -> Bool {
        rows.contains { if case .checkIn = $0 { true } else { false } }
    }

    @Test("On a deload Up next says what follows it, offers Keep cutting over the data's call, and keeps the week's questions")
    func decisionOnToday() throws {
        let environment = TestEnvironment()
        // The week's check-in is due today, so it asks how the week felt.
        let model = try cutting(environment, managed: true, checkIns: [10])
        let falling = AppSummary(app: .liftTrack, stats: [StatReading(stat: .strength, score: 55, label: "Strength", trend: .regressing)])
        try publishDeload(environment, today: model.today, lift: falling)
        // Yesterday empty, so Catch up waits too, above the check-in's usual place.
        for entry in model.entries(on: model.today.adding(days: -1)) { environment.store.delete(FoodEntry.self, id: entry.id) }
        model.reload()
        #expect(model.analysis?.actions.contains { $0.kind == .logYesterday } == true)
        let noon = model.today.at(hour: 12, minute: 0)
        let decision = try #require(model.analysis?.decision)
        #expect(DecisionOffer(decision) == .keepCutting)
        #expect(decision.title == "After this deload" && decision.detail.hasSuffix("Your strength in Stadig Lift is falling."))
        let week = try #require(model.answerableCheckIn)
        #expect(week.day == model.today, "the week's check-in, made today, is the one answered")
        let rows = model.upNext(now: noon)
        #expect(rows.contains(.decision(decision)))
        #expect(Self.hasCheckIn(rows), "the questions stay on Today beside the decision, over Catch up")

        model.keepCutting()
        #expect(model.analysis?.decision.map(DecisionOffer.init) == .seePlan, "kept: the row shows the plan")

        model.answer(WeekAnswers(hunger: .some, tiredness: .fine, keepGoing: .yes))
        #expect(!Self.hasCheckIn(model.upNext(now: noon)), "all three answered: put away")
        #expect(model.answerableCheckIn?.id == week.id, "still open to change under Plan's check-ins until the next is due")
    }

    @Test("At the finish line Up next offers Change goal, until Not now")
    func finishOnToday() throws {
        let environment = TestEnvironment()
        let model = try atTheFinish(environment)
        let noon = model.today.at(hour: 12, minute: 0)
        let decision = try #require(model.analysis?.decision)
        #expect(DecisionOffer(decision) == .changeGoal)
        #expect(decision.detail.hasSuffix("You've reached your finish line."))
        #expect(model.upNext(now: noon).contains(.decision(decision)))

        model.declineFinishOffer()
        #expect(!model.upNext(now: noon).contains { if case .decision = $0 { true } else { false } })
        // Declined, Plan's copy only shows the weeks ahead.
        #expect(model.planDecision.map(DecisionOffer.init) == .seePlan)
    }

    @Test("Goals changed since the plan was made: Up next says so")
    func goalsChangedOnToday() throws {
        let environment = TestEnvironment()
        let model = try cutting(environment, managed: false)
        var profile = try #require(model.profile)
        profile.goals = [.stronger]
        model.save(profile: profile)
        let change = try #require(model.analysis?.goalsChange)
        #expect(model.upNext(now: model.today.at(hour: 12, minute: 0)).contains(.goalsChanged(change)))
    }

    @Test("The questions are asked on the latest check-in, a week's own or one carrying its answers, while a cut is in force")
    func answerableCheckIn() throws {
        let environment = TestEnvironment()
        let model = try cutting(environment, managed: false, checkIns: [12, 2])
        let latest = try #require(model.checkIns.last)
        #expect(latest.day == model.today.adding(days: -2) && model.answerableCheckIn?.id == latest.id)

        // New targets today, midweek: asked there only when they carry the week's answers.
        let plan = try #require(model.plan)
        var midweek = CheckIns.start(
            plan, today: model.today, maintenance: latest.expenditure, weightKg: 84, referenceKg: 80,
            restingKcal: try #require(model.analysis?.restingKcal))
        environment.store.save(midweek)
        model.reload()
        #expect(model.checkIns.last?.id == midweek.id && model.answerableCheckIn == nil)
        midweek.answers = WeekAnswers(hunger: .some)
        midweek.updatedAt = midweek.updatedAt.addingTimeInterval(1)
        environment.store.save(midweek)
        model.reload()
        #expect(model.answerableCheckIn?.id == midweek.id)

        // A cut started today: no week behind it to ask about.
        let started = try cutting(TestEnvironment(), managed: false, begun: 0, checkIns: [0])
        #expect(started.analysis?.asksHowItFelt == true && started.answerableCheckIn == nil)

        model.start(
            PhasePlan(
                phases: [PlannedPhase(kind: .leanBulk, weeks: 8, start: model.today)], headline: "Bulk", reasons: [], confidence: nil, arc: ""))
        #expect(model.analysis?.asksHowItFelt == false && model.answerableCheckIn == nil)
    }

    @Test("Each chip says its question, and a tap on the chosen answer takes it back")
    func questionChips() {
        let answers = WeekAnswers(hunger: .aLot, keepGoing: .yes)
        let questions = WeekQuestion.all(answers)
        #expect(questions.map(\.id) == ["hunger", "tiredness", "keepGoing"])
        #expect(questions.map(\.text) == [WeekAnswers.hungerQuestion, WeekAnswers.tirednessQuestion, WeekAnswers.keepGoingQuestion])
        let hunger = questions[0]
        #expect(hunger.choices.map(\.id) == Hunger.allCases.map(\.rawValue) && hunger.choices.map(\.label) == Hunger.allCases.map(\.label))
        #expect("\(hunger.spoken): \(hunger.choices[2].label)" == "How hungry: A lot")
        #expect(hunger.choices.map(\.isOn) == [false, false, true, false])
        #expect(hunger.choices[2].tapped == WeekAnswers(keepGoing: .yes), "the chosen one, tapped again: no answer")
        #expect(hunger.choices[0].tapped == WeekAnswers(hunger: .notReally, keepGoing: .yes), "another: that one, the rest kept")
        #expect(questions[1].choices[3].tapped == WeekAnswers(hunger: .aLot, tiredness: .wipedOut, keepGoing: .yes))

        #expect(WeekQuestion.said(answers) == "Hunger: A lot · Keep going: Yes")
        #expect(WeekQuestion.said(WeekAnswers()) == nil && WeekQuestion.said(nil) == nil)
    }

    @Test("Today's line names a managed mini-cut's last week at maintenance, not a diet break")
    func miniCutsLastWeek() throws {
        let environment = TestEnvironment()
        let model = environment.model()
        SampleData.seedIfEmpty(model)
        // Four weeks to this week's Sunday: on the weeks, as a mini-cut is made now, so the plan isn't
        // moved onto them on load (`PhasePlan.onWeeks`), and today is in its last week whatever the day.
        let start = model.today.endOfWeek.adding(days: -27)
        let mini = PlannedPhase(id: PlannedPhase.stableID(start: start), kind: .miniCut, ratePerWeek: -0.015, weeks: 4, start: start)
        model.start(
            PhasePlan(phases: [mini], headline: "Mini-cut", reasons: [], confidence: nil, arc: "", managed: true, goals: model.profile?.goals))
        #expect(model.analysis?.targets.mode == .dietBreak)
        #expect(model.todayEyebrow.hasSuffix(" · Mini-cut, maintenance week"))

        // Chosen by hand, it cuts to its last day.
        model.start(PhasePlan(phases: [mini], headline: "Mini-cut", reasons: [], confidence: nil, arc: "", goals: model.profile?.goals))
        #expect(model.todayEyebrow.hasSuffix(" · Mini-cut, week 4 of 4"))
    }
}
