import Foundation
import SystemCore

/// What starting a plan saves: the plan in place of any other, with first targets straight from the
/// maintenance estimate. Starting or changing the plan is choosing it, so the person's own targets
/// give way to its from today.
public struct PlanStart: Sendable {
    public var plan: PhasePlan
    /// The ids of the plans it takes the place of, to delete.
    public var replacedPlans: [UUID]
    public var checkIns: CheckInSaves
    /// The settings to save after the check-ins, their `checkInPutAway` still to set: the caller does,
    /// from the check-ins the store then holds (`CheckInSaves.weekCheckInDay`).
    public var settings: MacroSettings

    /// Whether starting `plan` over `current`, the plan in force, changes today's targets. A plan check
    /// used midweek starts its change on the next Monday: today's phase is the one already in force, so
    /// today's targets and the week's check-in stay, and Monday's is made (or made again) for the new
    /// phase. Anything else chosen starts from today, even where today's phase carries on under its id
    /// (Replan over a cut running), as its rate may not.
    public static func changesToday(_ plan: PhasePlan, fromPlanCheck: Bool, current: PhasePlan?, today: Day) -> Bool {
        !fromPlanCheck || plan.phase(on: today)?.id != current?.phase(on: today)?.id
    }

    /// `fromPlanCheck` is the week's plan check's Use the updated plan, whose change waits for a
    /// Monday. `current` is the plan in force, `storedPlans`, `checkIns` and `settings` what the store
    /// has now, and `latestWeighIn` the last the person didn't exclude.
    public static func make(
        _ plan: PhasePlan, fromPlanCheck: Bool, analysis: MacroAnalysis, latestWeighIn: WeighIn?, storedPlans: [PhasePlan],
        current: PhasePlan?, checkIns: [CheckIn], settings: MacroSettings, today: Day, now: Date
    ) -> PlanStart {
        var plan = plan
        plan.updatedAt = now
        let weight = analysis.trend.latest?.trend ?? latestWeighIn?.kg ?? 80
        var saves = CheckInSaves(saves: [], deletes: [])
        if changesToday(plan, fromPlanCheck: fromPlanCheck, current: current, today: today) {
            var first = CheckIns.start(
                plan, today: today, maintenance: analysis.maintenance.kcal, weightKg: weight, referenceKg: analysis.referenceKg,
                restingKcal: analysis.restingKcal)
            first.updatedAt = now
            saves = CheckInSaves.forItsDay(first, stored: checkIns)
        }
        // Choosing the plan is seeing to the week's check-in, the newest: on a Monday its first
        // targets take the check-in's place, on a Sunday next week's is made again for it if Monday's
        // phase changed, and Today needn't show either as the week's. `checkInPutAway` stays as it was
        // here: which one that is depends on what the store takes, so the caller sets it after saving.
        return PlanStart(
            plan: plan, replacedPlans: storedPlans.map(\.id).filter { $0 != plan.id }, checkIns: saves,
            settings: withoutOverride(settings, now: now))
    }

    /// Next week's check-in made again for this plan, to save with the first targets, for whoever may finish saving on a later day.
    /// `state` is what the start was made over.
    ///
    /// On a Sunday the check-in for Monday is made already, for the phase Monday had, with the person's own numbers on it if those were
    /// on. The analysis after a start makes it again (`MacroAnalysis.dueCheckIn`), but only until that Sunday is over: on the Monday it's
    /// the one in force, which would leave the plan's first targets under it and carry the person's numbers on from week to week. This is
    /// the one that analysis makes. It's stamped from the copy it's made from, which may not be the store's any more by the time it's
    /// saved (`CheckInSaves.madeAgain`).
    ///
    /// Nil where the analysis would make none: before the Sunday, or with the phase Monday had.
    public func nextCheckIn(in state: MacroState, calendar: Calendar = .current) -> CheckIn? {
        guard !checkIns.saves.isEmpty, state.checkIns.contains(where: { $0.day > state.today }) else { return nil }
        let replaced = Set(checkIns.deletes + checkIns.saves.map(\.id))
        var started = state
        started.plan = plan
        started.checkIns = MacroReading.checkIns(state.checkIns.filter { !replaced.contains($0.id) } + checkIns.saves)
        return MacroAnalyst.analyse(started, calendar: calendar).dueCheckIn
    }

    /// The settings to save last, with the week's check-in put away: from the settings and the check-ins the
    /// store has once everything else is in, for whoever saves a step at a time and may finish later. `today`
    /// is the day the plan was started, so a check-in made since is still to be seen.
    public static func settled(_ settings: MacroSettings, checkIns stored: [CheckIn], today: Day, now: Date) -> MacroSettings {
        var settled = withoutOverride(settings, now: now)
        settled.checkInPutAway = CheckInSaves.weekCheckInDay(stored, today: today)
        return settled
    }

    /// The plan is what's followed from here, and no phase of the person's own over it.
    private static func withoutOverride(_ settings: MacroSettings, now: Date) -> MacroSettings {
        var settings = settings
        settings.phaseOverride = nil
        settings.updatedAt = now
        return settings
    }
}

extension MacroAnalysis {
    /// The plan for the person's goals from today: with Leaner among them, one Stadig Macro runs to
    /// the finish line (`ManagedPlan.recommend`); otherwise the usual one, which the person runs.
    public func recommendedPlan() -> PhasePlan {
        managedInput.map(ManagedPlan.recommend) ?? PhasePlanner.recommend(plannerInput)
    }
}
