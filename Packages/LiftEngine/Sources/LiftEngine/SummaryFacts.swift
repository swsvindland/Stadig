import ExerciseLibrary
import Foundation
import SystemCore

/// What the session summary says, as facts: what was lifted, which lifts and Strength moved, and by
/// how much. The screens choose the words and format the numbers; these decide what's shown.
public enum SummaryFacts {
    public enum LiftedUnit: String, Sendable { case tonnes = "t", kilograms = "kg", thousandPounds = "k lb", pounds = "lb" }

    public struct Lifted: Equatable, Sendable {
        public var amount: Double
        public var unit: LiftedUnit
        /// The most fraction digits it's shown to.
        public var digits: Int

        public init(amount: Double, unit: LiftedUnit, digits: Int) {
            self.amount = amount
            self.unit = unit
            self.digits = digits
        }
    }

    /// What was lifted: "6.9 t", or pounds in thousands past 10,000; nil for nothing lifted.
    public static func lifted(_ kg: Double, unit: WeightUnit) -> Lifted? {
        guard kg > 0 else { return nil }
        if unit == .kg {
            return kg >= 1000 ? Lifted(amount: kg / 1000, unit: .tonnes, digits: 1) : Lifted(amount: kg, unit: .kilograms, digits: 0)
        }
        let pounds = unit.fromKilograms(kg)
        return pounds >= 10000
            ? Lifted(amount: pounds / 1000, unit: .thousandPounds, digits: 1) : Lifted(amount: pounds, unit: .pounds, digits: 0)
    }

    /// `SessionTally.liftedChange` as a whole percent.
    public static func liftedChangePercent(_ change: Double?) -> Int? {
        change.map { Int(($0 * 100).rounded()) }
    }

    public struct Best: Equatable, Sendable {
        public var exerciseID: String
        /// What it scores ("Bench press") when it's the lift that score is measured by and no other
        /// lift in the list shares it; its own name otherwise.
        public var name: String
        /// The estimates in the unit, shown to one digit (`estimates`).
        public var before: Double
        public var after: Double
        /// The set that made it: its load in the unit (nil when the reps stand alone) and its reps.
        public var bestShortAmount: Double?
        public var bestReps: Int?

        public init(
            exerciseID: String, name: String, before: Double, after: Double, bestShortAmount: Double? = nil, bestReps: Int? = nil
        ) {
            self.exerciseID = exerciseID
            self.name = name
            self.before = before
            self.after = after
            self.bestShortAmount = bestShortAmount
            self.bestReps = bestReps
        }
    }

    /// New best estimates this session, with the set that made each. A lift is named as Progress
    /// names what it scores ("Bench press") when it's the lift that score is measured by, and by its
    /// own name otherwise, or when two would share the name.
    public static func moved(_ record: SessionRecord, analysis: LiftAnalysis, catalog: ExerciseCatalog, unit: WeightUnit) -> [Best] {
        let lifts = record.exercises.compactMap { log -> (best: Best, short: String?)? in
            let exercise = catalog.resolve(log.exerciseID)
            let bests = StrengthEstimator.sessionBests(analysis.history[log.exerciseID] ?? [], basis: exercise.loadBasis, trust: analysis.trust)
            guard bests.count >= 2, let last = bests.last, last.day == record.day else { return nil }
            let previous = bests.dropLast().map(\.e1rm).max() ?? 0
            guard last.e1rm > previous * 1.01 else { return nil }
            let best = log.sets.filter { $0.kind.countsAsWork }
                .max {
                    (StrengthEstimator.estimate($0, basis: exercise.loadBasis, trust: analysis.trust) ?? 0)
                        < (StrengthEstimator.estimate($1, basis: exercise.loadBasis, trust: analysis.trust) ?? 0)
                }
            let moves = estimates(from: previous, to: last.e1rm, unit: unit)
            return (
                Best(
                    exerciseID: log.exerciseID, name: exercise.name, before: moves.before, after: moves.after,
                    bestShortAmount: best.flatMap { SetLineFacts.shortAmount(loadKg: $0.loadKg, exercise: exercise, unit: unit) },
                    bestReps: best?.reps),
                exercise.strength.flatMap { $0.factor == 1 ? $0.category.label : nil }
            )
        }
        return lifts.map { lift in
            var named = lift.best
            if let short = lift.short, lifts.filter({ $0.short == short }).count == 1 { named.name = short }
            return named
        }
    }

    /// Two estimates as a gym loads them, to the half kilogram or the pound, as the exercise page's
    /// line is; to a tenth where that would make a move look like none (the screens show these to
    /// one digit at most).
    public static func estimates(from before: Double, to after: Double, unit: WeightUnit) -> (before: Double, after: Double) {
        let step = unit == .kg ? 0.5 : 1
        let was = (unit.fromKilograms(before) / step).rounded() * step
        let now = (unit.fromKilograms(after) / step).rounded() * step
        guard now > was else { return (unit.fromKilograms(before), unit.fromKilograms(after)) }
        return (was, now)
    }

    public struct StrengthMove: Equatable, Sendable {
        public var before: Int
        public var after: Int
        /// Its level now (`StrengthStandards.level`), and the points to the next one.
        public var level: String
        public var points: Int
        public var nextLevel: String
        public var lowerName: String
        public var lowerScore: Int
        public var upperName: String
        public var upperScore: Int
        /// Where `before` and `after` sit between the lower and upper scores, 0...1.
        public var fromFraction: Double
        public var toFraction: Double
    }

    /// Strength before the session and now, when it moved: its level, the one after, and where both
    /// sit between them.
    public static func strengthMove(before earlier: Double?, now: Double?) -> StrengthMove? {
        guard let earlier, let now else { return nil }
        let before = Int(earlier.rounded())
        let after = Int(now.rounded())
        guard after > before else { return nil }
        let lower = min(80, Int((Double(after) / 20).rounded(.down)) * 20)
        let upper = lower + 20
        let points = upper - after
        return StrengthMove(
            before: before, after: after, level: StrengthStandards.level(for: now), points: points,
            nextLevel: StrengthStandards.level(for: Double(upper)),
            lowerName: StrengthStandards.level(for: Double(max(lower, 1))), lowerScore: lower,
            upperName: StrengthStandards.level(for: Double(upper)), upperScore: upper,
            fromFraction: max(0, Double(before - lower) / 20), toFraction: min(1, Double(after - lower) / 20))
    }
}
