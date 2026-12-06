import Foundation
import SystemCore

/// The goals a plan was made for, and the person's now that they've changed: Plan's card and Up
/// next's row offering Replan.
public struct GoalsChange: Hashable, Sendable {
    public var planned: [OutcomeGoal]
    public var now: [OutcomeGoal]
    /// "Planned for Leaner; your goals are now Stronger."
    public var text: String

    public init(planned: [OutcomeGoal], now: [OutcomeGoal], text: String) {
        self.planned = planned
        self.now = now
        self.text = text
    }

    /// The change from `planned` to `now`, said in a line; nil when they're the same goals, in
    /// whatever order.
    public init?(planned: [OutcomeGoal], now: [OutcomeGoal]) {
        guard Set(planned) != Set(now) else { return nil }
        let text =
            if planned.isEmpty {
                "Planned before you chose any goals; your goals are now \(Self.listed(now))."
            } else if now.isEmpty {
                "Planned for \(Self.listed(planned)); you have no goals chosen now."
            } else {
                "Planned for \(Self.listed(planned)); your goals are now \(Self.listed(now))."
            }
        self.init(planned: planned, now: now, text: text)
    }

    /// "Leaner", "Leaner and Stronger", "Leaner, Stronger and Fitter": as this says them, and as
    /// Replan says the goals it plans for.
    public static func listed(_ goals: [OutcomeGoal]) -> String {
        let labels = goals.map(\.label)
        guard let last = labels.last, labels.count > 1 else { return labels.first ?? "" }
        return labels.dropLast().joined(separator: ", ") + " and " + last
    }
}

/// The managed plan's side of the weekly analysis: what it reads, the plan as its rules have it
/// today, and what Today and Plan say about it.
extension MacroAnalyst {
    /// What the managed plan reads, before the week's due check-in joins its check-ins. Stadig Lift's
    /// latest tape comes with its own day, so a check-in that carries it isn't a second reading. The
    /// trend comes for each tape's day and today, so a decision can tell the waist now.
    static func managedInput(
        _ state: MacroState, planner: PlannerInput, restingKcal: Double, completeDays: Set<Day>, trend: WeightTrend
    ) -> ManagedInput {
        let lift = tape(state.lift?.measurements)
        let days = Set(state.checkIns.compactMap(\.waist?.day) + [lift?.day, state.today].compactMap { $0 })
        let trendKg = Dictionary(trend.points.filter { days.contains($0.day) }.map { ($0.day, $0.trend) }, uniquingKeysWith: { $1 })
        return ManagedInput(
            planner: planner, checkIns: state.checkIns, deloads: state.calendar?.deloads ?? [], finishWaistCm: state.settings.finishWaistCm,
            waistDay: lift?.day, restingKcal: restingKcal, completeDays: completeDays, lifeModes: state.lifeModes, trendKg: trendKg)
    }

    /// The waist in Stadig Lift's latest measurements, with their day; nil when they have none.
    static func tape(_ measurements: BodyMeasurements?) -> TapeReading? {
        guard let measurements, let cm = measurements.waistCm else { return nil }
        return TapeReading(cm: cm, day: measurements.day)
    }

    /// The managed plan's fields, from `input` with the due check-in among its check-ins. The update
    /// is worked out from the stored plan and the records as they stand, so it comes out the same
    /// whether or not the app has saved the week's check-in yet; the decision shown is the updated
    /// plan's, so it's said the day it's made.
    static func manage(_ analysis: inout MacroAnalysis, state: MacroState, input: ManagedInput) {
        let today = state.today
        let goals = state.profile.goals
        analysis.managedInput = input
        analysis.managedUpdate = state.plan.flatMap { ManagedPlan.update($0, input: input) }
        analysis.finishLine = goals.contains(.leaner) ? FinishLine.make(input) : nil
        analysis.decision = shown((analysis.managedUpdate ?? state.plan)?.decision, goals: goals, today: today)
        analysis.goalsChange = state.plan.flatMap { plan in plan.goals.flatMap { GoalsChange(planned: $0, now: goals) } }
        // Any plan's cut, not only a managed one's: answers given in a mini-cut the person chose
        // count once Replan carries it on.
        guard let plan = state.plan, plan.inForce(on: today), let phase = analysis.phase, phase.kind == .cut || phase.kind == .miniCut else {
            return
        }
        analysis.asksHowItFelt = true
        analysis.deliveredRate = delivered(
            phase, checkIn: analysis.dueCheckIn ?? analysis.checkIn, maintenance: analysis.maintenance.kcal, weightKg: input.planner.weightKg,
            restingKcal: input.restingKcal)
    }

    /// A decision while its week runs. The finish line's stays on offer after it, until the person
    /// declines it or Leaner leaves their goals (they took the offer, or changed them themselves).
    static func shown(_ decision: PlanDecision?, goals: [OutcomeGoal], today: Day) -> PlanDecision? {
        guard let decision, today >= decision.deload.start else { return nil }
        if decision.outcome == .finish { return decision.offerDeclined != true && goals.contains(.leaner) ? decision : nil }
        return decision.deload.contains(today) ? decision : nil
    }

    /// What the plan's calories in force deliver in a cut, as a weekly fraction of body weight: the
    /// plan's side of the check-in in force when it was made for this phase, else what the phase sets
    /// from that check-in's maintenance, as the day's targets have it (`Targets.today`).
    static func delivered(_ phase: PlannedPhase, checkIn: CheckIn?, maintenance: Double, weightKg: Double, restingKcal: Double) -> Double? {
        guard weightKg > 0 else { return nil }
        let expenditure = checkIn?.expenditure ?? maintenance
        let kcal =
            checkIn?.planned.flatMap { Targets.belongs($0, to: phase) ? $0.kcal : nil }
            ?? Targets.calories(maintenance: expenditure, phase: phase, weightKg: weightKg, restingKcal: restingKcal)
        return Targets.deliveredRate(kcal: kcal, maintenance: expenditure, weightKg: weightKg)
    }
}
