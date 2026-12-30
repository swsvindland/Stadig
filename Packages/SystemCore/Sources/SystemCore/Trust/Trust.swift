import Foundation

/// One piece of evidence about how well a rating matched reality.
public struct CalibrationObservation: Hashable, Codable, Sendable {
    public enum Source: String, Codable, CaseIterable, Sendable {
        /// A rep-out to failure right after the rated set: the reserve is known, near enough.
        case repOut
        /// A later, heavier set showed more was left than claimed.
        case laterSet
        /// A deliberate push to check a rating.
        case verification
    }

    public var day: Day
    public var exerciseID: String
    public var rating: SetRating
    /// Reps of reserve beyond the claim. Positive: more was left than claimed (sandbagging).
    /// Negative: less was left (overconfident). Zero: the rating was right.
    public var error: Double
    public var source: Source
    /// Machines give unambiguous failure; free-weight evidence counts for less.
    public var tier: SafetyTier

    public init(day: Day, exerciseID: String, rating: SetRating, error: Double, source: Source, tier: SafetyTier) {
        self.day = day
        self.exerciseID = exerciseID
        self.rating = rating
        self.error = error
        self.source = source
        self.tier = tier
    }

    /// 1 when the rating was right, falling quickly as the miss grows. Errors are already measured
    /// beyond a rep of tolerance.
    public var accuracy: Double { exp(-abs(error) / 1.5) }

    /// How much this observation counts. A contradiction says more than a confirmation: the "0–2
    /// left" band is often right by chance. Machines give unambiguous failure; free weights count less.
    var weight: Double { (error == 0 ? 0.5 : 1.5) * (tier == .safeToFail ? 1 : 0.5) }
}

/// How far a person's colour ratings can be believed. It starts from training experience and
/// moves only on evidence: rising as estimates prove accurate, falling with sandbagging or
/// overconfidence, for novices and veterans alike. Machines calibrate it; free-weight ratings use it.
public struct TrustState: Hashable, Codable, Sendable {
    public var prior: Double
    public var observations: [CalibrationObservation]

    /// Pseudo-observations the prior is worth.
    static let priorStrength = 4.0
    static let biasPriorStrength = 3.0
    static let recency = 0.93
    static let kept = 40

    public init(prior: Double, observations: [CalibrationObservation] = []) {
        self.prior = clamp(prior, 0.05, 0.95)
        self.observations = observations
    }

    public init(experience: TrainingExperience) {
        self.init(prior: experience.startingTrust)
    }

    /// What an observation counts for by how many came after it: `recency` to that power, worked out once.
    private static let fading = (0..<kept).map { pow(recency, Double($0)) }

    /// Every observation with its weight, the latest counting most.
    private func eachWeighted(_ body: (CalibrationObservation, Double) -> Void) {
        for (i, observation) in observations.enumerated() {
            let since = observations.count - 1 - i
            body(observation, observation.weight * (since < Self.fading.count ? Self.fading[since] : pow(Self.recency, Double(since))))
        }
    }

    /// 0–1.
    public var score: Double {
        var total = 0.0
        var accurate = 0.0
        eachWeighted { observation, weight in
            total += weight
            accurate += weight * observation.accuracy
        }
        return (Self.priorStrength * prior + accurate) / (Self.priorStrength + total)
    }

    /// Reps of reserve the person systematically under- (positive) or over- (negative) states.
    public var bias: Double {
        var total = 0.0
        var sum = 0.0
        eachWeighted { observation, weight in
            total += weight
            sum += weight * observation.error
        }
        return sum / (Self.biasPriorStrength + total)
    }

    /// The score and the bias at one moment. Each goes over every observation, so whatever reads many
    /// sets takes one reading for all of them rather than asking again for each.
    public struct Reading: Sendable {
        public let score: Double
        public let bias: Double

        /// The reserve a rating stands for once this person's bias is allowed for.
        public func reserve(for rating: SetRating) -> Double {
            switch rating {
            case .red: 0
            case .orange: clamp(rating.nominalRIR + bias, 0, 6)
            case .green: clamp(rating.nominalRIR + bias, 1, 8)
            }
        }
    }

    public var reading: Reading { Reading(score: score, bias: bias) }

    /// The reserve a rating stands for once this person's bias is allowed for.
    public func reserve(for rating: SetRating) -> Double { reading.reserve(for: rating) }

    public var evidenceCount: Int { observations.count }

    /// Low trust leans on objective performance and pushes to verify.
    public var isLow: Bool { score < 0.5 }

    /// Experienced lifters may shorten the lifting assessment once ratings have proven themselves.
    public var provenAccurate: Bool { score >= 0.7 && observations.count >= 6 }

    public var label: String {
        switch score {
        case ..<0.35: "Still learning your ratings"
        case ..<0.55: "Getting to know your ratings"
        case ..<0.75: "Your ratings are mostly on the mark"
        default: "Your ratings are reliable"
        }
    }

    /// The tendency in plain words, once there's evidence of one.
    public var tendency: String? {
        guard observations.count >= 3 else { return nil }
        if bias >= 1.2 { return "You tend to have more reps left than you think." }
        if bias <= -1.2 { return "You tend to have fewer reps left than you think." }
        return "Your ratings match what you can do."
    }

    public mutating func record(_ new: [CalibrationObservation]) {
        observations.append(contentsOf: new)
        if observations.count > Self.kept { observations.removeFirst(observations.count - Self.kept) }
    }

    /// Records a whole history given newest first: each piece's observations are in the order they were
    /// made, and the pieces run backwards from the latest. Only the last few observations are kept, so
    /// this stops asking once it has them, where `record` for every piece in turn would work out years
    /// of evidence to throw it away.
    public mutating func record<Piece>(newestFirst pieces: some Sequence<Piece>, evidence: (Piece) -> [CalibrationObservation]) {
        var found: [[CalibrationObservation]] = []
        var count = 0
        for piece in pieces {
            guard count < Self.kept else { break }
            let new = evidence(piece)
            count += new.count
            found.append(new)
        }
        record(found.reversed().flatMap(\.self))
    }
}

public enum Calibration {
    /// Reps of slack before a rating counts as wrong: Epley is only good to about a rep.
    static let tolerance = 1.0

    /// Evidence from one exercise's sets in one session, in the order they were done.
    public static func observations(sets: [LoggedSet], exercise: some ExerciseTraits) -> [CalibrationObservation] {
        let work = sets.filter { $0.kind.countsAsWork && $0.reps > 0 }
        var result: [CalibrationObservation] = []
        for i in work.indices {
            let set = work[i]
            guard let rating = set.rating, rating != .red else { continue }
            let loadI = OneRepMax.effectiveLoad(set.loadKg, basis: exercise.loadBasis, bodyweightKg: set.bodyweightKg)
            guard loadI > 0 else { continue }
            var exact: Double?
            var lowerBound: Double?
            var slack = tolerance
            var source = CalibrationObservation.Source.laterSet
            for j in work.indices where j > i {
                let later = work[j]
                let loadJ = OneRepMax.effectiveLoad(later.loadKg, basis: exercise.loadBasis, bodyweightKg: later.bodyweightKg)
                guard loadJ >= loadI * 0.85, later.reps <= StrengthEstimator.maxUsefulReps else { continue }
                let capacityAtI = OneRepMax.repsToFailure(e1rm: OneRepMax.epley(loadJ, reps: later.reps), at: loadI)
                if later.reachedFailure, j - i <= 2, abs(loadJ / loadI - 1) <= 0.12 {
                    // The later set was tired by the ones between: each took its share, by how hard
                    // it was (as rated) and the rest after it.
                    var kept = 1.0
                    for k in (i + 1)...j {
                        let before = work[k - 1]
                        let reserve = before.rating?.nominalRIR ?? (before.reachedFailure ? 0 : 1)
                        kept *= 1 - SetFatigue.loss(reserve: reserve, restSeconds: SetFatigue.rest(before: work[k]), exercise: exercise)
                    }
                    exact = capacityAtI / kept - Double(set.reps)
                    // How much people tire varies, and tiring more looks just like overrating: a
                    // fifth of the fatigue reckoned is the benefit of the doubt, either way. More
                    // and an overconfident lifter is caught too slowly; none and someone who tires
                    // quickly is read as overconfident (the simulated users pin both sides).
                    slack = tolerance + (capacityAtI / kept - capacityAtI) / 5
                    source = later.kind == .repOut ? .repOut : .verification
                    break
                }
                let bound = capacityAtI - Double(set.reps)
                if bound > (lowerBound ?? -.infinity) {
                    lowerBound = bound
                    source = loadJ > loadI ? .verification : .laterSet
                }
            }
            let claim = rating.claimedReserve
            var error: Double?
            if let exact {
                if exact < claim.lowerBound - slack {
                    error = exact - claim.lowerBound
                } else if exact > claim.upperBound + slack {
                    error = exact - claim.upperBound
                } else {
                    error = 0
                }
            } else if let lowerBound, lowerBound > claim.upperBound + tolerance {
                error = lowerBound - claim.upperBound
            }
            if let error {
                result.append(
                    CalibrationObservation(
                        day: Day(set.date), exerciseID: set.exerciseID, rating: rating,
                        error: error, source: source, tier: exercise.safetyTier))
            }
        }
        return result
    }
}

/// When a set may be taken to failure, by safety tier, trust and setup.
public enum FailurePolicy {
    /// Failure sets are costly: a cap per session.
    public static func capPerSession(experience: TrainingExperience, assessment: Bool) -> Int {
        assessment ? (experience == .novice ? 2 : 3) : (experience == .novice ? 1 : 2)
    }

    /// Whether this exercise may be repped out today.
    public static func allowsRepOut(
        _ exercise: some ExerciseTraits, trust: TrustState, experience: TrainingExperience,
        hasSafeties: Bool
    ) -> Bool {
        switch exercise.safetyTier {
        case .safeToFail:
            return true
        case .failWithSetup:
            // Deadlifts can fail safely but cost a lot; racked lifts need pins.
            let earned = experience == .experienced || trust.score >= 0.7
            let setup = exercise.pattern == .hinge || hasSafeties
            return earned && setup
        case .neverToFailure:
            return false
        }
    }

    /// Low-trust lifters stop a free-weight rep-out at form breakdown, not the bar stopping.
    public static func stopAtFormBreakdown(_ exercise: some ExerciseTraits, trust: TrustState) -> Bool {
        exercise.safetyTier != .safeToFail && (trust.isLow || exercise.pattern == .hinge)
    }

    /// Whether a session should include a rep-out to check ratings: always in the assessment and
    /// check-in weeks, and regularly while trust is low.
    public static func wantsRepOut(trust: TrustState, assessment: Bool, checkIn: Bool, sessionIndexInWeek: Int) -> Bool {
        if assessment || checkIn { return true }
        if trust.isLow { return sessionIndexInWeek % 2 == 0 }
        return false
    }
}
