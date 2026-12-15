import ExerciseLibrary
import Foundation
import SystemCore

/// The rests a lift has taught, for its heavy sets and for the rest of its work: heavy fives and sets
/// of ten on the same lift don't need the same rest. Nil where it still rests what it starts at.
public struct LearnedRest: Hashable, Sendable {
    /// For sets of `RestHabits.heavyReps` or fewer.
    public var heavy: Int?
    /// For sets of more.
    public var lighter: Int?

    public init(heavy: Int? = nil, lighter: Int? = nil) {
        self.heavy = heavy
        self.lighter = lighter
    }

    /// The rest to plan for sets of `reps`.
    public func seconds(reps: Int) -> Int? { reps <= RestHabits.heavyReps ? heavy : lighter }
}

/// The rest each lift needs, from how the person does on it: shorter once they move on early and the
/// reps are still there, longer once a full rest isn't enough, always inside its role's range
/// (`RestRole.range`). A rest is long enough when a set comes close to the one before it (10 reps, then 8
/// or 9); waiting longer to match it exactly isn't worth the time, so resting long on its own changes
/// nothing. It's worked out from the whole history every time, like trust, so devices agree, and from
/// the first session, the assessment's included.
public enum RestHabits {
    /// Sets of this many reps or fewer learn apart from the rest. A session is one or the other by what
    /// its first work set asked, as the planner looks the rest up.
    public static let heavyReps = 5
    /// What a lift's rest grows by when a full one wasn't enough.
    static let step = 30
    /// Sets that must fall short after a full rest before it grows.
    static let shortSets = 2
    /// Rests needed before one shortens: a lift's three work sets.
    static let minimumRests = 2
    /// Sessions the evidence is gathered over. It starts again whenever the rest moves.
    static let window = 2
    /// The share of the set before's reps a set at the same weight keeps when its rest was enough.
    static let close = 0.8
    /// Less than this either way is the same rest: a step of the timer.
    static let margin = 15
    /// A set logged sooner than this after the one before wasn't rested for: sets logged together
    /// after the fact, which would otherwise teach a rest of nothing.
    static let shortest = 30
    /// A gap longer than this between two sets is a break, not a rest.
    static let longest = 15 * 60
    /// Sets more than this far apart are separate sessions, as `SessionRecord`s are split.
    static let sessionGap: TimeInterval = 3 * 3600

    /// What each lift's history has taught about its rest. Lifts still at the rest they start at are
    /// left out.
    public static func learned(history: [String: [LoggedSet]], catalog: ExerciseCatalog) -> [String: LearnedRest] {
        var learned: [String: LearnedRest] = [:]
        for (exerciseID, sets) in history {
            let rest = rest(sets, exercise: catalog.resolve(exerciseID))
            if rest != LearnedRest() { learned[exerciseID] = rest }
        }
        return learned
    }

    static func rest(_ sets: [LoggedSet], exercise: Exercise) -> LearnedRest {
        var sessions: [[LoggedSet]] = []
        for set in sets.sorted(by: { $0.date < $1.date }) where set.kind.countsAsWork && set.kind != .deload {
            if let last = sessions.last?.last, set.date.timeIntervalSince(last.date) <= sessionGap {
                sessions[sessions.count - 1].append(set)
            } else {
                sessions.append([set])
            }
        }
        let heavy = { (session: [LoggedSet]) in (session.first.map { $0.targetReps ?? $0.reps } ?? 0) <= heavyReps }
        return LearnedRest(
            heavy: settled(sessions.filter(heavy), exercise: exercise), lighter: settled(sessions.filter { !heavy($0) }, exercise: exercise))
    }

    /// One rest before a set: how long it was, and how the set went.
    private struct Taken {
        var seconds: Int
        /// The set came out as asked, and close to the one before.
        var held: Bool
        /// It missed by more than fatigue explains.
        var short: Bool
    }

    /// The rest after every session in turn, from where the lift starts; nil when that's where it still is.
    private static func settled(_ sessions: [[LoggedSet]], exercise: Exercise) -> Int? {
        let start = exercise.rest.hypertrophy
        let range = exercise.restRole.range(start: start)
        var rest = start
        var evidence: [[Taken]] = []
        for session in sessions {
            evidence = evidence.suffix(window - 1) + [taken(session, exercise: exercise)]
            let rests = evidence.flatMap(\.self)
            let held = rests.filter(\.held).map(\.seconds).sorted()
            var next = rest
            if rests.count(where: { $0.short && $0.seconds + margin >= rest }) >= shortSets {
                next = rest + step
            } else if rests.count >= minimumRests, 4 * held.count >= 3 * rests.count {
                // The median of the rests the sets held up on, up to the timer's next quarter-minute.
                let median = (held[(held.count - 1) / 2] + held[held.count / 2]) / 2
                let usual = (median + margin - 1) / margin * margin
                if usual + margin <= rest { next = usual }
            }
            next = min(range.upperBound, max(range.lowerBound, next))
            if next != rest {
                rest = next
                evidence = []
            }
        }
        return rest == start ? nil : rest
    }

    /// The rests between a session's work sets. While a weight is being found, only sets that kept it
    /// say anything about the rest between them.
    private static func taken(_ session: [LoggedSet], exercise: Exercise) -> [Taken] {
        zip(session, session.dropFirst()).compactMap { before, set in
            let sameLoad = abs(before.loadKg - set.loadKg) < 0.01
            guard before.kind != .repOut, sameLoad || (before.kind != .findingWeight && set.kind != .findingWeight) else { return nil }
            var timed = set
            if timed.restBeforeSeconds == nil { timed.restBeforeSeconds = Int(set.date.timeIntervalSince(before.date)) }
            let seconds = SetFatigue.rest(before: timed)
            guard seconds >= shortest, seconds <= longest else { return nil }
            let close = !sameLoad || Double(set.reps) >= close * Double(before.reps)
            return Taken(
                seconds: seconds, held: set.rating != .red && set.reps >= (set.targetReps ?? 0) && close,
                short: SetFatigue.fellShort(timed, after: before, exercise: exercise))
        }
    }
}
