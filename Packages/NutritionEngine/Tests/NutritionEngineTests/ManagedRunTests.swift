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
            if let due = found.dueCheckIn { checkIns[day] = due }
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
}
