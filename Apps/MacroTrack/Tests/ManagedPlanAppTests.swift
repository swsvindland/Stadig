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

    /// The sample person (Bigger and stronger and Leaner, 180 cm, about 84 kg) in a cut begun `begun`
    /// days ago, Stadig Macro's to run or their own, with a check-in on each of `checkIns` days back,
    /// the latest carrying `answers` and `waist`. With the latest three days back none is due today;
    /// ten days back, one is due and applies itself. 20 days in, without Stadig Lift, the cut's own
    /// decision week (the last of its first five) is a week off.
    func cutting(
        _ environment: TestEnvironment, managed: Bool, begun: Int = 20, checkIns: [Int] = [3], answers: WeekAnswers? = nil,
        waist: TapeReading? = nil
    ) throws -> AppModel {
        let model = environment.model()
        SampleData.seedIfEmpty(model)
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
        let first = try cutting(environment, managed: true, answers: WeekAnswers(keepGoing: .no))
        let today = first.today
        let analysed = try #require(first.plan)
        #expect(analysed.decision == nil, "no decision before the deload")
        let second = environment.model()

        try publishDeload(environment, today: today)
        first.reload()
        let decided = try #require(first.plan)
        #expect(decided.decision?.deload == Self.deload(today))
        #expect(decided.decision?.outcome == .slowGain && decided.decision?.cause == .keepGoing)
        #expect(decided.phases.first?.end == Self.deload(today).end && decided.phases.dropFirst().first?.kind == .leanBulk)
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
        let third = environment.model()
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

    @Test("Keep cutting stands against a model that worked the decision out from an older copy")
    func keepCuttingOverAStaleModel() throws {
        let environment = TestEnvironment()
        let first = try cutting(environment, managed: true)
        let second = environment.model()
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
        #expect(stored.phases.first?.end == Self.deload(today).end.adding(days: ManagedPlan.blockWeeks(input) * 7))
        #expect(second.plan == kept)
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
        let model = try cutting(environment, managed: true)
        let today = model.today
        let falling = AppSummary(app: .liftTrack, stats: [StatReading(stat: .strength, score: 55, label: "Strength", trend: .regressing)])
        try publishDeload(environment, today: today, lift: falling)
        model.reload()
        let decided = try #require(model.plan)
        let week = Self.deload(today)
        #expect(decided.decision?.cause == .strength && decided.decision?.offersKeepCutting == true)
        #expect(decided.phases.first?.end == week.end, "the data ended the cut at the deload")
        let input = try #require(model.analysis?.managedInput)

        model.keepCutting()
        let kept = try #require(model.plan)
        #expect(kept.id == decided.id && kept.decision?.keptCutting == true && kept.decision?.outcome == .carryOn)
        #expect(kept.phases.first?.kind == .cut && kept.phases.first?.end == week.end.adding(days: ManagedPlan.blockWeeks(input) * 7))
        #expect(model.analysis?.decision?.offersKeepCutting == false)
        #expect(environment.model().plan?.phases == kept.phases, "saved, and the next analysis leaves it be")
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
        #expect(model.finishWaist == FinishWaist(value: 32.75, unit: .inch, isDefault: false))
        #expect(environment.model().finishWaist == FinishWaist(value: 32.75, unit: .inch, isDefault: false))

        model.setFinishLine(cm: nil)
        // 0.46 of 180 cm is 83 cm to the half centimetre: 32.68 inches, shown to the quarter.
        #expect(model.settings.finishWaistCm == nil)
        #expect(model.finishWaist == FinishWaist(value: 32.75, unit: .inch, isDefault: true))
    }
}
