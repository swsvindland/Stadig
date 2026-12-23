import Foundation
import SystemCore

/// What reading the store may save: each nil when there's nothing to. `stored` is the plan as the
/// store has it at that moment, under the id of the copy the change is made from.
public enum MacroUpkeep {
    /// Moves a plan saved before phases ended on Sundays onto the weeks (`PhasePlan.onWeeks`), under
    /// its id and only over the copy it was worked out from, as a managed plan's own change is saved
    /// (`managedUpdate`). It's stamped from that copy, so two devices that move the same copy write the
    /// same record; once saved there's nothing left to move, so it happens once. A mini-cut until one of
    /// the person's trips keeps its end, the day before the trip.
    public static func planOnWeeks(
        _ plan: PhasePlan?, stored: PhasePlan?, onboarded: Bool, today: Day, lifeModes: [LifeModePeriod]
    ) -> PhasePlan? {
        guard onboarded, let plan, let moved = plan.onWeeks(today: today, lifeModes: lifeModes), stored == plan else { return nil }
        return moved
    }

    /// The weekly check-in applies itself: small, capped steps, explained on Today. It's saved as the
    /// analysis stamped it, at the start of its day (`MacroAnalyst`).
    public static func dueCheckIn(_ analysis: MacroAnalysis, plan: PhasePlan?, onboarded: Bool) -> CheckIn? {
        guard let due = analysis.dueCheckIn, plan != nil, onboarded else { return nil }
        return due
    }

    /// So does a managed plan's change (the cut's pace, a week's break, a deload's decision), under
    /// the plan's id, and only over the copy of the plan the analysis read. One replaced or changed
    /// since (Keep cutting or Not now, here or synced in, or the change already saved from another
    /// copy) is the newer word and stays as it is; the reload that brings it analyses again from
    /// it. The change is stamped from the copy it was made from, not the clock, so two devices that
    /// make it from the same copy write the same record, and the person's own later edit, stamped
    /// from the clock, wins over one made from an older copy.
    public static func managedUpdate(
        _ analysis: MacroAnalysis, analysed: PhasePlan?, stored: PhasePlan?, onboarded: Bool
    ) -> PhasePlan? {
        guard var update = analysis.managedUpdate, onboarded, let analysed, analysed.id == update.id, stored == analysed else { return nil }
        update.updatedAt = analysed.updatedAt.addingTimeInterval(0.001)
        return update
    }
}
