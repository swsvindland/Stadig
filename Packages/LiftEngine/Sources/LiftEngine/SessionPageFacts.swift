import ExerciseLibrary
import SystemCore

// What the phone's session page says before any words: the exercise strip, the focused exercise's
// eyebrow and advice, its set list, the Next line and what each exercise's menu offers. iOS words
// them; the Android screens do in their own strings.

/// One slim ruler for each exercise, filled as its sets are done: where you are in the session.
public enum StripFacts {
    /// Up to this many exercises each has a ruler; past it the strip is one for the whole session.
    public static let rulersUpTo = 10

    public static func done(_ item: LiveItem) -> Double {
        if item.isDone { return 1 }
        guard !item.sets.isEmpty else { return item.conditioning != nil || item.heat != nil ? 1 : 0 }
        return Double(item.sets.filter { !$0.isOpen }.count) / Double(item.sets.count)
    }
}

/// The exercise in front of you: what it is and how to do it today.
public struct FocusFacts: Equatable, Sendable {
    /// An open styled set's, ahead of the pair or the block.
    public var style: SetStyle?
    public var superset: Bool
    public var block: SessionBlockKind
    /// The first primary muscle's label, for strength.
    public var muscle: String?
    /// The planned exercise's name after a swap.
    public var insteadOf: String?
    /// The slot's reason and note, else the cue, or on a fast set how to do it; nil while resting.
    public var advice: String?
    /// The drawing that opens how to do it, for a drill that has steps (`ExerciseGuide.still`); nil while resting, when the dock is tall.
    public var still: String?

    public init(
        style: SetStyle?, superset: Bool, block: SessionBlockKind, muscle: String?, insteadOf: String?, advice: String?, still: String?
    ) {
        self.style = style
        self.superset = superset
        self.block = block
        self.muscle = muscle
        self.insteadOf = insteadOf
        self.advice = advice
        self.still = still
    }

    public static func of(_ item: LiveItem, exercise: Exercise, catalog: ExerciseCatalog, resting: Bool) -> FocusFacts {
        let muscle = exercise.kind == .strength ? exercise.primaryMuscles.first?.label : nil
        // What to do today, or how to do it when the plan has nothing to say; on a fast set, what one is.
        let advice = resting ? nil : item.onFastSet ? FastSets.advice(exercise) : planAdvice(item) ?? (exercise.cue.isEmpty ? nil : exercise.cue)
        return FocusFacts(
            style: item.openStyle, superset: item.plan.supersetGroup != nil, block: item.plan.block, muscle: muscle,
            insteadOf: item.instead(catalog: catalog)?.name, advice: advice,
            still: resting ? nil : ExerciseGuide.still(of: exercise.id))
    }

    private static func planAdvice(_ item: LiveItem) -> String? {
        let lines = [item.plan.reason, item.plan.isStrength ? item.plan.note : nil].compactMap { $0 }.filter { !$0.isEmpty }
        return lines.isEmpty ? nil : lines.joined(separator: " ")
    }
}

/// The current exercise's sets: the warm-ups folded into one line, the done ones quiet with their
/// rating, the one in front of you marked now.
public struct SetListFacts: Equatable, Sendable {
    public enum State: Equatable, Sendable { case logged, skipped, now, upNext, open }

    public struct Row: Equatable, Sendable {
        /// The set's place in the exercise's sets.
        public var index: Int
        public var warmup: Bool
        public var fast: Bool
        /// Counted apart for warm-ups, for work and for fast sets, as `SetPosition` does.
        public var number: Int
        public var state: State
        /// The row's value as the page draws it (`SetLineFacts.value`): of what was done for a logged
        /// set, else of what's planned, read as the exercise it was done on.
        public var line: SetLineFacts
        /// An open rep-out: its reps read "8+".
        public var repOut: Bool
        public var rating: SetRating?
        /// A set logged on the exercise swapped out: its name.
        public var doneOn: String?
        public var style: SetStyle?
        /// Under the set now: the rest's message while resting, else the set's own; nil elsewhere.
        public var note: String?
        /// A logged set of strength opens for a correction.
        public var editable: Bool
        /// What an open set that isn't now wears; nil for the others.
        public var chip: SetChip?
    }

    /// A folded warm-up's short form: its reps, and its load in the unit when there is one.
    public struct Short: Equatable, Sendable {
        public var reps: Int
        public var amount: Double?
    }

    /// More than one warm-up and none of them now: one line.
    public var foldedWarmups: [Int]?
    /// Every warm-up is done (or skipped).
    public var warmupsDone: Bool
    /// One for each folded warm-up, as done else as planned; empty when they aren't folded.
    public var warmupShorts: [Short]
    /// The sets to draw: the folded warm-ups are left out.
    public var rows: [Row]

    public static func of(
        _ item: LiveItem, exercise: Exercise, catalog: ExerciseCatalog, unit: WeightUnit, current: Int?, message: String?, resting: Bool
    ) -> SetListFacts {
        let warmups = item.sets.indices.filter { item.sets[$0].prescription.kind == .warmup }
        let fold = warmups.count > 1 && !warmups.contains { $0 == current }
        let shorts =
            fold
            ? warmups.map { index -> Short in
                let set = item.sets[index]
                let kg = set.logged?.loadKg ?? set.prescription.loadKg
                return Short(
                    reps: set.logged?.reps ?? set.prescription.targetReps,
                    amount: SetLineFacts.shortAmount(loadKg: kg, exercise: exercise, unit: unit))
            } : []
        var rows: [Row] = []
        for (index, set) in item.sets.enumerated() where !(fold && set.prescription.kind == .warmup) {
            let position = SetPosition(index, in: item.sets)
            let isNow = current == index
            let editable = item.canCorrect(set)
            // One logged before a swap reads as the exercise it was done on.
            let doneOnExercise = editable ? set.logged.map { catalog.resolve($0.exerciseID) } : nil
            let rowExercise = doneOnExercise ?? exercise
            let state: State =
                set.logged != nil ? .logged : set.skipped ? .skipped : isNow ? (resting ? .upNext : .now) : .open
            let line =
                set.logged.map {
                    SetLineFacts.value(
                        loadKg: $0.loadKg, reps: $0.reps, seconds: $0.seconds, parts: $0.parts, style: $0.style, exercise: rowExercise, unit: unit)
                }
                ?? SetLineFacts.value(
                    loadKg: set.prescription.loadKg, reps: set.prescription.targetReps, seconds: set.prescription.seconds,
                    parts: set.prescription.parts, style: set.prescription.style, exercise: rowExercise, unit: unit)
            rows.append(
                Row(
                    index: index, warmup: position.isWarmup, fast: position.isFast, number: position.number, state: state, line: line,
                    repOut: set.logged == nil && set.prescription.kind == .repOut, rating: set.logged?.rating,
                    doneOn: doneOnExercise.flatMap { $0.id != item.exerciseID ? $0.name : nil },
                    style: set.logged?.style ?? set.prescription.style,
                    note: isNow ? (resting ? message : nil) ?? set.note : nil,
                    editable: editable,
                    chip: state == .open ? SetChip.of(set.prescription) : nil))
        }
        return SetListFacts(
            foldedWarmups: fold ? warmups : nil, warmupsDone: warmups.allSatisfy { !item.sets[$0].isOpen }, warmupShorts: shorts, rows: rows)
    }
}

extension LiveItem {
    /// What the plan had, for an exercise swapped in: "Instead of Bench Press".
    public func instead(catalog: ExerciseCatalog) -> Exercise? { plan.substitutedFor.map { catalog.resolve($0) } }
}

/// What a line says about an exercise that's still to do: the session's Next line, and a lift in today's session.
public enum ItemLine: Equatable, Sendable {
    /// `ConditioningPlan.summary`: what's next is never done yet.
    case conditioning(String)
    /// No work sets, or a mobility test, which isn't sets and reps: the block's label.
    case block(SessionBlockKind)
    /// `styled` is the engine's own words where "3 × 8" isn't all of it: `SetStyles.summary`'s, for a styled set counted as
    /// the two it stands for, and `FastSets.summary`'s before the session.
    case sets(count: Int, reps: Int, styled: String?, load: LoadReading?)
    case timed(count: Int, line: SetLineFacts)

    public static func of(_ item: LiveItem, exercise: Exercise, unit: WeightUnit) -> ItemLine {
        if let conditioning = item.plan.conditioning { return .conditioning(conditioning.summary) }
        let work = item.sets.filter(\.prescription.kind.countsAsWork)
        guard let first = work.first, item.mobilityTest == nil else { return .block(item.plan.block) }
        if item.plan.isStrength, !exercise.timed {
            // "3 × 8", or "2 × 12, then a drop set": a styled set counts as the two it stands for, as the tape and Today say.
            let styled = work.compactMap(\.prescription.style).first.map {
                SetStyles.summary(sets: work.reduce(0) { $0 + $1.prescription.volumeSets }, reps: "\(first.prescription.targetReps)", style: $0)
            }
            let load: LoadReading? =
                first.prescription.loadKg != nil && exercise.loadBasis != .none
                ? LoadReading(kg: first.prescription.loadKg, unit: unit, basis: exercise.loadBasis) : nil
            return .sets(count: work.count, reps: first.prescription.targetReps, styled: styled, load: load)
        }
        return .timed(count: work.count, line: SetLineFacts.prescribed(first.prescription, exercise: exercise, unit: unit))
    }

    /// A lift as today's plan has it: its work sets by the first one's reps and weight, and its fast ones after them.
    /// Nil for an item with no work sets.
    public static func planned(_ item: PlannedItem, exercise: Exercise, unit: WeightUnit) -> ItemLine? {
        let work = item.workSets
        guard let first = work.first else { return nil }
        if let seconds = first.seconds {
            return .timed(count: work.count, line: SetLineFacts(amount: .duration(seconds: seconds), parts: []))
        }
        let load: LoadReading? =
            first.loadKg != nil && exercise.loadBasis != .none ? LoadReading(kg: first.loadKg, unit: unit, basis: exercise.loadBasis) : nil
        let styled = work.compactMap(\.style).first.map {
            SetStyles.summary(sets: work.reduce(0) { $0 + $1.volumeSets }, reps: "\(first.targetReps)", style: $0)
        }
        let fast = item.fastSets.isEmpty ? nil : FastSets.summary("\(work.count) × \(first.targetReps)", fast: item.fastSets.count)
        return .sets(count: work.count, reps: first.targetReps, styled: styled ?? fast, load: load)
    }
}

/// What the other exercises' rows say about how far along each is.
public enum ItemProgress: Equatable, Sendable {
    case skipped
    /// `LiveItem.cardioLine`, the engine's own sentence.
    case conditioning(String)
    /// No work sets, or a mobility test: the block's label.
    case block(SessionBlockKind)
    /// Work sets done (logged or skipped) of all of them; warm-ups and fast sets aren't counted.
    case sets(done: Int, of: Int)

    public static func of(_ item: LiveItem, distance: DistanceUnit) -> ItemProgress {
        item.skipped ? .skipped : reached(item, distance: distance)
    }

    /// How far it got, skipped or not: iOS's outline has a mark for that beside the line.
    public static func reached(_ item: LiveItem, distance: DistanceUnit) -> ItemProgress {
        if let line = item.cardioLine(distance) { return .conditioning(line) }
        let work = item.sets.filter(\.prescription.kind.countsAsWork)
        if work.isEmpty || item.mobilityTest != nil { return .block(item.plan.block) }
        return .sets(done: work.filter { !$0.isOpen }.count, of: work.count)
    }
}

/// What an exercise's menu offers.
public struct ItemOptions: Equatable, Sendable {
    public var doNow: Bool
    public var swap: Bool
    public var addSet: Bool
    /// Loaded, untimed strength work on equipment that takes a step of its own.
    public var weightSteps: Bool
    public var split: Bool
    public var straighten: Bool
    public var skip: Bool

    public init(doNow: Bool, swap: Bool, addSet: Bool, weightSteps: Bool, split: Bool, straighten: Bool, skip: Bool) {
        self.doNow = doNow
        self.swap = swap
        self.addSet = addSet
        self.weightSteps = weightSteps
        self.split = split
        self.straighten = straighten
        self.skip = skip
    }

    /// `current`: the exercise in front of you, which doesn't offer to be done now.
    public static func of(_ index: Int, in live: LiveSession, current: Bool, catalog: ExerciseCatalog) -> ItemOptions {
        guard live.items.indices.contains(index) else {
            return ItemOptions(doNow: false, swap: false, addSet: false, weightSteps: false, split: false, straighten: false, skip: false)
        }
        let item = live.items[index]
        return ItemOptions(
            doNow: !item.isDone && !current, swap: item.plan.isStrength || (item.plan.conditioning != nil && item.takesSwap),
            addSet: item.takesMoreSets,
            weightSteps: item.plan.isStrength && GymIncrements.takesOwnStep(catalog.resolve(item.exerciseID)),
            split: live.canSplitSuperset(item: index), straighten: live.canStraightenSets(item: index), skip: !item.isDone)
    }
}
