import ExerciseLibrary
import Foundation
import SystemCore

/// What the program desk's inspector says of a slot besides the exercise's own page: what the next session asks of it, and its rests.
public struct SlotFacts: Hashable, Sendable {
    /// The next session's sets.
    public struct Next: Hashable, Sendable {
        /// The session is today's.
        public var today: Bool
        /// A rest-pause or drop set counted as the two sets it stands in for, as the desk's cell for it counts it.
        public var sets: Int
        /// The first work set's, like the load, which is nil when it's picked on the day.
        public var reps: Int
        public var loadKg: Double?

        /// Nil with no work sets.
        init?(_ item: PlannedItem, today: Bool) {
            guard let first = item.workSets.first else { return nil }
            self.today = today
            sets = item.workSets.reduce(0) { $0 + $1.volumeSets }
            reps = first.targetReps
            loadKg = first.loadKg
        }
    }

    public struct Rests: Hashable, Sendable {
        public var seconds: Int
        /// What's done in them.
        public var filler: Exercise?
        /// The rest of its superset: none while supersets are off.
        public var partners: [Exercise]
    }

    /// Nil unless the next session is this day's and has the slot's own exercise in it, and for anything but a lift: a stretch and a
    /// bike are planned as a set of one, which says nothing of the hold or the minutes.
    public var next: Next?
    public var rests: Rests

    /// `current` is the block running now, where the next session's targets mean something.
    public static func of(_ slot: SlotPlan, day: PlannedDay, of mesocycle: Mesocycle, current: Bool, in snapshot: LiftSnapshot) -> SlotFacts {
        SlotFacts(next: next(slot, day: day, current: current, in: snapshot), rests: rests(slot, day: day, of: mesocycle, in: snapshot))
    }

    public static func next(_ slot: SlotPlan, day: PlannedDay, current: Bool, in snapshot: LiftSnapshot) -> Next? {
        guard current, slot.isLift, let plan = snapshot.plan(), plan.dayID == day.id, let item = plan.item(for: slot) else { return nil }
        return Next(item, today: snapshot.analysis?.next?.scheduledToday == true)
    }

    public static func rests(_ slot: SlotPlan, day: PlannedDay, of mesocycle: Mesocycle, in snapshot: LiftSnapshot) -> Rests {
        // The day as every screen shows it: while supersets are off, it has no partners.
        let slots = snapshot.shown(day, minutes: mesocycle.minutesPerSession).slots
        let group = slots.first { $0.id == slot.id }?.supersetGroup
        let partners = group == nil ? [] : slots.filter { $0.id != slot.id && $0.supersetGroup == group }
        return Rests(
            seconds: slot.startingRest(snapshot.catalog.resolve(slot.exerciseID)), filler: slot.restFiller.map(snapshot.catalog.resolve),
            partners: partners.map { snapshot.catalog.resolve($0.exerciseID) })
    }
}
