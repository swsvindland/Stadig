import SystemCore

// What the Library says about an exercise in a word or two, the same on every platform.

extension ExerciseKind {
    public var label: String {
        switch self {
        case .strength: "Strength"
        case .conditioning: "Conditioning"
        case .mobility: "Mobility drills"
        case .warmup: "Warm-ups"
        case .stretch: "Stretches"
        case .recovery: "Recovery"
        }
    }
}

extension Exercise {
    /// What it is, in a word: a lift's pattern, and anything else's kind.
    public var what: String { kind == .strength ? pattern.label : kind.label }

    /// "Barbell · Squat", the line under a name; "Mobility drills · Band" for anything but a lift.
    public var kindLine: String { kind == .strength ? "\(equipment.label) · \(what)" : "\(what) · \(equipment.label)" }

    /// The one-line cue, for an exercise with no steps: where there are any, they say how to do it.
    public var cueWithoutSteps: String? { cue.isEmpty || ExerciseGuide.of(id) != nil ? nil : cue }

    /// A muscle it works, and whether it's one of the main ones.
    public struct Worked: Hashable, Sendable {
        public var label: String
        public var primary: Bool
    }

    /// The muscles it works, heaviest share first; the main ones have a share of 1.
    public var worked: [Worked] {
        muscles.sorted { $0.weight > $1.weight }.map { Worked(label: $0.muscle.label, primary: $0.weight >= 1) }
    }

    /// The joints it loads, the most stressed first.
    public var jointsByStress: [JointLoad] { joints.sorted { $0.stress > $1.stress } }
}

/// What the library knows about an exercise that its page lists last: how a lift trains, or how long a set of anything else is held, and
/// what's true of any.
public struct LibraryFacts: Hashable, Sendable {
    public struct Lift: Hashable, Sendable {
        /// How far it may be pushed.
        public var failure: SafetyTier
        public var wholeBody: CostLevel
        public var local: CostLevel
        public var stimulus: CostLevel
        public var repsForSize: RepRange
        public var repsForStrength: RepRange
        public var restSeconds: Int
        /// The rest between heavy sets, when it's another. They start at the same rest as any for a compound; each learns its own from there.
        public var heavyRestSeconds: Int?
    }

    /// Nil for anything but a lift.
    public var lift: Lift?
    /// Nil for a lift, held or not, and for what's counted.
    public var eachSetSeconds: Int?
    public var oneSide: Bool
    public var aliases: [String]
    /// What it also loosens.
    public var helps: [MobilityTarget]

    public init(_ exercise: Exercise) {
        if exercise.kind == .strength {
            let (usual, heavy) = (exercise.rest.hypertrophy, exercise.rest.strength)
            lift = Lift(
                failure: exercise.safetyTier, wholeBody: CostLevel(exercise.fatigue.systemic), local: CostLevel(exercise.fatigue.local),
                stimulus: CostLevel(exercise.fatigue.stimulus), repsForSize: exercise.reps.hypertrophy, repsForStrength: exercise.reps.strength,
                restSeconds: usual, heavyRestSeconds: usual == heavy ? nil : heavy)
        } else {
            eachSetSeconds = exercise.seconds
        }
        oneSide = exercise.unilateral
        aliases = exercise.aliases
        helps = exercise.mobilityTargets
    }
}

/// What an exercise costs, or the stimulus it gives: a 0–1 tag in a word.
public enum CostLevel: String, Sendable {
    case low, moderate, high, veryHigh

    public init(_ value: Double) {
        self =
            switch value {
            case ..<0.25: .low
            case ..<0.5: .moderate
            case ..<0.75: .high
            default: .veryHigh
            }
    }

    public var label: String {
        switch self {
        case .low: "Low"
        case .moderate: "Moderate"
        case .high: "High"
        case .veryHigh: "Very high"
        }
    }
}
