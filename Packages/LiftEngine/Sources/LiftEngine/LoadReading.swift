import SystemCore

/// A load as it reads before any words: what kind it is and its number in the gym's unit.
public enum LoadReading: Equatable, Sendable {
    /// No load yet.
    case pickWeight
    /// Bodyweight-plus or assisted, at 0 kg or less.
    case bodyweight
    /// `LoadBasis.none`: nothing to say about it, though the set face still shows what was set.
    case unloaded(Double)
    case external(Double)
    case perHand(Double)
    /// Bodyweight plus this.
    case added(Double)
    case assisted(Double)

    /// A nil `kg` is checked first, whatever the basis. The number is `unit.fromKilograms(kg)`.
    public init(kg: Double?, unit: WeightUnit, basis: LoadBasis = .external) {
        guard let kg else {
            self = .pickWeight
            return
        }
        let value = unit.fromKilograms(kg)
        switch basis {
        case .bodyweightPlus: self = kg <= 0 ? .bodyweight : .added(value)
        case .assisted: self = kg <= 0 ? .bodyweight : .assisted(value)
        case .none: self = .unloaded(value)
        case .perHand: self = .perHand(value)
        case .external: self = .external(value)
        }
    }

    /// The number shown, in the unit, unrounded (each platform prints at most two decimals); nil for words alone.
    public var amount: Double? {
        switch self {
        case .pickWeight, .bodyweight: nil
        case .unloaded(let value), .external(let value), .perHand(let value), .added(let value), .assisted(let value): value
        }
    }
}

extension LoadBasis {
    /// Whether a set's face has a load on it: an exercise that takes none shows none, whatever weight its set carries.
    public var showsLoad: Bool { self != .none }
}

extension LoadReading {
    /// A set's load as its face shows it: nil for an exercise that takes none, decided before the weight is
    /// read, where `LoadReading` reads a missing weight first.
    public static func shown(kg: Double?, unit: WeightUnit, basis: LoadBasis) -> LoadReading? {
        basis.showsLoad ? LoadReading(kg: kg, unit: unit, basis: basis) : nil
    }
}
