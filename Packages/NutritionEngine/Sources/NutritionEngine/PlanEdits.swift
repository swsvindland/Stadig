import Foundation
import SystemCore

/// What changing a plan, or the week's check-in under it, saves. Each edit is given the stored copy and
/// stamped later than it, since a store keeps the newest, here and once synced. Nil when there's
/// nothing to change, and then nothing is saved.
public enum PlanEdits {
    /// `now`, or a millisecond past `stored` when that's later: a copy from a device whose clock runs
    /// ahead would otherwise win over the edit, and the edit be dropped. `stored` nil is nothing stored.
    public static func stamp(_ now: Date, after stored: Date?) -> Date {
        guard let stored else { return now }
        return max(now, stored.addingTimeInterval(0.001))
    }

    /// A change to the plan under its id, later than the copy it changes: the newest save of the plan
    /// wins.
    public static func saved(_ plan: PhasePlan, over stored: PhasePlan, now: Date) -> PhasePlan {
        var plan = plan
        plan.updatedAt = stamp(now, after: stored.updatedAt)
        return plan
    }

    /// Keep cutting, over a decision the data made: the cut runs one more block
    /// (`ManagedPlan.keepCutting`, which stamps it with the device's clock, so it's stamped again
    /// here with `now`). Nil once its week is over, or when it isn't offered.
    public static func keptCutting(_ stored: PhasePlan?, input: ManagedInput?, now: Date) -> PhasePlan? {
        guard let stored, let input, let kept = ManagedPlan.keepCutting(stored, input: input) else { return nil }
        return saved(kept, over: stored, now: now)
    }

    /// Not now, to changing the goal at the finish line: the maintenance runs out into "Plan
    /// finished", and Up next stops offering it, on every device.
    public static func declinedFinish(_ stored: PhasePlan?, now: Date) -> PhasePlan? {
        guard let stored, var decision = stored.decision, decision.outcome == .finish else { return nil }
        decision.offerDeclined = true
        var declined = stored
        declined.decision = decision
        return saved(declined, over: stored, now: now)
    }

    /// The week's check-in with the change to the plan it found taken off, so the plan stays as it is
    /// until the next one looks again. The week's is the newest of `checkIns`, oldest first
    /// (`CheckIns.newest`): next week's, from the Sunday it's made. The person has seen to it, so
    /// whoever saves it puts its day away too (`MacroSettings.checkInPutAway`).
    public static func keptPlan(_ checkIns: [CheckIn], today: Day, now: Date) -> CheckIn? {
        guard var checkIn = CheckIns.newest(checkIns, today: today), checkIn.planCheck != nil else { return nil }
        checkIn.planCheck = nil
        checkIn.updatedAt = stamp(now, after: checkIn.updatedAt)
        return checkIn
    }

    /// The same once the change it found has been used: the week's check has been answered, and the next
    /// check-in looks again. Left on, the change comes straight back, since using it can make its rule hold
    /// more strongly: weight rising too fast lowers the plan's rate, which the same three weeks are then
    /// further over (`PhasePlanner.check`). Nil when there's none on it: it's been used, or the plan's first
    /// targets have taken the check-in's place.
    ///
    /// Save it before the changed plan, not after. Stopped between the two, the plan is as it was, and the
    /// next check-in finds the change again. The other way round, the lower pace would be in with the change
    /// still offered, to lower it once more.
    ///
    /// Stadig Macro on Android saves it as part of using the change. The iPhone's app doesn't, so there the
    /// change does come back.
    public static func usedPlanCheck(_ checkIns: [CheckIn], today: Day, now: Date) -> CheckIn? { keptPlan(checkIns, today: today, now: now) }

    /// How the week felt, on the week's check-in, where the plan's rules read it: on Sunday, the
    /// week that's ending, on next week's check-in, which the plan's rules read from Monday. Whoever saves
    /// it asks `putAway` whether Today is done with it.
    public static func answered(_ answers: WeekAnswers, _ checkIns: [CheckIn], today: Day, now: Date) -> CheckIn? {
        guard var checkIn = CheckIns.newest(checkIns, today: today) else { return nil }
        checkIn.answers = answers
        checkIn.updatedAt = stamp(now, after: checkIn.updatedAt)
        return checkIn
    }

    /// The day to put away on Today (`MacroSettings.checkInPutAway`) once `checkIn` is saved with the
    /// answers on it: its own when all three are given (`WeekAnswers.complete`), since there's nothing left
    /// to see to. Nil while one is still open, which leaves it where it is.
    public static func putAway(answered checkIn: CheckIn) -> Day? { checkIn.answers?.complete == true ? checkIn.day : nil }

    /// The finish line's offer taken: Bigger and stronger in place of Leaner. Its stamp is left as it
    /// was, for whoever saves it.
    public static func afterFinish(_ profile: SharedProfile) -> SharedProfile {
        var profile = profile
        profile.replaceGoal(.leaner, with: .biggerAndStronger)
        return profile
    }

    /// What the plan's decision week decided, for Plan to explain while the week runs. The stored
    /// plan's, so it stays once the finish line's offer is declined, when Up next's
    /// (`MacroAnalysis.decision`) goes.
    public static func decision(of plan: PhasePlan?, today: Day) -> PlanDecision? {
        guard let decision = plan?.decision, today <= decision.deload.end else { return nil }
        return decision
    }

    /// The goals change Plan's card shows: the analysis's, while the plan in force is the one it
    /// found made for other goals. A plan started since (Replan's, or what follows a finished one)
    /// is made for the goals as they are, though the analysis that says so may not have landed yet.
    /// Nil over a finished plan too (`nextPlan`), where "Plan finished" already offers the plan for them.
    public static func goalsChange(_ analysis: MacroAnalysis?, plan: PhasePlan?, nextPlan: PhasePlan?) -> GoalsChange? {
        guard nextPlan == nil, let change = analysis?.goalsChange, plan?.goals == change.planned else { return nil }
        return change
    }
}
