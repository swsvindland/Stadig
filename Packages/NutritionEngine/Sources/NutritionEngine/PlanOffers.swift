import Foundation
import SystemCore

/// The plans on offer beside the one in force: the recommendation before there's a plan, and what
/// follows a finished one. Worked out once for each analysis and held, rather than on every read: the
/// forecast isn't free, Plan reads them as it draws, and a new plan id on each read would leave the
/// plan a tap starts a different one from the plan on screen. Their `created` and `updatedAt`, and
/// those of Replan's, are the device's clock when they were worked out.
public struct PlanOffers: Hashable, Sendable {
    /// The recommendation, before a plan is started.
    public private(set) var recommendation: PhasePlan?
    /// What comes next once the plan's last phase is over: a new recommendation, offered every day
    /// until one's chosen, since the targets only hold where the plan left them. A change to a plan
    /// still running is the week's check-in's (`MacroAnalysis.planCheck`).
    public private(set) var nextPlan: PhasePlan?

    /// Nothing on offer.
    public init() {}

    public init(_ analysis: MacroAnalysis?, plan: PhasePlan?, today: Day) {
        guard let analysis else { return }
        recommendation = plan == nil ? analysis.recommendedPlan() : nil
        nextPlan = plan.flatMap(\.phases.last).flatMap { today > $0.end ? analysis.recommendedPlan() : nil }
    }

    /// Lets go of what a new plan rules out as soon as it's set, not when its analysis lands: the
    /// recommendation once there's a plan, and what follows a finished plan unless this one's over
    /// too. Held a moment longer, "Plan finished" would still offer what Start has just begun, and a
    /// second tap would start it again. What's still to offer comes with the analysis (`init`): working
    /// it out here would run the forecast again.
    public mutating func dropRuledOut(plan: PhasePlan?, today: Day) {
        if plan != nil, recommendation != nil { recommendation = nil }
        let finished = plan.flatMap(\.phases.last).map { today > $0.end } ?? false
        if !finished, nextPlan != nil { nextPlan = nil }
    }

    /// Replan's plan: the recommendation from today, a cut in force carried on rather than started
    /// again (`ManagedPlan.replan`), from an analysis made for the person's `goals` as they stand. Nil
    /// while the one for goals just changed (the finish line's offer) is still being worked out, rather
    /// than a plan for the old goals.
    public static func replan(_ plan: PhasePlan?, analysis: MacroAnalysis?, goals: [OutcomeGoal]?) -> PhasePlan? {
        guard let input = analysis?.managedInput, input.planner.profile.goals == goals else { return nil }
        return ManagedPlan.replan(plan, input: input)
    }
}
