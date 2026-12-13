import ExerciseLibrary
import SystemCore

/// What a set's line holds, before any words: its amount, and the bursts or drops after the first
/// set. iOS words it ("82.5 kg × 5", "45 kg × 12 → 35 × 8"), the Android screens in their own
/// strings. Nothing here is English.
public struct SetLineFacts: Equatable, Sendable {
    public enum Amount: Equatable, Sendable {
        /// A timed or non-strength set: "45 s".
        case duration(seconds: Int)
        /// Loaded by nothing: "8 reps".
        case reps(Int)
        /// "80 kg × 5".
        case load(LoadReading, reps: Int)
    }

    /// One burst or drop after the first set.
    public struct Part: Equatable, Sendable {
        public var reps: Int
        /// A drop's weight in the unit, nil for a burst.
        public var amount: Double?
        /// "about 8": the logger's guess, until it's changed.
        public var guess: Bool

        public init(reps: Int, amount: Double?, guess: Bool) {
            self.reps = reps
            self.amount = amount
            self.guess = guess
        }
    }

    public var amount: Amount
    /// After the first set; none for a straight set or one with none done.
    public var parts: [Part]

    public init(amount: Amount, parts: [Part]) {
        self.amount = amount
        self.parts = parts
    }

    /// A set as planned. A rest-pause or drop set goes on with its parts as planned.
    public static func prescribed(_ p: SetPrescription, exercise: Exercise, unit: WeightUnit) -> SetLineFacts {
        if let seconds = p.seconds, exercise.timed || exercise.kind != .strength {
            return SetLineFacts(amount: .duration(seconds: seconds), parts: [])
        }
        let after = parts(p.parts, style: p.style, unit: unit)
        if exercise.loadBasis == .none { return SetLineFacts(amount: .reps(p.targetReps), parts: after) }
        return SetLineFacts(amount: .load(LoadReading(kg: p.loadKg, unit: unit, basis: exercise.loadBasis), reps: p.targetReps), parts: after)
    }

    /// A set's first set alone, with no parts after it: what the Lock Screen and a rest's "Next" set
    /// large, where a drop set's whole line has no room.
    public static func firstSet(_ p: SetPrescription, exercise: Exercise, unit: WeightUnit) -> SetLineFacts {
        var first = p
        first.parts = nil
        return prescribed(first, exercise: exercise, unit: unit)
    }

    /// As `prescribed`, as it was done; with no parts done, the first set alone.
    public static func logged(_ s: LoggedSet, exercise: Exercise, unit: WeightUnit) -> SetLineFacts {
        if let seconds = s.seconds, exercise.timed || exercise.kind != .strength {
            return SetLineFacts(amount: .duration(seconds: seconds), parts: [])
        }
        let after = parts(s.parts, style: s.style, unit: unit)
        if exercise.loadBasis == .none { return SetLineFacts(amount: .reps(s.reps), parts: after) }
        return SetLineFacts(amount: .load(LoadReading(kg: s.loadKg, unit: unit, basis: exercise.loadBasis), reps: s.reps), parts: after)
    }

    /// What follows a rest-pause or drop set's first set: a burst's reps, or a drop's weight (a bare
    /// number in the gym's unit) and reps. Nothing for a straight set or one with no parts. The drops
    /// in `guessed` are the logger's guesses, until they're changed.
    public static func parts(_ parts: [SetPart]?, style: SetStyle?, unit: WeightUnit, guessed: Set<Int> = []) -> [Part] {
        guard let style, let parts, !parts.isEmpty else { return [] }
        switch style {
        case .restPause:
            return parts.map { Part(reps: $0.reps, amount: nil, guess: false) }
        case .dropSet:
            return parts.enumerated().map { index, part in
                Part(reps: part.reps, amount: unit.fromKilograms(part.loadKg), guess: guessed.contains(index))
            }
        }
    }

    /// A set row's value as the session page draws it: the reps alone when there's no load to show (none
    /// set yet, or an exercise loaded by nothing), and parts only after untimed strength work. A set's
    /// own line (`prescribed`, `logged`) is for the Next line and the lists, which say "Pick a weight".
    public static func value(
        loadKg: Double?, reps: Int, seconds: Int?, parts: [SetPart]?, style: SetStyle?, exercise: Exercise, unit: WeightUnit
    ) -> SetLineFacts {
        if let seconds, exercise.timed || exercise.kind != .strength {
            return SetLineFacts(amount: .duration(seconds: seconds), parts: [])
        }
        let amount: Amount =
            exercise.loadBasis == .none || loadKg == nil
            ? .reps(reps) : .load(LoadReading(kg: loadKg, unit: unit, basis: exercise.loadBasis), reps: reps)
        let after = exercise.kind == .strength && !exercise.timed ? Self.parts(parts, style: style, unit: unit) : []
        return SetLineFacts(amount: amount, parts: after)
    }

    /// The short form's amount (a row of warm-ups, "70×7"): the load in the unit, nil when the reps stand alone.
    public static func shortAmount(loadKg: Double?, exercise: Exercise, unit: WeightUnit) -> Double? {
        guard let loadKg, exercise.loadBasis != .none, loadKg > 0 else { return nil }
        return unit.fromKilograms(loadKg)
    }
}
