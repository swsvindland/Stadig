import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// A person Stadig Macro runs a managed fat-loss plan for, from the Monday they start it. Closed
/// loop: each day they eat the day's target, give or take, and weigh in; every other Monday they
/// tape their waist; while a cut is on they answer the week's questions; and their maintenance
/// sinks a little for each week they eat under it. A stand-in for Stadig Lift starts each training
/// block fitted to the phases Stadig Macro last published and publishes the block's deload. The
/// analysis runs on Mondays and through each deload, and is applied as Stadig Macro's app does.
/// Deterministic for a seed.
struct ManagedRun {
    /// A Monday.
    static let start = Day(year: 2026, month: 1, day: 5)
    static let weeks = 30
    static var lastDay: Day { start.adding(days: weeks * 7 - 1) }

    struct Outcome {
        /// The plan as it stands at the end: the phases that ran and the ones still planned.
        var plan: PhasePlan?
        /// The phase in force each day, as the plan stood that day.
        var inForce: [Day: PlannedPhase] = [:]
        /// Stadig Lift's blocks, as it planned them.
        var blocks: [TrainingBlock] = []
        /// Each decision as the plan first had it, and again whenever it changed.
        var decisions: [PlanDecision] = []
        /// The first day the analysis found the finish line reached, on two tapes.
        var reached: Day?
        /// The first day a decision to finish was made.
        var finished: Day?
        /// Every id the plan had after an analysis: one, since decisions change a plan rather than replace it.
        var planIDs: Set<UUID> = []
    }

    private let person = profile(goals: [.leaner])
    private var rng: SplitMix
    private var kg = 90.0
    private var maintenance = 2_700.0
    private var eatenThisWeek = 0.0
    /// What Today says to eat, as of the last analysis.
    private var target: Double?

    // Stadig Macro's records.
    private var entries: [FoodEntry] = []
    private var statuses: [DayStatus] = []
    private var weighIns: [WeighIn] = []
    private var checkIns: [Day: CheckIn] = [:]
    private var plan: PhasePlan?
    /// The phases Stadig Macro last published for Stadig Lift.
    private var published: [NutritionPhase] = []

    // Stadig Lift's.
    private var tape: BodyMeasurements?
    private var outcome = Outcome()

    init(seed: UInt64) { rng = SplitMix(seed: seed) }

    mutating func run() -> Outcome {
        for index in 0..<Self.weeks * 7 {
            let day = Self.start.adding(days: index)
            weighIn(on: day)
            if index % 14 == 0 { measureWaist(on: day) }
            if plan == nil { startPlan(on: day) }
            if outcome.blocks.last.map({ $0.end < day }) ?? true { startBlock(on: day) }
            if day.weekday == .monday || calendar?.isDeload(day) == true { checkIn(on: day, week: index / 7 + 1) }
            eat(on: day)
            outcome.inForce[day] = plan?.phases.first { $0.range.contains(day) }
        }
        outcome.plan = plan
        return outcome
    }

    /// Some hunger at first and "A lot" from week 6 on, never more tired than fine, and "Yes" to
    /// keeping going but for a "No" in week 9.
    static func answers(week: Int) -> WeekAnswers {
        WeekAnswers(hunger: week >= 6 ? .aLot : .some, tiredness: .fine, keepGoing: week == 9 ? .no : .yes)
    }

    // MARK: The person

    mutating func weighIn(on day: Day) {
        weighIns.append(WeighIn(date: day.date().addingTimeInterval(7 * 3600), kg: kg + rng.normal() * 0.5))
    }

    /// The tape in Stadig Lift: a centimetre of waist for each kilogram lost.
    mutating func measureWaist(on day: Day) {
        tape = BodyMeasurements(day: day, waistCm: 92 - (90 - kg) * 1.0)
    }

    /// The day's target, give or take, logged in full.
    mutating func eat(on day: Day) {
        let eaten = (target ?? maintenance) + rng.normal() * 150
        let noon = day.date().addingTimeInterval(12 * 3600)
        entries.append(
            FoodEntry(
                date: noon, name: "The day's food", amountLabel: "1",
                nutrients: Nutrients(kcal: eaten, protein: 180, carbs: eaten * 0.1, fat: eaten * 0.03), source: .search, updatedAt: noon))
        statuses.append(DayStatus(day: day, state: .complete))
        kg += (eaten - maintenance) / Energy.kcalPerKg
        eatenThisWeek += eaten
        if day.weekday == .sunday {
            if eatenThisWeek / 7 < maintenance { maintenance -= 10 }
            eatenThisWeek = 0
        }
    }

    // MARK: Stadig Macro, as the app runs it

    func state(on day: Day) -> MacroState {
        MacroState(
            profile: person, settings: MacroSettings(assessmentStart: Self.start), entries: entries, weighIns: weighIns, dayStatus: statuses,
            plan: plan, calendar: calendar, lift: AppSummary(app: .liftTrack, measurements: tape),
            checkIns: checkIns.values.sorted { $0.day < $1.day }, today: day,
            now: day.date().addingTimeInterval(9 * 3600))
    }

    /// The recommendation, started as the app's `start(_:)` does: the plan saved with first targets
    /// straight from the maintenance estimate.
    mutating func startPlan(on day: Day) {
        let found = MacroAnalyst.analyse(state(on: day))
        guard let input = found.managedInput else {
            Issue.record("No managed input on \(day.iso)")
            return
        }
        let recommended = ManagedPlan.recommend(input)
        plan = recommended
        checkIns[day] = CheckIns.start(
            recommended, today: day, maintenance: found.maintenance.kcal, weightKg: found.trend.latest?.trend ?? input.planner.weightKg,
            referenceKg: found.referenceKg, restingKcal: found.restingKcal)
        analyse(on: day)
    }

    /// Monday's check-in, or a day of a deload: the analysis applied, and on a Monday with a cut on,
    /// the week's questions answered and applied in turn.
    mutating func checkIn(on day: Day, week: Int) {
        var found = analyse(on: day)
        if day.weekday == .monday, found.asksHowItFelt {
            answer(Self.answers(week: week), on: day)
            found = analyse(on: day)
        }
        if outcome.reached == nil, let input = found.managedInput, FinishLine.reached(input) { outcome.reached = day }
    }

    /// As the app shows an analysis: the week's due check-in saved as the day's, the managed plan's
    /// change saved under its id, and worked out again until there's nothing more to save. Then
    /// the summary Stadig Lift reads is published, and Today's target is what's eaten.
    @discardableResult
    mutating func analyse(on day: Day) -> MacroAnalysis {
        var found = MacroAnalyst.analyse(state(on: day))
        var saves = 0
        while found.dueCheckIn != nil || found.managedUpdate != nil {
            saves += 1
            guard saves <= 3 else {
                Issue.record("The analysis on \(day.iso) kept finding more to save")
                break
            }
            // By the day it's dated, as the app saves it by its id: Sunday's is Monday's.
            if let due = found.dueCheckIn { checkIns[due.day] = due }
            if let update = found.managedUpdate { plan = update }
            found = MacroAnalyst.analyse(state(on: day))
        }
        if let plan { outcome.planIDs.insert(plan.id) }
        if let decision = plan?.decision, decision != outcome.decisions.last {
            outcome.decisions.append(decision)
            if decision.outcome == .finish, outcome.finished == nil { outcome.finished = day }
        }
        let summary = MacroAnalyst.nutritionSummary(state(on: day), found)
        published = [summary.phase].compactMap { $0 } + (summary.upcoming ?? [])
        target = found.targets.kcal ?? target
        return found
    }

    /// The answers saved on the latest check-in on or before today, as the app's `answer` does.
    mutating func answer(_ answers: WeekAnswers, on day: Day) {
        guard var latest = checkIns.values.filter({ $0.day <= day }).max(by: { $0.day < $1.day }) else { return }
        latest.answers = answers
        latest.updatedAt = latest.updatedAt.addingTimeInterval(1)
        checkIns[latest.day] = latest
    }

    // MARK: Stadig Lift

    /// The next block, from `day`: fitted to the phases Stadig Macro last published, or Stadig
    /// Lift's own 5 loading weeks when they don't fit one.
    mutating func startBlock(on day: Day) {
        let fit = BlockScheduler.fit(start: day, phases: published, experience: person.experience)
        outcome.blocks.append(TrainingBlock(kind: .standard, start: day, loadingWeeks: fit?.loadingWeeks ?? BlockScheduler.defaultLoadingWeeks))
    }

    /// The current block's deload, as Stadig Lift publishes it.
    var calendar: SystemCalendar? {
        outcome.blocks.last.map { block in
            SystemCalendar(
                currentBlock: block.range, deloads: block.deloadRange.map { [$0] } ?? [], checkIns: [], updated: block.start.date(),
                publishedBy: .liftTrack)
        }
    }
}

/// A stretch of days in one kind of phase: consecutive phases of a kind count once.
struct PhaseStretch: Equatable {
    var kind: PhaseKind
    var range: DayRange

    static func merged(_ phases: [PlannedPhase]) -> [PhaseStretch] {
        var stretches: [PhaseStretch] = []
        for phase in phases.sorted(by: { $0.start < $1.start }) {
            if let last = stretches.last, last.kind == phase.kind {
                stretches[stretches.count - 1].range.end = max(last.range.end, phase.end)
            } else {
                stretches.append(PhaseStretch(kind: phase.kind, range: phase.range))
            }
        }
        return stretches
    }
}

@Suite("A managed run, simulated")
struct ManagedRunTests {
    @Test(
        "Thirty weeks of a managed run: cut, slow gain, cut, then maintenance at the finish line",
        arguments: [1, 7, 42] as [UInt64])
    func thirtyWeeks(seed: UInt64) throws {
        var run = ManagedRun(seed: seed)
        let outcome = run.run()
        let plan = try #require(outcome.plan)
        let said = "seed \(seed): \(plan.phases.map { "\($0.start.iso) \($0.summary)" })"

        let stretches = PhaseStretch.merged(plan.phases)
        let kinds = stretches.map(\.kind)
        #expect(kinds == [.cut, .leanBulk, .cut, .maintenance] || kinds == [.cut, .leanBulk, .miniCut, .maintenance], "\(said)")

        // The phase in force changes only the day after one of Stadig Lift's deloads, but where a
        // mini-cut too short to shape a block ends inside it.
        let deloadEnds = Set(outcome.blocks.compactMap { $0.deloadRange?.end })
        for day in DayRange(ManagedRun.start.adding(days: 1), ManagedRun.lastDay).days {
            guard let before = outcome.inForce[day.adding(days: -1)], let now = outcome.inForce[day], now.id != before.id,
                before.kind != .miniCut || before.range.count >= BlockScheduler.shortestPhase
            else { continue }
            #expect(deloadEnds.contains(day.adding(days: -1)), "seed \(seed): \(before.kind) to \(now.kind) on \(day.iso)")
        }

        let blockWeeks = ManagedPlan.blockWeeks(.intermediate)
        for cut in stretches where cut.kind == .cut {
            #expect(cut.range.count <= ManagedPlan.cutBlocks * blockWeeks * 7, "seed \(seed): a cut \(cut.range.count) days long")
        }

        // The "No" in week 9 ends the first cut at the deload of its second block.
        let firstCut = try #require(stretches.first { $0.kind == .cut })
        let itsBlocks = outcome.blocks.filter { firstCut.range.contains($0.start) }
        #expect(itsBlocks.count >= 2 && firstCut.range.end == itsBlocks[1].deloadRange?.end, "\(said); blocks \(outcome.blocks.map(\.range))")
        let ending = outcome.decisions.last { $0.deload.end == firstCut.range.end }
        #expect(ending?.outcome == .slowGain && ending?.cause == .keepGoing, "seed \(seed): \(String(describing: ending))")

        // The finish decided within the thirty weeks.
        let decided = outcome.decisions.map { "\($0.deload.start.iso) \($0.outcome) \($0.cause)" }
        #expect(
            outcome.finished.map { $0 <= ManagedRun.lastDay } == true,
            "no finish decided in \(ManagedRun.weeks) weeks; \(said); decisions \(decided); reached \(outcome.reached?.iso ?? "never")")

        // One plan all the way: its decisions change it, they don't replace it.
        #expect(outcome.planIDs == [plan.id], "seed \(seed): \(outcome.planIDs.count) plan ids")
    }

    /// The owner's December: a managed reverse diet from Tuesday, November 3 to Sunday, December 13,
    /// then the cut from Monday the 14th, not yet decided (or `plan`); Stadig Lift's deload `deload`;
    /// eating a steady 2,600 kcal at 84 kg since October, with a 92 cm tape on Saturday the 12th;
    /// and last week's check-in, made Monday, December 7, for the reverse diet (and `saved`).
    static func owners(deload: DayRange, today: Day = Day(year: 2026, month: 12, day: 13), plan: PhasePlan? = nil, saved: [CheckIn] = [])
        -> MacroState
    {
        let since = Day(year: 2026, month: 10, day: 5)
        let sunday = Day(year: 2026, month: 12, day: 13)
        let reverse = ManagedPlan.phase(.reverseDiet, rate: ManagedPlan.reverseRate, from: Day(year: 2026, month: 11, day: 3), through: sunday)
        let cut = PlannedPhase(
            id: PlannedPhase.stableID(start: sunday.adding(days: 1)), kind: .cut, ratePerWeek: -0.0075, weeks: 15, start: sunday.adding(days: 1))
        let stored = PhasePlan(
            phases: [reverse, cut], headline: "", reasons: [], confidence: nil, arc: "", created: reverse.start.date(),
            updatedAt: reverse.start.date(), managed: true, goals: [.leaner])
        let lastWeek = Day(year: 2026, month: 12, day: 7)
        let checkIn = CheckIn(
            id: CheckIn.id(for: lastWeek), day: lastWeek, expenditure: 2_600, kcal: 2_690, protein: 150, carbs: 340, fat: 80, status: .updated,
            reason: "Maintenance holding at about 2,600 kcal.", madeFor: PhaseStamp(reverse), updatedAt: lastWeek.date())
        var entries: [FoodEntry] = []
        var statuses: [DayStatus] = []
        for day in DayRange(since, today.adding(days: -1)).days {
            let noon = day.date().addingTimeInterval(12 * 3600)
            entries.append(
                FoodEntry(
                    date: noon, name: "The day's food", amountLabel: "1", nutrients: Nutrients(kcal: 2_600, protein: 160, carbs: 320, fat: 80),
                    source: .search, updatedAt: noon))
            statuses.append(DayStatus(day: day, state: .complete))
        }
        let weighIns = DayRange(since, today).days.map { WeighIn(date: $0.date().addingTimeInterval(7 * 3600), kg: 84) }
        let lift = AppSummary(app: .liftTrack, measurements: BodyMeasurements(day: sunday.adding(days: -1), waistCm: 92))
        let calendar = SystemCalendar(currentBlock: nil, deloads: [deload], checkIns: [], updated: since.date(), publishedBy: .liftTrack)
        return MacroState(
            profile: profile(goals: [.leaner]), settings: MacroSettings(assessmentStart: since), entries: entries, weighIns: weighIns,
            dayStatus: statuses, plan: plan ?? stored, calendar: calendar, lift: lift, checkIns: [checkIn] + saved, today: today,
            now: today.date().addingTimeInterval(9 * 3600))
    }

    @Test("the owner's Sunday: the check-in is for Monday's cut, made after the deload's decision")
    func ownersSunday() throws {
        let sunday = Day(year: 2026, month: 12, day: 13)
        let monday = sunday.adding(days: 1)
        let cut = PhaseStamp(PlannedPhase(kind: .cut, weeks: 1, start: monday))

        // Stadig Lift's deload on the weeks, ending today.
        let onWeeks = DayRange(Day(year: 2026, month: 12, day: 7), sunday)
        let a = MacroAnalyst.analyse(Self.owners(deload: onWeeks))
        let due = try #require(a.dueCheckIn)
        #expect(due.day == monday && due.madeFor == cut)
        #expect(due.kcal < due.expenditure - 400, "the cut's calories, under maintenance: \(due.kcal) on \(due.expenditure)")
        let update = try #require(a.managedUpdate)
        #expect(update.decision?.deload == onWeeks && update.decision?.outcome == .cutAgain)
        #expect(update.phase(on: sunday)?.kind == .reverseDiet && update.phase(on: monday)?.kind == .cut)
        #expect(update.phase(on: monday)?.start == monday)
        // Today keeps the reverse diet's numbers; Monday's are the cut's.
        #expect(a.targets.kcal == 2_690)
        #expect(a.nextWeek?.day == monday && a.nextWeek?.targets.kcal == due.kcal)

        // Off the weeks, Wednesday to Tuesday: the decision still lands on Monday and the check-in
        // is still the cut's, and Monday, the deload's, is at maintenance.
        let offWeeks = DayRange(Day(year: 2026, month: 12, day: 9), Day(year: 2026, month: 12, day: 15))
        let b = MacroAnalyst.analyse(Self.owners(deload: offWeeks))
        let offDue = try #require(b.dueCheckIn)
        #expect(offDue.day == monday && offDue.madeFor == cut && offDue.kcal == due.kcal)
        #expect(b.managedUpdate?.phase(on: monday)?.kind == .cut && b.managedUpdate?.phase(on: monday)?.start == monday)
        let next = try #require(b.nextWeek)
        #expect(next.day == monday && next.targets.mode == .dietBreak)
        #expect(next.targets.kcal == (offDue.expenditure / 10).rounded() * 10)
        // Saved before plans were put on the weeks, the reverse diet running to the deload's Tuesday:
        // the week's decision lands the cut on Monday all the same, and Sunday shows that, not the
        // plan as it was saved.
        let begun = Day(year: 2026, month: 11, day: 3)
        let tuesday = Day(year: 2026, month: 12, day: 15)
        let unsnapped = PhasePlan(
            phases: [
                ManagedPlan.phase(.reverseDiet, rate: ManagedPlan.reverseRate, from: begun, through: tuesday),
                PlannedPhase(
                    id: PlannedPhase.stableID(start: tuesday.adding(days: 1)), kind: .cut, ratePerWeek: -0.0075, weeks: 15,
                    start: tuesday.adding(days: 1)),
            ], headline: "", reasons: [], confidence: nil, arc: "", created: begun.date(), updatedAt: begun.date(), managed: true,
            goals: [.leaner])
        let c = MacroAnalyst.analyse(Self.owners(deload: offWeeks, plan: unsnapped))
        #expect(c.dueCheckIn?.madeFor == cut && c.managedUpdate?.phase(on: monday)?.start == monday)
        #expect(c.nextWeek?.phase?.kind == .cut && c.nextWeek?.phase?.start == monday)
        #expect(c.nextWeek?.targets == next.targets)

        // Saved as the app saves them: Monday and Tuesday are the deload's, at maintenance, and the
        // cut's own calories start on Wednesday. Nothing moves.
        let plan = try #require(b.managedUpdate)
        for (offset, mode) in [(1, DailyTargets.Mode.dietBreak), (2, .dietBreak), (3, .phase)] {
            let day = sunday.adding(days: offset)
            let then = MacroAnalyst.analyse(Self.owners(deload: offWeeks, today: day, plan: plan, saved: [offDue]))
            #expect(then.phase?.kind == .cut && then.targets.mode == mode, "\(day)")
            #expect(then.targets.kcal == (mode == .phase ? offDue.kcal : next.targets.kcal), "\(day)")
            #expect(then.dueCheckIn == nil, "\(day)")
            #expect((then.managedUpdate ?? plan).phases.map(\.range) == plan.phases.map(\.range), "\(day)")
        }
    }
}
