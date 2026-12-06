import Foundation
import SystemCore

/// The rests a person actually takes, where the sets after them hold up: what the plan's rest for a
/// lift moves toward. It only ever shortens a rest (one that runs long changes nothing), never below
/// the lift's floor, and it undoes itself: once shorter rests start costing reps, the plan goes back
/// to its own rest.
public enum RestHabits {
    /// Sessions of a lift looked at, newest first.
    static let sessions = 2
    /// Rests between two work sets needed before anything is learned.
    static let minimumRests = 3
    /// A set logged sooner than this after the one before wasn't rested for: sets logged together
    /// after the fact, which would otherwise teach a rest of nothing.
    static let shortest = 30
    /// A gap longer than this between two sets is a break, not a rest.
    static let longest = 15 * 60
    /// Sets more than this far apart are separate sessions, as `SessionRecord`s are split.
    static let sessionGap: TimeInterval = 3 * 3600

    /// The rest each lift has been taking, in seconds rounded up to the next 15, from the rests
    /// between its normal work sets in its last two sessions: at least three of them, three in four
    /// or more followed by a set on target (not missed, the reps there), and the median of those.
    /// Lifts without enough of that are left out.
    public static func learned(history: [String: [LoggedSet]]) -> [String: Int] {
        var learned: [String: Int] = [:]
        for (exerciseID, sets) in history {
            if let seconds = rest(sets) { learned[exerciseID] = seconds }
        }
        return learned
    }

    static func rest(_ sets: [LoggedSet]) -> Int? {
        // The history is oldest first, so two sessions are in its tail: no lift has 60 sets in two.
        let ordered = sets.suffix(60).sorted { $0.date < $1.date }
        var groups: [[LoggedSet]] = []
        for set in ordered {
            if let last = groups.last?.last, set.date.timeIntervalSince(last.date) <= sessionGap {
                groups[groups.count - 1].append(set)
            } else {
                groups.append([set])
            }
        }
        var rests: [(taken: Int, onTarget: Bool)] = []
        for group in groups.suffix(sessions) {
            for (before, set) in zip(group, group.dropFirst()) where before.kind == .working && set.kind == .working {
                var timed = set
                if timed.restBeforeSeconds == nil { timed.restBeforeSeconds = Int(set.date.timeIntervalSince(before.date)) }
                let taken = SetFatigue.rest(before: timed)
                guard taken >= shortest, taken <= longest else { continue }
                rests.append((taken, set.rating != .red && set.reps >= (set.targetReps ?? 0)))
            }
        }
        let ready = rests.filter(\.onTarget).map(\.taken).sorted()
        guard rests.count >= minimumRests, 4 * ready.count >= 3 * rests.count, !ready.isEmpty else { return nil }
        let median = ready.count % 2 == 1 ? ready[ready.count / 2] : (ready[ready.count / 2 - 1] + ready[ready.count / 2]) / 2
        return (median + 14) / 15 * 15
    }

    /// The rest to plan: the one learned when it's at least 15 seconds under the plan's, kept at the
    /// plan's minimum (heavy compounds' 2½ minutes, a heavy set's 2, an accessory's 45 seconds).
    public static func adjusted(_ plan: RestPlan, learned: Int?) -> RestPlan {
        guard let learned, learned + 15 <= plan.target else { return plan }
        var adjusted = plan
        adjusted.target = max(plan.minimum, learned)
        return adjusted
    }
}
