import Foundation
import SystemCore

/// The managed plan changing itself: the cut's pace at each check-in, a week at maintenance after
/// a "No" far from a deload, and on Stadig Lift's deload weeks the decision whether the cut carries
/// on, ends for a slow gain, or finishes; and in a mini-cut's last week, whether it finishes or
/// ends for a slow gain.
extension ManagedPlan {
    /// A "No" more than this many days before the next decision gets a week at maintenance now.
    static let breakLeadDays = 14
    /// Days of seven logged for a week to count as logged: half or more.
    static let loggedDaysAWeek = 4

    /// The plan as the rules have it today, or nil when they change nothing. A check-in today paces
    /// the cut by the distance to the line; a "No" far from the next decision is a week at
    /// maintenance now; and in a decision week, a cut, mini-cut or slow-gain block that ran up to
    /// it is decided once. A carry-on the person didn't choose is looked at again while the week runs,
    /// for answers given in it. The plan keeps its id and when it was made, and two devices with
    /// the same records make the same plan, so the app can run this on every analysis.
    public static func update(_ plan: PhasePlan, input: ManagedInput) -> PhasePlan? {
        guard plan.isManaged else { return nil }
        var updated = plan
        pace(&updated, input: input)
        holdBreakWeek(&updated, input: input)
        decide(&updated, input: input)
        guard updated.phases != plan.phases || updated.decision != plan.decision || updated.breakWeek != plan.breakWeek else { return nil }
        updated.updatedAt = Date()
        return updated
    }

    /// Keep cutting, against a decision the data made: the cut runs one more block past the Sunday
    /// the decision ended it on (the one nearest its week's end, `landing`) and the forecast follows
    /// it. Nil unless the decision offers it and its week is still running.
    public static func keepCutting(_ plan: PhasePlan, input: ManagedInput) -> PhasePlan? {
        guard plan.isManaged, let made = plan.decision, made.offersKeepCutting, input.planner.today <= made.deload.end,
            let index = plan.phases.firstIndex(where: { $0.kind == .cut && $0.end == landing(after: made.deload).adding(days: -1) })
        else { return nil }
        var kept = plan
        keep(&kept, cutAt: index, past: made.deload, decision: made, input: input)
        kept.updatedAt = Date()
        return kept
    }

    /// The cut at `index` kept on, by the person's choice, one block past the Sunday nearest
    /// `week`'s end (`landing`), the forecast after it, and the decision saying so for that week
    /// with the cause it was made for.
    static func keep(_ plan: inout PhasePlan, cutAt index: Int, past week: DayRange, decision made: PlanDecision, input: ManagedInput) {
        let cut = plan.phases[index]
        var forecast = Forecast(input: input, from: cut.start)
        forecast.keep(ending(cut, on: landing(after: week).adding(days: -1 + blockWeeks(input) * 7)))
        forecast.onward()
        plan.phases = Array(plan.phases.prefix(index)) + forecast.phases
        plan.phases[index].id = cut.id
        var decision = made
        decision.deload = week
        decision.outcome = .carryOn
        decision.keptCutting = true
        decision.reason = reason(.carryOn, cause: made.cause, keptCutting: true, next: nil, week: week, input: input)
        told(&plan, decision: decision, input: input)
    }

    /// A check-in today, or tomorrow's made on Sunday, sets the cut it's dated in to the distance's
    /// pace, so its calories and the plan's rate move together; a tape too old to pace it keeps the
    /// cut's own.
    static func pace(_ plan: inout PhasePlan, input: ManagedInput) {
        let today = input.planner.today
        guard let checkIn = input.checkIns.filter({ $0.day == today || $0.day == today.adding(days: 1) }).max(by: { $0.day < $1.day }),
            let index = plan.phases.firstIndex(where: { $0.range.contains(checkIn.day) }), plan.phases[index].kind == .cut
        else { return }
        plan.phases[index].ratePerWeek = paced(plan.phases[index], input: input)
    }

    /// The rate a check-in today sets for a cut: the distance's pace, or its own with the tape too old.
    static func paced(_ cut: PlannedPhase, input: ManagedInput) -> Double {
        let profile = input.planner.profile
        return cutRate(FinishLine.make(input), heightCm: profile.heightCm, sex: profile.sex, previous: cut.ratePerWeek)
    }

    /// The phase a check-in dated `day` sets calories for: the plan's on that day, and a managed
    /// cut's at the rate that check-in gives it (`pace`), so the calories it sets and the plan it's
    /// saved beside agree.
    static func checkInPhase(_ plan: PhasePlan?, on day: Day, input: ManagedInput) -> PlannedPhase? {
        guard let plan, var phase = plan.phase(on: day) else { return nil }
        if plan.isManaged, phase.kind == .cut, phase.range.contains(day) { phase.ratePerWeek = paced(phase, input: input) }
        return phase
    }

    /// A "No" on the latest check-in, with the cut's next decision week (a mini-cut's own last)
    /// more than two weeks off, is a week at maintenance from today, or from Monday when the check-in
    /// was made on Sunday and is dated for it; the cut then carries on to the decision, where the
    /// "No" ends it. One "No" gets one week: another takes a later check-in.
    /// A "No" taken back (changed, or cleared) takes the rest of its week with it, from today: the
    /// days already eaten at maintenance stay as they were.
    static func holdBreakWeek(_ plan: inout PhasePlan, input: ManagedInput) {
        let today = input.planner.today
        guard let latest = byDay(input.checkIns, through: today.adding(days: 1)).last else { return }
        if let week = plan.breakWeek, week.start >= latest.day, week.end >= today, latest.answers?.keepGoing != .no {
            plan.breakWeek = week.start < today ? DayRange(week.start, today.adding(days: -1)) : nil
            return
        }
        // The week starts today, or on the Monday a Sunday's check-in is dated.
        let from = max(today, latest.day)
        guard latest.answers?.keepGoing == .no, plan.breakWeek.map({ $0.end < latest.day }) ?? true,
            let inForce = plan.phases.first(where: { $0.range.contains(from) })
        else { return }
        let next: Day? =
            switch inForce.kind {
            case .cut: decisionWeek(for: inForce, asOf: from, input: input)?.start
            case .miniCut: miniCutWeek(inForce, deloads: input.deloads).start
            default: nil
            }
        guard let next, from.days(until: next) > breakLeadDays else { return }
        plan.breakWeek = DayRange(from, from.adding(days: 6))
    }

    /// The decision for the week running today, made once. Made already, only a carry-on the
    /// person didn't choose can change, and only for something they've said since. A deload that
    /// moved after the person chose Keep cutting keeps their choice: the block they chose runs on
    /// from its new end, rather than the data deciding again without them.
    static func decide(_ plan: inout PhasePlan, input: ManagedInput) {
        guard let (index, week) = decisionPoint(plan, input: input) else { return }
        let phase = plan.phases[index]
        // A moved grid doesn't decide a week twice: a decision whose dates overlap the week is for it,
        // unless the week is a deload, which was moved after it was made and is decided again.
        if let made = plan.decision, made.deload == week || (made.deload.overlaps(week) && !input.deloads.contains(week)) {
            guard made.outcome == .carryOn, !made.keptCutting, let cause = said(plan, phase: phase, week: week, input: input) else { return }
            apply(.slowGain, cause: cause, to: &plan, at: index, week: week, input: input)
            return
        }
        if let made = plan.decision, made.keptCutting, made.deload.overlaps(week), phase.kind == .cut {
            keep(&plan, cutAt: index, past: week, decision: made, input: input)
            return
        }
        let (outcome, cause): (PlanDecision.Outcome, PlanDecision.Cause) =
            switch phase.kind {
            case .cut: verdict(plan, cut: phase, week: week, input: input)
            // A mini-cut ends either way: at the line, or short of it for a slow gain and another cut.
            case .miniCut: finished(input) ? (.finish, .finishLine) : (.slowGain, .none)
            default: finished(input) ? (.finish, .finishLine) : (.cutAgain, .none)
            }
        apply(outcome, cause: cause, to: &plan, at: index, week: week, input: input)
    }

    /// The cut, mini-cut or slow-gain block in force on the first day of a decision week running
    /// today, begun before it, and that week: a mini-cut's own last (`miniCutWeek`), any other's
    /// next. It's found by the week's first day rather than today's so a deload that moved later
    /// after its decision still finds the phase it ends, though the next was due to start.
    static func decisionPoint(_ plan: PhasePlan, input: ManagedInput) -> (index: Int, week: DayRange)? {
        let today = input.planner.today
        for (index, phase) in plan.phases.enumerated() where [.cut, .miniCut, .leanBulk, .reverseDiet].contains(phase.kind) {
            let week =
                phase.kind == .miniCut
                ? miniCutWeek(phase, deloads: input.deloads) : decisionWeek(after: phase.start, from: today, deloads: input.deloads)
            if week.contains(today), phase.start < week.start, phase.range.contains(week.start) { return (index, week) }
        }
        return nil
    }

    /// What ends a cut at its decision week, first that holds: the finish line; what the person
    /// said; its third block; then what the data says, which Keep cutting can overrule.
    static func verdict(_ plan: PhasePlan, cut: PlannedPhase, week: DayRange, input: ManagedInput) -> (PlanDecision.Outcome, PlanDecision.Cause) {
        if finished(input) { return (.finish, .finishLine) }
        if let cause = said(plan, phase: cut, week: week, input: input) { return (.slowGain, cause) }
        let blocks = CutRun.current(input.checkIns, through: input.planner.today)?.blocks(through: week.end, blockWeeks: blockWeeks(input)) ?? 0
        if blocks >= cutBlocks { return (.slowGain, .length) }
        if input.planner.strengthTrend == .regressing { return (.slowGain, .strength) }
        if caloriesBottomedOut(before: week, input: input) { return (.slowGain, .calories) }
        if loggingSlipped(before: week, input: input) { return (.slowGain, .logging) }
        return (.carryOn, .none)
    }

    /// The finish line reached on two tapes or by the waist now, the body-fat estimate at its line
    /// when there's no tape, or Stadig Lift's physique at its lean floor.
    static func finished(_ input: ManagedInput) -> Bool {
        FinishLine.reached(input) || FinishLine.waistNowAtLine(input) || FinishLine.bodyFatAtLine(input)
            || input.planner.physique?.atLeanFloor == true
    }

    /// What the person's answers say: a "No" on any check-in since the last decision's week (or the
    /// run's start), or the worst hunger or tiredness at the last two check-ins.
    static func said(_ plan: PhasePlan, phase: PlannedPhase, week: DayRange, input: ManagedInput) -> PlanDecision.Cause? {
        let today = input.planner.today
        let checkIns = byDay(input.checkIns, through: today)
        // A decision for an earlier week has had its say on the answers before it. One for this
        // week, or for the dates this week moved from, hasn't decided anything that's landed.
        let lastDecided = plan.decision.flatMap { $0.deload.end < week.start ? $0.deload.start : nil }
        let since = [lastDecided, CutRun.current(input.checkIns, through: today)?.start].compactMap { $0 }.max() ?? phase.start
        if checkIns.contains(where: { $0.day >= since && $0.answers?.keepGoing == .no }) { return .keepGoing }
        if twoRunning(checkIns, \.hunger, .allTheTime, week: week) { return .hunger }
        if twoRunning(checkIns, \.tiredness, .wipedOut, week: week) { return .tiredness }
        return nil
    }

    /// Whether the last two check-ins both answered `question` with `answer`, however their days
    /// fall. The decision week's own check-in is still open until it's answered, so it's passed
    /// over rather than read as a skip. Any other unanswered week is a skip: unknown, so it breaks
    /// the run rather than letting older answers stand in for it, and the decision comes out the
    /// same whether or not the week's own check-in has been saved yet.
    static func twoRunning<Answer: Equatable>(
        _ checkIns: [CheckIn], _ question: KeyPath<WeekAnswers, Answer?>, _ answer: Answer, week: DayRange
    ) -> Bool {
        var counted = checkIns[...]
        if let latest = counted.last, latest.day >= week.start, latest.answers?[keyPath: question] == nil { counted = counted.dropLast() }
        let lastTwo = counted.suffix(2)
        return lastTwo.count == 2 && lastTwo.allSatisfy { $0.answers?[keyPath: question] == answer }
    }

    /// The last two check-ins before the week both found maintenance too close to resting burn for
    /// a cut of 0.5% a week to stay above it.
    static func caloriesBottomedOut(before week: DayRange, input: ManagedInput) -> Bool {
        let room = slowestCut * input.planner.weightKg * Energy.kcalPerKg / 7
        let lastTwo = byDay(input.checkIns, through: week.start.adding(days: -1)).suffix(2)
        return lastTwo.count == 2 && lastTwo.allSatisfy { $0.expenditure - input.restingKcal < room }
    }

    /// Fewer than half the days logged in each of the two weeks before the decision week, after half
    /// or more in each of the two before them. A day away or ill expects no logging, as Discipline
    /// has it, so it counts as logged.
    static func loggingSlipped(before week: DayRange, input: ManagedInput) -> Bool {
        let logged = (1...4).map { back in
            DayRange(week.start.adding(days: -7 * back), week.start.adding(days: 6 - 7 * back)).days.filter {
                input.completeDays.contains($0) || LifeModes.effects(on: $0, periods: input.lifeModes).disciplineExempt
            }.count
        }
        return logged[0] < loggedDaysAWeek && logged[1] < loggedDaysAWeek && logged[2] >= loggedDaysAWeek && logged[3] >= loggedDaysAWeek
    }

    /// The check-ins on or before `day`, oldest first, one a day: a day checked in twice (from two
    /// devices, or made again) keeps its newest.
    static func byDay(_ checkIns: [CheckIn], through day: Day) -> [CheckIn] {
        var latest: [Day: CheckIn] = [:]
        for checkIn in checkIns where checkIn.day <= day {
            if let kept = latest[checkIn.day], kept.updatedAt > checkIn.updatedAt { continue }
            latest[checkIn.day] = checkIn
        }
        return latest.values.sorted { $0.day < $1.day }
    }

    /// Lands a decision. A carry-on runs the cut on its remaining blocks, at least one more; anything
    /// else ends the phase decided on the Sunday before the week's landing Monday (`landing`) and
    /// starts what was decided that Monday, with the forecast behind it.
    static func apply(
        _ outcome: PlanDecision.Outcome, cause: PlanDecision.Cause, to plan: inout PhasePlan, at index: Int, week: DayRange,
        input: ManagedInput
    ) {
        let decided = plan.phases[index]
        let phases: [PlannedPhase] =
            switch outcome {
            case .carryOn: carryingOn(decided, week: week, input: input)
            case .slowGain:
                ended(decided, week: week, input: input) {
                    $0.slowGain()
                    $0.toTheLine(blocksDone: 0)
                }
            case .cutAgain: ended(decided, week: week, input: input) { $0.toTheLine(blocksDone: 0) }
            // Maintenance at the line, and nothing after it.
            case .finish: ended(decided, week: week, input: input) { $0.maintenance() }
            }
        plan.phases = Array(plan.phases.prefix(index)) + phases
        let next = phases.dropFirst().first
        let decision = PlanDecision(
            deload: week, outcome: outcome, cause: cause,
            reason: reason(outcome, cause: cause, keptCutting: false, next: next, week: week, input: input))
        told(&plan, decision: decision, input: input)
    }

    /// A cut decided to carry on: on through its remaining blocks, at least one more, counted from
    /// the run of cutting it's part of, with the forecast after it. It stays the cut it was, at its
    /// own rate, since only a check-in moves that.
    static func carryingOn(_ cut: PlannedPhase, week: DayRange, input: ManagedInput) -> [PlannedPhase] {
        let runStart = CutRun.current(input.checkIns, through: input.planner.today)?.start ?? cut.start
        var forecast = Forecast(input: input, from: cut.start, previousRate: cut.ratePerWeek)
        forecast.toTheLine(blocksDone: 0, carrying: runStart, atLeast: 1)
        return [ending(cut, on: forecast.phases.first?.end ?? landing(after: week).adding(days: -1))] + forecast.phases.dropFirst()
    }

    /// The phase decided, ended on the Sunday before the week's landing, and the forecast `lay` makes from that Monday.
    static func ended(_ phase: PlannedPhase, week: DayRange, input: ManagedInput, _ lay: (inout Forecast) -> Void) -> [PlannedPhase] {
        let monday = landing(after: week)
        var forecast = Forecast(input: input, from: monday)
        lay(&forecast)
        return [ending(phase, on: monday.adding(days: -1))] + forecast.phases
    }

    /// The phase as it was (its id, kind, rate and start), ending on `end`.
    static func ending(_ phase: PlannedPhase, on end: Day) -> PlannedPhase {
        var ended = ManagedPlan.phase(phase.kind, rate: phase.ratePerWeek, from: phase.start, through: end)
        ended.id = phase.id
        return ended
    }

    /// The decision on the plan, its reason as the headline, and the rest of what the plan says
    /// about itself redrawn for the new forecast.
    static func told(_ plan: inout PhasePlan, decision: PlanDecision, input: ManagedInput) {
        let description = described(plan.phases, input: input)
        plan.decision = decision
        plan.headline = decision.reason
        plan.reasons = description.reasons
        plan.arc = description.arc
        plan.confidence = description.confidence
    }

    /// What's decided, then why: "After this deload: 5 weeks of slow gain, then back to cutting.
    /// You said you couldn't keep going." `next` is the phase that starts after the week.
    static func reason(
        _ outcome: PlanDecision.Outcome, cause: PlanDecision.Cause, keptCutting: Bool, next: PlannedPhase?, week: DayRange,
        input: ManagedInput
    ) -> String {
        // Without Stadig Lift the week is Stadig Macro's own, not a deload.
        let after = (input.deloads.contains(week) ? PlanDecision.afterDeload : PlanDecision.afterWeek) + ":"
        let what: String =
            switch outcome {
            case .carryOn:
                keptCutting ? "one more block of cutting, as you chose." : "another block of cutting."
            case .slowGain:
                "\(next?.weeks ?? slowGainWeeks) weeks of \(next?.kind == .reverseDiet ? "reverse diet" : "slow gain"), then back to cutting."
            case .cutAgain:
                if let next, next.kind == .miniCut {
                    "a \(next.weeks)-week mini-cut to your finish line."
                } else {
                    "back to cutting, at about \(percent(shownRate(cut: next?.ratePerWeek ?? -slowestCut, input: input)))% a week."
                }
            case .finish:
                "\(finishMaintenanceWeeks) weeks of maintenance."
            }
        return [after, what, cause.sentence].compactMap { $0 }.joined(separator: " ")
    }
}

extension PlanDecision {
    static let afterDeload = "After this deload"
    static let afterWeek = "After this week"

    /// When the decision takes effect, from its reason: "After this deload", or "After this week"
    /// without Stadig Lift. A row titled with it says the rest (`detail`) under it.
    public var title: String { said.title }

    /// What follows the week and why, from the reason, as a sentence of its own: "5 weeks of slow
    /// gain, then back to cutting. You said you couldn't keep going."
    public var detail: String { said.detail }

    private var said: (title: String, detail: String) {
        for title in [Self.afterDeload, Self.afterWeek] where reason.hasPrefix("\(title): ") {
            let rest = reason.dropFirst(title.count + 2)
            return (title, rest.prefix(1).uppercased() + rest.dropFirst())
        }
        return (Self.afterDeload, reason)
    }
}

extension PlanDecision.Cause {
    /// Why, in the person's terms; nil when nothing called for a change.
    var sentence: String? {
        switch self {
        case .none: nil
        case .keepGoing: "You said you couldn't keep going."
        case .hunger: "You've been hungry all the time two weeks running."
        case .tiredness: "You've been wiped out two weeks running."
        case .length: "That's three blocks of cutting, the most in a row."
        case .strength: "Your strength in Stadig Lift is falling."
        case .calories: "Your calories can't go lower without going under your resting burn."
        case .logging: "Logging has slipped the last two weeks."
        case .finishLine: "You've reached your finish line."
        }
    }
}
