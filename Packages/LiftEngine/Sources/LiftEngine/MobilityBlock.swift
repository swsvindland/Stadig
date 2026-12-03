import ExerciseLibrary
import SystemCore

/// What goes in the mobility block after a session: the limiter's drills, stretches for what was trained,
/// and on an upper-body day a little shoulder band work.
public enum MobilityBlock {
    /// The block's slots in order: drills, stretches, then band work. A list with fewer items than asked for gives what it has.
    /// `drillReason` goes on the drills alone: why the limiter's drills are there, when a test found it.
    public static func slots(
        limiter: MobilityTarget, drills: Int, trainedMuscles: [Muscle], upperBody: Bool, catalog: [Exercise], availability: Availability?,
        drillReason: String? = nil
    ) -> [SlotPlan] {
        let drillSlots = Drills.mobility(for: limiter, in: catalog, availability: availability).prefix(drills).map {
            SlotPlan(
                exerciseID: $0.id, role: .mobility, sets: [2], repRange: RepRange(8, 8), restSeconds: 15,
                seconds: $0.timed ? ($0.seconds ?? 45) : nil, reason: drillReason)
        }
        let stretchSlots = Drills.stretches(for: trainedMuscles, in: catalog).prefix(3).map {
            SlotPlan(exerciseID: $0.id, role: .stretch, sets: [1], repRange: RepRange(1, 1), restSeconds: 10, seconds: $0.seconds ?? 45)
        }
        let bandSlots =
            upperBody
            ? Drills.bandWork(in: catalog, availability: availability).prefix(2).map {
                SlotPlan(exerciseID: $0.id, role: .mobility, sets: [2], repRange: RepRange(15, 15), restSeconds: 15)
            } : []
        return drillSlots + stretchSlots + bandSlots
    }

    /// How long the block takes: each slot's sets (the first week's count) of (timed seconds, or reps at 3 s each) plus rest, and 15 s to move between slots.
    public static func seconds(of slots: [SlotPlan]) -> Int {
        let work = slots.reduce(0) { total, slot in
            total + slot.sets(week: 0) * ((slot.seconds ?? slot.repRange.upper * 3) + slot.restSeconds)
        }
        return work + max(0, slots.count - 1) * 15
    }
}
