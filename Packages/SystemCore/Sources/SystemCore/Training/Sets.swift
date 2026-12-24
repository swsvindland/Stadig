import Foundation

/// The three-tap rating after every set. There is no numeric RPE: people misjudge effort anyway,
/// so true failure tests calibrate how far each person's colours can be believed.
public enum SetRating: String, CaseIterable, Codable, Sendable, Identifiable {
    /// Easy: three or more reps left.
    case green
    /// Just right: about zero to two reps left.
    case orange
    /// Missed the target reps.
    case red

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .green: "Easy"
        case .orange: "Just right"
        case .red: "Missed"
        }
    }

    public var detail: String {
        switch self {
        case .green: "3+ reps left"
        case .orange: "0–2 reps left"
        case .red: "Fell short"
        }
    }

    /// An SF Symbol name, so the rating never relies on colour alone.
    public var symbol: String {
        switch self {
        case .green: "chevron.up.circle.fill"
        case .orange: "checkmark.circle.fill"
        case .red: "xmark.circle.fill"
        }
    }

    /// Reps in reserve the rating stands for, before any calibration.
    public var nominalRIR: Double {
        switch self {
        case .green: 3
        case .orange: 1
        case .red: 0
        }
    }

    /// The reserve the rating claims, in reps. Green is open-ended.
    public var claimedReserve: ClosedRange<Double> {
        switch self {
        case .green: 3...30
        case .orange: 0...2
        case .red: 0...0
        }
    }
}

public enum SetKind: String, Codable, Sendable, CaseIterable {
    /// The sets before the work (LiftEngine's `Warmup`), up to and sometimes at its weight; they
    /// double as the warm-up in short sessions, are never rated and never count as work.
    case warmup
    case working
    /// Week one: "pick a weight you think you can do for 7", rated, adjusted until it's right.
    case findingWeight
    /// A controlled rep-out to genuine (or, for free weights, technical) failure.
    case repOut
    /// The reduced sets of a deload week.
    case deload
    /// A few light reps after a strength block's heavy sets, each as fast as it goes: practice at using
    /// every muscle at once. Easy on purpose, so it's never rated, never counts as work and never says
    /// anything about the weight to lift next.
    case fast

    /// A hard set: one that counts toward the week's volume, the estimates, records and the next
    /// session's weight. Warm-ups and fast sets are neither.
    public var countsAsWork: Bool { self != .warmup && self != .fast }

    /// How a stored set says its kind. A build from before fast sets fails a whole session on a kind it
    /// doesn't know, so a fast set is written as a warm-up, which every build leaves out of everything
    /// it works out, with `fast` beside it for the builds that know better.
    var stored: (kind: SetKind, fast: Bool?) { self == .fast ? (.warmup, true) : (self, nil) }

    init(stored: SetKind, fast: Bool?) { self = fast == true ? .fast : stored }

    public var label: String {
        switch self {
        case .warmup: "Warm-up"
        case .working: "Working"
        case .findingWeight: "Finding weight"
        case .repOut: "Rep-out"
        case .deload: "Deload"
        case .fast: "Fast"
        }
    }
}

/// One set as it happened. Loads are in kg and mean what the exercise's ``LoadBasis`` says.
public struct LoggedSet: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var exerciseID: String
    public var date: Date
    public var kind: SetKind {
        get { SetKind(stored: storedKind, fast: fast) }
        set { (storedKind, fast) = newValue.stored }
    }
    private var storedKind: SetKind
    private var fast: Bool?
    public var loadKg: Double
    public var reps: Int
    public var targetReps: Int?
    public var rating: SetRating?
    /// Body weight when it matters (bodyweight-plus and assisted exercises).
    public var bodyweightKg: Double?
    /// A rep-out stopped at form breakdown rather than the bar stopping.
    public var stoppedAtFormBreakdown: Bool
    /// Seconds rested before this set.
    public var restBeforeSeconds: Int?
    /// Heart rate at the end of the set, and how far it fell in the following minute.
    public var heartRatePeak: Double?
    public var heartRateDrop60: Double?
    /// Duration for timed work (holds, carries, conditioning intervals).
    public var seconds: Int?
    /// Rest-pause or a drop set. The set's own load, reps and rating are the first set's; `parts` are the rest.
    public var style: SetStyle?
    public var parts: [SetPart]?

    public init(
        id: UUID = UUID(), exerciseID: String, date: Date = Date(), kind: SetKind = .working, loadKg: Double,
        reps: Int, targetReps: Int? = nil, rating: SetRating? = nil, bodyweightKg: Double? = nil,
        stoppedAtFormBreakdown: Bool = false, restBeforeSeconds: Int? = nil, heartRatePeak: Double? = nil,
        heartRateDrop60: Double? = nil, seconds: Int? = nil,
        style: SetStyle? = nil, parts: [SetPart]? = nil
    ) {
        self.id = id
        self.exerciseID = exerciseID
        self.date = date
        (storedKind, fast) = kind.stored
        self.loadKg = loadKg
        self.reps = reps
        self.targetReps = targetReps
        self.rating = rating
        self.bodyweightKg = bodyweightKg
        self.stoppedAtFormBreakdown = stoppedAtFormBreakdown
        self.restBeforeSeconds = restBeforeSeconds
        self.heartRatePeak = heartRatePeak
        self.heartRateDrop60 = heartRateDrop60
        self.seconds = seconds
        self.style = style
        self.parts = parts
    }

    /// Whether the set reached failure: a rep-out, or a miss.
    public var reachedFailure: Bool { kind == .repOut || rating == .red }

    /// How many sets this counts as toward weekly volume: a styled set with parts is two, so the same
    /// muscle isn't credited for half the work. Warm-ups and fast sets count none.
    public var volumeSets: Int {
        guard kind.countsAsWork else { return 0 }
        return (parts?.isEmpty ?? true) ? 1 : 2
    }

    /// Everything moved, the first set and every part.
    public var liftedKg: Double {
        loadKg * Double(reps) + (parts ?? []).reduce(0) { $0 + $1.loadKg * Double($1.reps) }
    }
}

extension LoggedSet {
    private enum CodingKeys: String, CodingKey {
        case id, exerciseID, date, fast, loadKg, reps, targetReps, rating, bodyweightKg, stoppedAtFormBreakdown, restBeforeSeconds, heartRatePeak,
            heartRateDrop60, seconds, style, parts
        case storedKind = "kind"
    }

    // Older and newer builds read each other's synced sessions, so a style this build doesn't know
    // reads as none (the set still reads as its first set and parts) instead of failing the session.
    //
    // Its numbers are within what a set could be: they're multiplied and added up over years, and what a damaged backup holds past
    // that stopped the app at every launch. A body weight or a heart rate nobody has is as though it was never read.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        exerciseID = try c.decode(String.self, forKey: .exerciseID)
        date = try c.decode(Date.self, forKey: .date)
        storedKind = try c.decode(SetKind.self, forKey: .storedKind)
        fast = try c.decodeIfPresent(Bool.self, forKey: .fast)
        loadKg = SetPart.heldLoad(try c.decode(Double.self, forKey: .loadKg))
        reps = SetPart.heldReps(try c.decode(Int.self, forKey: .reps))
        targetReps = try c.decodeIfPresent(Int.self, forKey: .targetReps).map(SetPart.heldReps)
        rating = try c.decodeIfPresent(SetRating.self, forKey: .rating)
        bodyweightKg = BodyMeasurements.plausibleWeight(try c.decodeIfPresent(Double.self, forKey: .bodyweightKg))
        stoppedAtFormBreakdown = try c.decode(Bool.self, forKey: .stoppedAtFormBreakdown)
        restBeforeSeconds = try c.decodeIfPresent(Int.self, forKey: .restBeforeSeconds).map { clamp($0, 0, 100_000_000) }
        heartRatePeak = try c.decodeIfPresent(Double.self, forKey: .heartRatePeak).flatMap { (0...1_000).contains($0) ? $0 : nil }
        heartRateDrop60 = try c.decodeIfPresent(Double.self, forKey: .heartRateDrop60).flatMap { (-1_000...1_000).contains($0) ? $0 : nil }
        seconds = try c.decodeIfPresent(Int.self, forKey: .seconds).map { clamp($0, 0, 100_000_000) }
        style = try c.decodeIfPresent(String.self, forKey: .style).flatMap(SetStyle.init(rawValue:))
        parts = try c.decodeIfPresent([SetPart].self, forKey: .parts)
    }
}

/// The loads a gym can actually make for an exercise. The core never assumes plates or stacks;
/// the app passes its gym in.
public protocol LoadIncrements: Sendable {
    /// The nearest makeable load at or below (`down`) or nearest to the target, in kg.
    func round(_ kg: Double, down: Bool) -> Double
    /// The next makeable load above (`direction` > 0) or below the current one, in kg.
    func step(_ kg: Double, direction: Int) -> Double
}

/// Fixed steps from zero: enough for tests and for equipment with an even stack.
public struct FixedIncrements: LoadIncrements {
    public var stepKg: Double
    public var maxKg: Double?

    public init(stepKg: Double, maxKg: Double? = nil) {
        self.stepKg = stepKg
        self.maxKg = maxKg
    }

    public func round(_ kg: Double, down: Bool) -> Double {
        guard kg > 0 else { return 0 }
        let steps = kg / stepKg
        var value = (down ? (steps + 1e-9).rounded(.down) : steps.rounded()) * stepKg
        if let maxKg { value = min(value, maxKg) }
        return max(down ? 0 : stepKg, value)
    }

    public func step(_ kg: Double, direction: Int) -> Double {
        let current = round(kg, down: false)
        var next = current + Double(direction.signum()) * stepKg
        if let maxKg { next = min(next, maxKg) }
        return max(0, next)
    }
}

/// Estimated one-rep maxes.
public enum OneRepMax {
    /// Epley, counting reps in reserve as reps that could have been done. Beyond about 12 reps to
    /// failure the estimate grows loose; callers treat it as a trend, not a number to test.
    public static func epley(_ loadKg: Double, reps: Int, rir: Double = 0) -> Double {
        guard loadKg > 0, reps > 0 else { return 0 }
        let toFailure = Double(reps) + max(0, rir)
        return toFailure <= 1 ? loadKg : loadKg * (1 + toFailure / 30)
    }

    /// Reps doable to failure at a load, the inverse of ``epley(_:reps:rir:)``.
    public static func repsToFailure(e1rm: Double, at loadKg: Double) -> Double {
        guard loadKg > 0, e1rm > 0 else { return 0 }
        if loadKg >= e1rm { return loadKg > e1rm * 1.0001 ? 0 : 1 }
        return max(1, 30 * (e1rm / loadKg - 1))
    }

    /// The load for a number of reps with some left in reserve.
    public static func load(e1rm: Double, reps: Int, rir: Double) -> Double {
        let toFailure = Double(reps) + max(0, rir)
        return toFailure <= 1 ? e1rm : e1rm / (1 + toFailure / 30)
    }

    /// The load that counts for strength: the bar for external loads, the body plus or minus the
    /// added load for bodyweight and assisted work. Dumbbells count per hand.
    public static func effectiveLoad(_ loadKg: Double, basis: LoadBasis, bodyweightKg: Double?) -> Double {
        switch basis {
        case .external, .perHand: return loadKg
        case .bodyweightPlus: return (bodyweightKg ?? 0) + loadKg
        case .assisted: return max(0, (bodyweightKg ?? 0) - loadKg)
        case .none: return 0
        }
    }

    /// The logged load that produces an effective load (inverse of ``effectiveLoad``).
    public static func loggedLoad(forEffective effective: Double, basis: LoadBasis, bodyweightKg: Double?) -> Double {
        switch basis {
        case .external, .perHand, .none: return effective
        case .bodyweightPlus: return max(0, effective - (bodyweightKg ?? 0))
        case .assisted: return max(0, (bodyweightKg ?? 0) - effective)
        }
    }
}
