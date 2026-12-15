import Foundation
import SystemCore

// How far along a session is, by the time its sets take rather than how many there are: a warm-up, a
// heavy set with two minutes' rest and twenty minutes of Zone 2 aren't each "one set". Each costs what
// `SessionPlan.estimatedMinutes` gives it, so halfway is half of Today's "~48 min".

extension LiveSession {
    /// 0 to 1, and 1 only once all the required work is done. Mobility and the sauna are offered after
    /// the session's time, so they don't hold it back. What's done keeps the cost it was planned at,
    /// so logging a set only ever moves this on.
    public var progress: Double {
        let required = items.filter { !$0.plan.block.isOptionalExtra }
        guard required.contains(where: { !$0.isDone }) else { return 1 }
        var partnered = PlannedItem.partnered(required.map { ($0.plan, $0.sets.map(\.asPlanned)) })
        var pairsSetUp = Set<Int>()
        var done = 0
        var total = 0
        // The rest after the very last set is nobody's: the session's over.
        var last = (rest: 0, done: false)
        for item in required {
            // Getting set up goes with the first set, once for a superset.
            let setUp = item.plan.supersetGroup.map { !pairsSetUp.insert($0).inserted } ?? false
            var setup = item.plan.isStrength && !setUp ? PlannedItem.setupSeconds : 0
            for set in item.sets {
                var seconds = setup
                setup = 0
                last = (0, item.skipped || !set.isOpen)
                if let conditioning = item.plan.conditioning {
                    seconds += conditioning.minutes * 60 / item.sets.count
                } else {
                    var (work, rest) = item.plan.estimatedSeconds(of: set.asPlanned)
                    if set.asPlanned.kind.countsAsWork, let left = partnered[item.plan.id], left > 0 {
                        rest = min(rest, PlannedItem.partnerRestSeconds)
                        partnered[item.plan.id] = left - 1
                    }
                    seconds += work + rest
                    last.rest = rest
                }
                total += seconds
                if last.done { done += seconds }
            }
        }
        total -= last.rest
        if last.done { done -= last.rest }
        // Never a rounded 100 with a set still to do.
        return total > 0 ? min(0.99, Double(done) / Double(total)) : 0
    }

    /// How far along the session is, as the whole percent the screens say ("42% done").
    public var percentDone: Int { Int((progress * 100).rounded()) }
}

extension LiveSet {
    /// The set as first prescribed, whatever a rating has made of it since.
    fileprivate var asPlanned: SetPrescription { planned ?? prescription }
}
