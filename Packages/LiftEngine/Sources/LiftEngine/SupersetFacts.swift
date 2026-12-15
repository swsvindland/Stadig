import SystemCore

// What a superset is doing, for every screen that says it: how it starts, and where Next goes.

extension LiveSession {
    /// How a superset goes, said on either of its lifts while it's still warming up: the partner's
    /// warm-ups follow the first lift's, and nothing else on the page says so. Nil once its work has
    /// started, and for a lift on its own.
    public func supersetWarmupLine(item index: Int) -> String? {
        guard canSplitSuperset(item: index) else { return nil }
        let members = items.filter { $0.plan.supersetGroup == items[index].plan.supersetGroup && !$0.isDone }
        let warmup = { (set: LiveSet) in set.prescription.kind == .warmup }
        guard members.contains(where: { $0.sets.contains { warmup($0) && $0.isOpen } }),
            members.allSatisfy({ $0.sets.allSatisfy { warmup($0) || $0.isOpen } })
        else { return nil }
        // Pull-ups without added weight, say, have no warm-up of their own.
        return members.allSatisfy { $0.sets.contains(where: warmup) } ? "Warm up both, then alternate" : "Warm up, then alternate"
    }

    /// The advice to show with the set that's next. `message` is about the lift just done, so over to a
    /// superset's partner it's the wrong lift's ("aim for 5" under a set of 10): the next set's own
    /// note stands in, and the lift's advice is there, as its note, when the pair comes back to it.
    public var nextSetMessage: String? {
        guard let rest, let current, items[current.item].id != rest.itemID else { return message }
        return items[current.item].sets[current.set].note
    }

    /// The rest, in seconds, the set in front of you will be followed by, for a screen that says so
    /// ahead of it: a warm-up's breather, the switch to a superset's partner, or the lift's own. None
    /// after the session's last set.
    public var restAfterCurrentSet: Int {
        guard let current else { return 0 }
        var ahead = self
        ahead.items[current.item].sets[current.set].skipped = true
        ahead.startRest(after: current.item, set: current.set, now: updatedAt)
        return ahead.rest?.plan.target ?? 0
    }

    /// The exercise the session goes to after the one at `index` (the page's "Next"): where `current`
    /// will be once this one's next sets are done, so a superset's partner while the pair alternates.
    public func nextItem(after index: Int) -> Int? {
        guard items.indices.contains(index) else { return nil }
        var ahead = self
        while let set = ahead.items[index].nextSet {
            ahead.items[index].sets[set].skipped = true
            if let next = ahead.current?.item, next != index { return next }
        }
        return ahead.current?.item
    }
}
