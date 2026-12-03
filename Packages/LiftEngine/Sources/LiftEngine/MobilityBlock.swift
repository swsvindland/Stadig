import ExerciseLibrary
import SystemCore

/// What goes in the mobility block after a session: the limiter's drills, stretches for what was trained,
/// and on an upper-body day a little shoulder band work.
public enum MobilityBlock {
    /// Why the band work is there: it isn't the weak area's, so the drills' reason doesn't fit it.
    static let bandWorkReason = "Light band work for the shoulders, after a day of upper-body lifting."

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
                SlotPlan(exerciseID: $0.id, role: .mobility, sets: [2], repRange: RepRange(15, 15), restSeconds: 15, reason: bandWorkReason)
            } : []
        return drillSlots + stretchSlots + bandSlots
    }

    /// The block a day keeps once its lifts are fitted: `built`, from the lifts kept, unless that runs
    /// longer than the time kept for it (`reserved`, More mobile's), when the block the time was sized
    /// from stays. A time kept for the block is never overrun.
    static func fitted(_ built: [SlotPlan], reserved: Int?, sizedFrom planned: [SlotPlan]) -> [SlotPlan] {
        guard let reserved, minutes(of: built) > reserved else { return built }
        return planned
    }

    /// One drill or stretch's time: each set its hold, or its reps at 3 s each, and 15 s to get into it.
    /// The block's one estimate, from the program's slots or a session's items alike, so the Plan, the
    /// program desk, Today and the question before mobility all give the same minutes.
    public static func seconds(sets: Int, hold: Int?, reps: Int) -> Int { sets * ((hold ?? reps * 3) + 15) }

    /// How long the block takes, from its slots (the first week's sets, as the session plans them).
    public static func seconds(of slots: [SlotPlan]) -> Int {
        slots.reduce(0) { $0 + seconds(sets: $1.sets(week: 0), hold: $1.seconds, reps: $1.repRange.middle) }
    }

    /// The minutes a block of `seconds` is said to take, rounded up: kept time never comes up short.
    public static func minutes(_ seconds: Int) -> Int { (max(0, seconds) + 59) / 60 }

    public static func minutes(of slots: [SlotPlan]) -> Int { minutes(seconds(of: slots)) }
}
