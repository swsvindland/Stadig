import ExerciseLibrary
import Foundation
import SystemCore

/// Where rest-pause and drop sets go, and how their parts are worked out. A styled set replaces an
/// accessory's last two sets: the same work, in less time, on a hard week for exercises that are
/// safe to take to failure.
public enum SetStyles {
    /// Reps in reserve at or under which a week counts as hard.
    public static let hardWeekRIR = 1.5
    /// Bursts a rest-pause set plans, and the most one may log.
    public static let plannedBursts = 3
    public static let maxBursts = 4

    /// One strength slot of the day, as the rule sees it.
    public struct Candidate: Sendable {
        public var slotID: UUID
        public var block: SessionBlockKind
        public var role: SlotRole
        public var exercise: Exercise
        public var workSets: Int
        /// Work with reps logged for the exercise (`Progression.anchoringWork`): a weight to burst or drop from.
        public var hasHistory: Bool
        /// Below 1 while an injury ramp holds the load back.
        public var loadFactor: Double
        /// The slot is already a rep-out today.
        public var repOut: Bool

        public init(
            slotID: UUID, block: SessionBlockKind, role: SlotRole, exercise: Exercise, workSets: Int, hasHistory: Bool, loadFactor: Double,
            repOut: Bool
        ) {
            self.slotID = slotID
            self.block = block
            self.role = role
            self.exercise = exercise
            self.workSets = workSets
            self.hasHistory = hasHistory
            self.loadFactor = loadFactor
            self.repOut = repOut
        }
    }

    /// The day the slots sit in.
    public struct Circumstances: Sendable {
        public var targetRIR: Double
        public var experience: TrainingExperience
        public var settings: LiftSettings
        public var assessment: Bool
        public var deload: Bool
        public var checkIn: Bool
        public var reentry: Bool
        public var crunch: Bool
        public var light: Bool
        /// Rep-outs already planned today; they share the failure cap.
        public var repOuts: Int

        public init(
            targetRIR: Double, experience: TrainingExperience, settings: LiftSettings, assessment: Bool, deload: Bool, checkIn: Bool,
            reentry: Bool, crunch: Bool, light: Bool, repOuts: Int
        ) {
            self.targetRIR = targetRIR
            self.experience = experience
            self.settings = settings
            self.assessment = assessment
            self.deload = deload
            self.checkIn = checkIn
            self.reentry = reentry
            self.crunch = crunch
            self.light = light
            self.repOuts = repOuts
        }
    }

    /// The exercise's half of the rule: only work that is safe to fail, counted in reps, and loaded.
    /// Isolation work on a cable, machine or dumbbell takes a drop set (the load changes in a second);
    /// everything else takes rest-pause.
    public static func style(for exercise: Exercise) -> SetStyle? {
        guard exercise.safetyTier == .safeToFail, !exercise.timed, exercise.kind == .strength else { return nil }
        let quickToChange = [Equipment.cable, .machine, .dumbbell].contains(exercise.equipment)
        let loaded = exercise.loadBasis == .external || exercise.loadBasis == .perHand
        return !exercise.isCompound && quickToChange && loaded ? .dropSet : .restPause
    }

    /// The slots that get a style today, keyed by slot. Candidates come in session order; the cap
    /// (shared with rep-outs) goes to the latest, which are the ones that follow the most work.
    public static func plan(_ candidates: [Candidate], _ day: Circumstances) -> [UUID: SetStyle] {
        guard day.settings.plansSetStyles, day.experience != .novice, day.targetRIR <= hardWeekRIR,
            !(day.assessment || day.deload || day.checkIn || day.reentry || day.crunch || day.light)
        else { return [:] }
        let room = FailurePolicy.capPerSession(experience: day.experience, assessment: false) - day.repOuts
        guard room > 0 else { return [:] }
        let eligible = candidates.compactMap { candidate -> (UUID, SetStyle)? in
            guard candidate.block == .accessory, candidate.role == .accessory, !candidate.repOut, candidate.workSets >= 2,
                candidate.hasHistory, candidate.loadFactor >= 1, let style = style(for: candidate.exercise)
            else { return nil }
            return (candidate.slotID, style)
        }
        // A damaged backup can hold a slot twice.
        return Dictionary(eligible.suffix(room), uniquingKeysWith: { first, _ in first })
    }

    /// The rule for the Plan screens: each strength slot's style in each loading week of the block, by
    /// slot and then the week's index. A day's own circumstances (crunch mode, a head cold, an injury,
    /// a stand-in for missing equipment, its rep-outs) aren't known ahead, so it's planned as if there
    /// were none, with each slot's planned exercise; the day itself may still drop a style.
    public static func byWeek(
        _ day: PlannedDay, of mesocycle: Mesocycle, catalog: ExerciseCatalog, experience: TrainingExperience, settings: LiftSettings,
        history: [String: [LoggedSet]]
    ) -> [UUID: [Int: SetStyle]] {
        let block = mesocycle.block
        // In the order the session runs, as the planner sees it: the cap goes to the latest. Only
        // accessories are styled, so whether the session's length offers mobility changes nothing here.
        let slots = day.inSessionOrder(offeringMobility: settings.offersMobility).blocks.flatMap { planBlock in
            planBlock.slots.map { SessionPlanner.ResolvedSlot(block: planBlock.kind, slot: $0, exercise: catalog.resolve($0.exerciseID)) }
        }
        // The block's own kind is known ahead: an assessment or a minimum-dose block is never styled.
        let med = block.kind == .minimumEffective
        var styles: [UUID: [Int: SetStyle]] = [:]
        for week in 0..<block.countedLoadingWeeks {
            let candidates = SessionPlanner.styleCandidates(
                slots, week: week, med: med, life: LifeModeEffects(), history: history, repOuts: [])
            let circumstances = Circumstances(
                targetRIR: Progression.targetRIR(week: week, of: block.loadingWeeks), experience: experience, settings: settings,
                assessment: block.kind == .assessment, deload: false, checkIn: false, reentry: false, crunch: med, light: false, repOuts: 0)
            for (slotID, style) in plan(candidates, circumstances) { styles[slotID, default: [:]][week] = style }
        }
        return styles
    }

    /// The last two work sets become one styled set, with its parts. Fewer than two work sets are left alone.
    public static func styled(_ sets: [SetPrescription], style: SetStyle, increments: any LoadIncrements) -> [SetPrescription] {
        let work = sets.indices.filter { sets[$0].kind.countsAsWork }
        guard work.count >= 2, sets[work[work.count - 2]].loadKg != nil else { return sets }
        var result = sets
        result[work[work.count - 2]].style = style
        result[work[work.count - 2]] = withParts(result[work[work.count - 2]], increments: increments)
        result.remove(at: work[work.count - 1])
        return result
    }

    /// The parts worked out again from the set's load and target reps. With no increments (the gym
    /// isn't to hand) the drops keep their loads and only their reps are worked out again. A drop set
    /// with no lighter makeable step becomes rest-pause.
    public static func withParts(_ set: SetPrescription, increments: (any LoadIncrements)?) -> SetPrescription {
        var set = set
        // No weight yet (still being found) or no style: there is nothing to burst or drop from.
        guard let style = set.style, let top = set.loadKg else {
            set.parts = nil
            return set
        }
        switch style {
        case .restPause:
            set.parts = bursts(loadKg: top, reps: set.targetReps)
        case .dropSet:
            let loads =
                increments.map { dropLoads(from: top, increments: $0) }
                ?? (set.parts ?? []).map(\.loadKg).filter { $0 < top }
            if loads.isEmpty {
                set.style = .restPause
                set.parts = bursts(loadKg: top, reps: set.targetReps)
            } else {
                set.parts = loads.enumerated().map { index, load in
                    SetPart(loadKg: load, reps: dropGuess(topLoadKg: top, topReps: set.targetReps, dropLoadKg: load, index: index))
                }
            }
        }
        return set
    }

    private static func bursts(loadKg: Double, reps: Int) -> [SetPart] {
        Array(repeating: SetPart(loadKg: loadKg, reps: burstReps(firstSetReps: reps)), count: plannedBursts)
    }

    /// A burst after the first set is about a third of it, and never fewer than two: one rep isn't a burst.
    public static func burstReps(firstSetReps: Int) -> Int {
        max(2, Int((Double(firstSetReps) / 3).rounded()))
    }

    /// Each drop is about a quarter off, to a weight the gym can make; where that rounds back to the
    /// same weight, one step lighter. Stops where nothing lighter is left.
    public static func dropLoads(from loadKg: Double, increments: any LoadIncrements, count: Int = 2) -> [Double] {
        var loads: [Double] = []
        var previous = loadKg
        while loads.count < count {
            var next = increments.round(previous * 0.75, down: false)
            if next >= previous { next = increments.step(previous, direction: -1) }
            guard next > 0, next < previous else { break }
            loads.append(next)
            previous = next
        }
        return loads
    }

    /// Reps for a drop: about half the first set's at the same load, more as the weight comes off,
    /// and fewer with each drop as the muscle tires. This isn't `SetFatigue`: that model is fit to
    /// rests of a minute or more, and at the ten seconds a drop takes it says 18 reps after 12 at a
    /// 22% lighter weight.
    public static func dropGuess(topLoadKg: Double, topReps: Int, dropLoadKg: Double, index: Int) -> Int {
        guard topLoadKg > 0 else { return max(1, topReps) }
        let lighter = 1 - dropLoadKg / topLoadKg
        let reps = Double(topReps) * (0.5 + 0.6 * lighter) * pow(0.8, Double(index))
        return max(1, Int(reps.rounded()))
    }

    /// Each styled set back as two plain sets at its load and reps.
    public static func straight(_ sets: [SetPrescription]) -> [SetPrescription] {
        sets.flatMap { set -> [SetPrescription] in
            guard set.style != nil else { return [set] }
            var plain = set
            plain.style = nil
            plain.parts = nil
            return [plain, plain]
        }
    }

    /// What the parts take: a few seconds a rep, a short rest before each burst or a quicker change before each drop.
    public static func seconds(of parts: [SetPart], style: SetStyle) -> Int {
        let perPart = style == .restPause ? 15 : 10
        return parts.reduce(0) { $0 + perPart + $1.reps * 3 }
    }

    /// "1 × 12, then rest-pause".
    public static func summary(sets: Int, reps: String, style: SetStyle) -> String {
        "\(sets - 1) × \(reps), then \(style.phrase)"
    }

    /// Why the plan did it, with the time it saves said roughly.
    public static func why(style: SetStyle, week: Int, savedSeconds: Int) -> String {
        let time: String
        switch savedSeconds {
        case ..<45: time = "in less time"
        case ..<90: time = "in a minute less"
        default: time = "in \(Int((Double(savedSeconds) / 60).rounded())) minutes less"
        }
        return "Week \(week): \(style.phrase) in place of the last two sets, the same work \(time)."
    }
}
