import ExerciseLibrary
import Foundation
import SystemCore

// An exercise's page before any words: the person's record with it, the line and the range it's drawn
// over, and where the exercise stands in the plan. Each platform words and draws them.

/// The points to the next level: "7 to Intermediate". Nil from 100.
public struct LevelStep: Hashable, Sendable {
    public var points: Int
    public var level: String

    public init?(after score: Double) {
        let target = (score / 20).rounded(.down) * 20 + 20
        guard target <= 100 else { return nil }
        points = max(1, Int((target - score).rounded(.up)))
        level = StrengthStandards.level(for: target)
    }
}

/// What the exercise screen shows: the person's record with it and what's said about it, and the
/// substitutes in their gym.
public struct ExercisePage: Sendable {
    /// How the sentence about the line reads: up is good, down asks for care, level and one session are quiet.
    public enum Tone: String, Sendable { case good, caution, quiet }

    public struct Point: Hashable, Sendable {
        public var day: Day
        public var value: Double
    }

    public var record: ExerciseRecord
    public var sentence: String?
    public var tone: Tone
    public var score: Double?
    /// The estimate over bodyweight, only where it means something.
    public var bodyweightRatio: Double?
    /// The line in the gym's unit, and the range it's drawn over.
    public var points: [Point]
    public var domain: ClosedRange<Double>
    /// The days under the line: the first, the middle and the last. Empty for a single day.
    public var scale: [Day]
    /// Whether the last of them is today, and is said so.
    public var endsToday: Bool
    public var substitutes: [Exercise]

    /// One session is a point, not a line.
    public var drawsLine: Bool { points.count >= 2 }

    /// The days are the time zone's: a session late in the evening is another day's somewhere else.
    public init(_ exercise: Exercise, snapshot: LiftSnapshot, timeZone: TimeZone = .current) {
        let unit = snapshot.gym.unit
        let record = snapshot.record(for: exercise, timeZone: timeZone)
        self.record = record
        let sentence = record.trendSentence(unit: unit)
        self.sentence = sentence
        tone = Self.tone(record.movement?.kg, sentence: sentence)
        let strength = snapshot.analysis?.strength
        score = strength.flatMap { record.score(for: exercise, bodyweightKg: $0.bodyweightKg, sex: $0.sex) }
        // Only where it means something: a free-weight lift the standards know, loaded as the
        // standards are (the bar, or the body plus what's added).
        if let strength, strength.bodyweightKg > 0, exercise.strength != nil, [.external, .bodyweightPlus].contains(exercise.loadBasis),
            let current = record.current
        {
            bodyweightRatio = current / strength.bodyweightKg
        }
        let points = record.trend.map { Point(day: $0.day, value: unit.fromKilograms($0.e1rm)) }
        self.points = points
        let values = points.map(\.value)
        let low = values.min() ?? 0
        let high = values.max() ?? 1
        let pad = max((high - low) * 0.15, unit == .kg ? 1 : 2)
        domain = (low - pad)...(high + pad)
        if let first = record.trend.first, let last = record.trend.last, first.day != last.day {
            scale = [first.day, first.day.adding(days: first.day.days(until: last.day) / 2), last.day]
        } else {
            scale = []
        }
        endsToday = scale.last == snapshot.today
        substitutes = snapshot.swapCandidates(for: exercise.id, limit: 8)
    }

    /// A move too small for the sentence to say is level, whichever way it went.
    private static func tone(_ movedKg: Double?, sentence: String?) -> Tone {
        guard let movedKg, sentence?.hasPrefix("Level") == false else { return .quiet }
        return movedKg > 0 ? .good : .caution
    }
}

extension LiftSnapshot {
    /// The person's own history with an exercise.
    public func record(for exercise: Exercise, timeZone: TimeZone = .current) -> ExerciseRecord {
        ExerciseRecord.of(
            analysis?.history[exercise.id] ?? [], exercise: exercise, trust: analysis?.trust ?? TrustState(prior: 0.5), timeZone: timeZone)
    }
}

/// Where an exercise stands: its part in the block, set aside, and any injury's say.
public struct ExerciseStanding: Sendable {
    /// What an injury in force says about it.
    public struct Say: Hashable, Sendable {
        /// The period the injury is, which an override is saved on.
        public var periodID: UUID
        public var summary: String
        /// Ruled out for now; else allowed despite the injury.
        public var out: Bool
    }

    /// What its page's own button does.
    public enum Action: String, Sendable { case setAside, allowBack }

    /// Its part in the block: a main lift on any day comes before an accessory on another. Nil when it isn't in it.
    public var role: SlotRole?
    /// The block's days that have it.
    public var days: [String]
    public var aside: Bool
    /// The injuries that load it, or that it was taken out for by hand.
    public var injuries: [Say]
    /// Allow back when it's set aside; set aside for strength alone.
    public var action: Action?

    /// Set aside or an injury's say comes before the numbers; where it is in the block, after them.
    public var comesFirst: Bool { aside || !injuries.isEmpty }
    /// Whether there's anything to say of it at all.
    public var saysAnything: Bool { comesFirst || !days.isEmpty }

    public init(_ exercise: Exercise, block: Mesocycle?, settings: LiftSettings, lifeModes: [LifeModePeriod], today: Day) {
        let roles = Set(block?.days.flatMap(\.strengthSlots).filter { $0.exerciseID == exercise.id }.map(\.role) ?? [])
        role = if roles.contains(.main) { .main } else if roles.contains(.accessory) { .accessory } else { nil }
        days = block?.days.filter { $0.strengthSlots.contains { $0.exerciseID == exercise.id } }.map(\.name) ?? []
        let aside = settings.avoid.contains(exercise.id)
        self.aside = aside
        injuries = LiftReading.activeInjuries(lifeModes, today: today).compactMap { period in
            guard case .injury(let injury) = period.kind, injury.affects(exercise) || injury.removed.contains(exercise.id) else { return nil }
            return Say(periodID: period.id, summary: injury.summary, out: injury.excludes(exercise))
        }
        action = if aside { .allowBack } else if exercise.kind == .strength { .setAside } else { nil }
    }
}
