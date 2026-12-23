import ExerciseLibrary
import Foundation
import SystemCore

/// A strength block's fast sets: after the day's first main lift, two light sets of three, each rep as
/// fast as it goes. Strength is partly practice at using all the muscle there is, and a light bar moved
/// as fast as it goes practises that at little cost. They aren't work (`SetKind.fast`): nothing learns
/// from them, so everything here is about when they're worth doing and what's on the bar.
public enum FastSets {
    static let count = 2
    static let reps = 3
    /// The share of the estimated one-rep max on the bar: light enough to move fast, heavy enough to push against.
    static let share = 0.7
    /// Between them and after them. A breather, not a recovery: three easy reps take little out of anyone.
    public static let restSeconds = 90
    /// What three reps at that weight leave, as a warm-up says it: far more than anyone counts.
    static let reserve = 5.0

    /// Whether a fast rep makes sense on a lift: a compound with weight on it, trained for strength in low
    /// reps. Not bodyweight, where there's nothing to take off, nor a swing, which is fast already.
    static func suits(_ exercise: Exercise) -> Bool {
        exercise.kind == .strength && exercise.isCompound && !exercise.timed && [.external, .perHand].contains(exercise.loadBasis)
            && exercise.reps.strength.upper <= 8
    }

    /// What a block plans for a day's first main lift. None for someone new to lifting: every session
    /// teaches them the lift already, and they've no estimate worth taking a share of.
    static func planned(for exercise: Exercise, experience: TrainingExperience) -> Int? {
        experience != .novice && suits(exercise) ? count : nil
    }

    /// The sets today, after `work`: none unless the lift has a weight it's known at and room under
    /// today's lightest set. Always lighter than that set, so what comes after the work is never more of it.
    static func sets(
        _ count: Int, after work: ExercisePrescription, exercise: Exercise, increments: any LoadIncrements, bodyweightKg: Double?
    ) -> [SetPrescription] {
        guard suits(exercise), work.sets.allSatisfy({ $0.kind == .working }), let e1rm = work.e1rm,
            let lightest = work.sets.compactMap(\.loadKg).min(),
            let load = load(
                OneRepMax.loggedLoad(forEffective: e1rm * share, basis: exercise.loadBasis, bodyweightKg: bodyweightKg), under: lightest,
                increments: increments)
        else { return [] }
        return Array(repeating: SetPrescription(kind: .fast, loadKg: load, targetReps: reps, targetRIR: reserve), count: count)
    }

    /// `kg` as the gym can load it, or the next weight under `lightest` where that isn't lighter; nil when nothing is.
    static func load(_ kg: Double, under lightest: Double, increments: any LoadIncrements) -> Double? {
        let rounded = increments.round(kg, down: false)
        let load = rounded < lightest ? rounded : increments.step(lightest, direction: -1)
        return load > 0 && load < lightest ? load : nil
    }

    /// "3 × 5, then 2 fast": a lift's sets in a line, its fast ones after.
    public static func summary(_ sets: String, fast: Int) -> String { fast > 0 ? "\(sets), then \(fast) fast" : sets }

    /// "Then 2 fast sets of 3", under a lift in the program; nil for a lift without any.
    public static func line(_ slot: SlotPlan) -> String? { slot.fastSets.map { "Then \($0) fast sets of \(reps)" } }

    /// How to do them, said when one is in front of you.
    public static func advice(_ exercise: Exercise) -> String {
        "Fast sets: lift the \(exercise.equipment.needsLoadedBar ? "bar" : "weight") as fast as you can with good form. They should feel easy. "
            + "They teach your body to use all its strength at once, and don't count as hard sets."
    }
}

extension PlannedDay {
    /// The day without its fast sets: a session too short for them, or a day they don't belong on.
    func withoutFastSets() -> PlannedDay {
        var day = self
        for b in day.blocks.indices {
            for s in day.blocks[b].slots.indices { day.blocks[b].slots[s].fastSets = nil }
        }
        return day
    }
}

extension PlannedItem {
    public var fastSets: [SetPrescription] { sets.filter { $0.kind == .fast } }
}

extension LiveItem {
    /// Whether the set in front of you is a fast one, so the page says how to do it and not the lift's advice.
    public var onFastSet: Bool { nextSet.map { sets[$0].prescription.kind == .fast } ?? false }

    /// Fast sets still to come stay lighter than every work set done: a day that went lighter than
    /// planned takes them down with it. From what was planned each time, so a correction or an undo
    /// brings them back.
    mutating func keepFastSetsLight(_ environment: SessionEnvironment) {
        guard let lightest = loggedSets.filter({ $0.kind.countsAsWork && $0.exerciseID == exerciseID }).map(\.loadKg).min() else { return }
        let increments = environment.increments(for: environment.catalog.resolve(exerciseID))
        for index in sets.indices where sets[index].isOpen && sets[index].prescription.kind == .fast {
            guard let planned = (sets[index].planned ?? sets[index].prescription).loadKg else { continue }
            sets[index].prescription.loadKg = FastSets.load(planned, under: lightest, increments: increments) ?? lightest
        }
    }

    /// Where one more work set goes: before the fast sets still to do, which follow the work.
    var placeForAnotherSet: Int { sets.firstIndex { $0.isOpen && $0.prescription.kind == .fast } ?? sets.count }
}

extension Builder {
    /// The block's main lifts stop further from failure, and its days' first ones end in fast sets.
    /// Neither is for the weeks that find weights, nor for a minimum dose.
    var trainsStrength: Bool { focus == .strength && [.standard, .neutral].contains(input.kind) }

    /// The block's "Why?" on both: how far the main lifts stop from failure, and what the fast sets are for.
    func strengthReasons(_ days: [PlannedDay]) -> [String] {
        guard trainsStrength else { return [] }
        let first = Progression.strengthRIR(week: 0, of: input.loadingWeeks).formatted()
        let last = Progression.strengthRIR(week: input.loadingWeeks - 1, of: input.loadingWeeks).formatted()
        let short = first == last ? "\(first) reps short of failure" : "\(first) reps short of failure at first and \(last) at the end"
        let effort =
            "The main lifts stop about \(short), since strength comes more from heavy reps that move well than from going to failure; "
            + "the accessories still go close to it, for size."
        let fast =
            "A day's first main lift ends in two fast sets of three, lighter and lifted as fast as you can with good form: "
            + "they teach your body to use all its strength at once, and don't count as hard sets."
        return days.contains { $0.strengthSlots.contains { $0.fastSets != nil } } ? [effort, fast] : [effort]
    }

    /// The main lifts with the day's fast sets on its first: what the day has, or in a block that gives
    /// them, what the lift takes. None in a short session: its lifts are paired, or there's no time.
    func withFastSets(_ main: [SlotPlan], short: Bool) -> [SlotPlan] {
        var main = main
        for i in main.indices {
            main[i].fastSets =
                i > 0 || short
                ? nil
                : givesFastSets
                    ? FastSets.planned(for: input.catalog.resolve(main[i].exerciseID), experience: input.profile.experience) : main[i].fastSets
        }
        return main
    }

    /// What a day's fast sets add to it.
    static func fastSeconds(_ slots: [SlotPlan]) -> Int {
        slots.reduce(0) { $0 + ($1.fastSets ?? 0) * (FastSets.reps * 3 + 15 + FastSets.restSeconds) }
    }

    /// A day fitted so the lifts in `keeping` have their place, with its fast sets only where they cost
    /// those lifts nothing: a lift the week would go without, or would do for fewer sets, is worth more.
    func fitTimeKeeping(_ day: PlannedDay, minutes: Int, ceiling: Int, allowance: Double, keeping: Set<UUID>, partner: PartnerSource) -> PlannedDay {
        let fitted = fitTime(day, minutes: minutes, ceiling: ceiling, allowance: allowance, keeping: keeping, partner: partner)
        guard fitted.strengthSlots.contains(where: { $0.fastSets != nil }) else { return fitted }
        var plain = self
        plain.givesFastSets = false
        let without = plain.fitTime(
            day.withoutFastSets(), minutes: minutes, ceiling: ceiling, allowance: allowance, keeping: keeping, partner: partner)
        let sets = { (day: PlannedDay) in day.strengthSlots.filter { keeping.contains($0.id) }.reduce(0) { $0 + $1.sets(week: 0) } }
        return sets(fitted) >= sets(without) && fitted.overflow.count <= without.overflow.count ? fitted : without
    }
}
