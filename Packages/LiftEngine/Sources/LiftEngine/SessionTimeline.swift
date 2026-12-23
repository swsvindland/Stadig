import Foundation
import SystemCore

/// When what's left of a session in progress should happen, from its plan: each exercise not yet
/// started and when the session is done. The iPad's scoreboard puts these beside the session's tape
/// ("Barbell Row 6:18", "Done by 6:48"). Each set costs what `SessionPlan.estimatedMinutes` gives
/// it, a superset's walk to the partner included, and mobility is left out of Done by as it is from
/// that, so the clock agrees with Today's "~57 min" before a set is done.
public struct SessionTimeline: Hashable, Sendable {
    /// When each exercise not yet started should start, by item id. A superset's partner starts
    /// with the exercise it's paired with. Mobility's drills have theirs, after everything before them.
    public var starts: [UUID: Date]
    /// When the last set should be done: the rest still to run, every open set with its rest, and
    /// none after the very last. Mobility is offered after the session's time, so it counts only
    /// once it's begun (`LiveSession.mobilityBegun`).
    public var doneBy: Date
}

extension PlannedItem {
    /// One open set's time: a warm-up a minute with its breather, a work set its reps (or its
    /// seconds) and the rest after it, a fast set its few reps and a shorter rest. Mobility's sets take what its block's estimate gives them
    /// (`MobilityBlock`), so its drills' times agree with the minutes the question before it says.
    func estimatedSeconds(of set: SetPrescription) -> (work: Int, rest: Int) {
        if set.kind == .warmup { return (60, 0) }
        if set.kind == .fast { return (set.targetReps * 3 + 15, FastSets.restSeconds) }
        if block == .cooldown { return (MobilityBlock.seconds(sets: 1, hold: seconds, reps: repRange.middle), 0) }
        // A styled set's parts are part of its work: the bursts or drops come before its rest.
        let parts = set.style.flatMap { style in set.parts.map { SetStyles.seconds(of: $0, style: style) } } ?? 0
        return ((seconds ?? (repRange.middle * 3 + 15)) + parts, rest.target)
    }

    /// Getting set up for a lift: loading the bar, finding the bench.
    static let setupSeconds = 45

    /// The rest after a set a superset partner's set follows: the walk over (`LiveSession.startRest`).
    static let partnerRestSeconds = 20

    /// How many of each superset member's work sets (in order, from the first) a partner's set
    /// follows, so they rest only the walk over: the session alternates the members, so each but the
    /// last has as many as the members after it have sets to answer them. `items` pairs each item with
    /// the sets still to count, all of them for a plan.
    static func partnered(_ items: [(item: PlannedItem, sets: [SetPrescription])]) -> [UUID: Int] {
        var counts: [UUID: Int] = [:]
        let grouped = Dictionary(grouping: items.filter { $0.item.supersetGroup != nil }) { $0.item.supersetGroup }
        for members in grouped.values {
            let work = members.map { $0.sets.count(where: \.kind.countsAsWork) }
            for (i, member) in members.enumerated().dropLast() {
                counts[member.item.id] = min(work[i], work[(i + 1)...].max() ?? 0)
            }
        }
        return counts
    }
}

extension LiveSession {
    /// What's left, timed from `now`. The sauna or steam room is left out, as it is from the plan's
    /// length: it's optional and comes at the end.
    public func timeline(now: Date) -> SessionTimeline {
        var clock = now
        if let rest, rest.endsAt > now { clock = rest.endsAt }
        var starts: [UUID: Date] = [:]
        var groupStarts: [Int: Date] = [:]
        var lastRest = 0
        // Mobility not yet begun is the extra after the session's time: its drills keep their places on
        // the clock, but its minutes come off Done by.
        let leavingOutMobility = !mobilityBegun
        var leftOut: TimeInterval = 0
        let open = items.filter { !$0.isDone && $0.plan.block != .recovery }
        // A pair with a set done is set up already: its partner's start costs nothing more.
        let setUp = Set(items.filter { !$0.sets.allSatisfy(\.isOpen) }.compactMap(\.plan.supersetGroup))
        var partnered = PlannedItem.partnered(open.map { ($0.plan, $0.sets.filter(\.isOpen).map(\.prescription)) })
        for item in open {
            let itemStart = clock
            var itemRest = lastRest
            if item.sets.allSatisfy(\.isOpen) {
                if let group = item.plan.supersetGroup, let start = groupStarts[group] {
                    starts[item.id] = start
                } else {
                    starts[item.id] = clock
                    if let group = item.plan.supersetGroup { groupStarts[group] = clock }
                    if item.plan.isStrength, !setUp.contains(item.plan.supersetGroup ?? -1) { clock += TimeInterval(PlannedItem.setupSeconds) }
                }
            }
            if let conditioning = item.plan.conditioning {
                clock += TimeInterval(conditioning.minutes * 60)
                itemRest = 0
            } else {
                for set in item.sets where set.isOpen {
                    var (work, rest) = item.plan.estimatedSeconds(of: set.prescription)
                    if set.prescription.kind.countsAsWork, let left = partnered[item.plan.id], left > 0 {
                        rest = min(rest, PlannedItem.partnerRestSeconds)
                        partnered[item.plan.id] = left - 1
                    }
                    clock += TimeInterval(work + rest)
                    itemRest = rest
                }
            }
            if leavingOutMobility, item.plan.block == .cooldown {
                leftOut += clock.timeIntervalSince(itemStart)
            } else {
                lastRest = itemRest
            }
        }
        return SessionTimeline(starts: starts, doneBy: clock - leftOut - TimeInterval(lastRest))
    }
}
