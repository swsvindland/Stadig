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
    /// "Barbell · Squat", the line under a name; "Mobility drills · Band" for anything but a lift.
    public var kindLine: String {
        kind == .strength ? "\(equipment.label) · \(pattern.label)" : "\(kind.label) · \(equipment.label)"
    }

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
