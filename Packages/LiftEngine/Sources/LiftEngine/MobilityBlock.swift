import ExerciseLibrary
import SystemCore

/// What goes in the mobility block after a session, about ten minutes of it: a test for one area, drills
/// for it, stretches for what was trained, and after upper-body lifting a little light work.
public enum MobilityBlock {
    /// Why the band work is there: it isn't the weak area's, so the drills' reason doesn't fit it.
    static let bandWorkReason = "Light band work for the shoulders, after a day of upper-body lifting."
    static let wristReason = "For the wrists, after a day of pressing."

    private static let presses: Set<MovementPattern> = [.horizontalPress, .inclinePress, .verticalPress, .dip]
    private static let pulls: Set<MovementPattern> = [.horizontalRow, .verticalPull]

    /// The block's slots in order: the test, drills for the area, stretches for the `lifts`' muscles, then
    /// light work: two band moves on a day with pulling, a band move and something for the wrists on one
    /// with pressing. Drills and light work are the ones done longest ago (`lastDone`, by exercise id);
    /// with no history, the library's first. A list with fewer than asked for gives what it has.
    /// `drillReason` goes on the drills alone: why this area.
    public static func slots(
        area: MobilityTarget?, test: MobilityTest? = nil, drills: Int, lifts: [Exercise], lastDone: [String: Day] = [:], catalog: [Exercise],
        availability: Availability?, testReason: String? = nil, drillReason: String? = nil
    ) -> [SlotPlan] {
        let testSlot = test.map { test in
            // A hold is its minute; a rated test is the move done ten times, near enough, and the rating.
            SlotPlan(
                exerciseID: test.exerciseID, role: .mobility, sets: [1], repRange: RepRange(10, 10), restSeconds: 0,
                seconds: test.measure == .seconds ? MobilityTest.longestHold : nil, reason: testReason)
        }
        let forArea = area.map { Drills.mobility(for: $0, in: catalog, availability: availability) } ?? []
        let drillSlots = Drills.rotating(forArea, lastDone: lastDone).prefix(drills).map {
            SlotPlan(
                exerciseID: $0.id, role: .mobility, sets: [2], repRange: RepRange(8, 8), restSeconds: 15,
                seconds: $0.timed ? ($0.seconds ?? 45) : nil, reason: drillReason)
        }
        // The lifts' muscles in order: through a Set the three stretches kept would change from one
        // launch to the next.
        var seen = Set<Muscle>()
        let muscles = lifts.flatMap(\.primaryMuscles).filter { seen.insert($0).inserted }
        let stretches = Drills.stretches(for: muscles, in: catalog).prefix(3)
        let stretchSlots = stretches.map {
            SlotPlan(exerciseID: $0.id, role: .stretch, sets: [1], repRange: RepRange(1, 1), restSeconds: 10, seconds: $0.seconds ?? 45)
        }
        return [testSlot].compactMap(\.self) + drillSlots + stretchSlots
            + lightWork(after: lifts, besides: Set(stretches.map(\.id)), lastDone: lastDone, catalog: catalog, availability: availability)
    }

    private static func lightWork(
        after lifts: [Exercise], besides stretches: Set<String>, lastDone: [String: Day], catalog: [Exercise], availability: Availability?
    ) -> [SlotPlan] {
        let pressing = lifts.contains { presses.contains($0.pattern) }
        guard pressing || lifts.contains(where: { pulls.contains($0.pattern) }) else { return [] }
        let wrists =
            pressing ? Drills.wristWork(in: catalog, availability: availability).filter { !stretches.contains($0.id) } : []
        let wrist = Drills.rotating(wrists, lastDone: lastDone).prefix(1)
        let bands = Drills.rotating(Drills.bandWork(in: catalog, availability: availability), lastDone: lastDone).prefix(2 - wrist.count)
        return bands.map {
            SlotPlan(exerciseID: $0.id, role: .mobility, sets: [1], repRange: RepRange(15, 15), restSeconds: 15, reason: bandWorkReason)
        }
            + wrist.map {
                SlotPlan(
                    exerciseID: $0.id, role: .mobility, sets: [1], repRange: RepRange(10, 10), restSeconds: 15,
                    seconds: $0.timed || $0.kind == .stretch ? ($0.seconds ?? 30) : nil, reason: wristReason)
            }
    }

    /// The block without its last moves, as many as it takes to fit `reserved` minutes (More mobile's,
    /// whose block is inside the session's time): light work goes first, then stretches, then drills.
    /// What it starts with, the test, always stays.
    static func trimmed(_ slots: [SlotPlan], to reserved: Int?) -> [SlotPlan] {
        guard let reserved else { return slots }
        var slots = slots
        while slots.count > 1, minutes(of: slots) > reserved { slots.removeLast() }
        return slots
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

    /// The longest a test takes: the hold, its minute and getting into it.
    static let testSeconds = seconds(sets: 1, hold: MobilityTest.longestHold, reps: 1)

    /// The minutes a block of `seconds` is said to take, rounded up: kept time never comes up short.
    public static func minutes(_ seconds: Int) -> Int { (max(0, seconds) + 59) / 60 }

    public static func minutes(of slots: [SlotPlan]) -> Int { minutes(seconds(of: slots)) }
}
