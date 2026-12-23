import ExerciseLibrary
import Foundation

// Looking at another exercise mid-session: the page shows the one in front of you until another is
// opened, and goes back by itself once the session moves. Looking changes nothing in the session, so
// the rest, the Watch and the Live Activity never hear of it.

/// Which exercise the session's page shows. It's the screen's own, never saved or sent: closing the
/// session and opening it again follows the session.
public struct SessionLook: Equatable, Sendable {
    /// The exercise opened, and the session as it stood: the look lasts while that still holds.
    private struct Opened: Equatable, Sendable {
        var session: UUID
        var item: LiveItem.ID
        var itemDone: Bool
        /// The exercise in front of you then.
        var followed: LiveItem.ID?
        /// The sets logged or skipped by then.
        var closedSets: Set<LiveSet.ID>
    }

    private var opened: Opened?

    public init() {}

    /// Opens an exercise in place of the one in front of you; opening that one is going back to it.
    public mutating func open(_ index: Int, in live: LiveSession) {
        guard live.items.indices.contains(index), index != Self.followed(in: live) else {
            opened = nil
            return
        }
        let item = live.items[index]
        opened = Opened(
            session: live.id, item: item.id, itemDone: item.isDone, followed: Self.followed(in: live).map { live.items[$0].id },
            closedSets: Self.closedSets(live))
    }

    /// Back to the exercise in front of you.
    public mutating func close() { opened = nil }

    /// The exercise being looked at in place of the one in front of you, or nil when the page follows
    /// the session. It goes back to following once a set is logged, undone or skipped (here or on the
    /// Watch), another exercise comes to the front, or the one looked at is finished, skipped or gone.
    /// Correcting a set, a rest running out and adding or swapping on the exercise itself don't.
    public func away(in live: LiveSession) -> Int? {
        guard let opened, opened.session == live.id, let index = live.items.firstIndex(where: { $0.id == opened.item }),
            let followed = Self.followed(in: live), followed != index, live.items[followed].id == opened.followed,
            !live.items[index].isDone || opened.itemDone, Self.closedSets(live) == opened.closedSets
        else { return nil }
        return index
    }

    /// The exercise the page shows: the one looked at, else the one in front of you. Nil only for a
    /// session with no exercises.
    public func shown(in live: LiveSession) -> Int? { away(in: live) ?? Self.followed(in: live) }

    /// The exercise in front of you, or the last once every set is done.
    public static func followed(in live: LiveSession) -> Int? { live.current?.item ?? live.items.indices.last }

    private static func closedSets(_ live: LiveSession) -> Set<LiveSet.ID> {
        Set(live.items.lazy.flatMap(\.sets).filter { !$0.isOpen }.map(\.id))
    }
}

/// What the page says about doing the exercise looked at now, by the rule its row's menu follows
/// (`ItemOptions.doNow`) and what "Do this now" (`LiveSession.doNext`) would then bring up.
public enum DoNowOffer: Equatable, Sendable {
    /// It can be. `with`: the superset partners that come forward too; `first`: the partner whose set
    /// comes before its own, when one does.
    case ready(with: [Int], first: Int?)
    /// The superset under way already alternates to it, so doing it now would change nothing.
    case alternates(with: [Int])
    case done
    case skipped

    /// Nil for the exercise in front of you.
    public static func of(_ index: Int, in live: LiveSession, catalog: ExerciseCatalog) -> DoNowOffer? {
        guard live.items.indices.contains(index), let current = live.current?.item ?? live.items.indices.last else { return nil }
        let item = live.items[index]
        guard ItemOptions.of(index, in: live, current: live.current?.item == index, catalog: catalog).doNow else {
            return item.skipped ? .skipped : item.isDone ? .done : nil
        }
        let partners = live.items.indices.filter {
            $0 != index && item.plan.supersetGroup != nil && live.items[$0].plan.supersetGroup == item.plan.supersetGroup && !live.items[$0].isDone
        }
        // Done on a copy, so the answer is always what the button does.
        var after = live
        after.doNext(item: index)
        guard let next = after.current.map({ after.items[$0.item].id }), next != item.id else { return .ready(with: partners, first: nil) }
        if next == live.items[current].id { return .alternates(with: partners) }
        return .ready(with: partners, first: partners.first { live.items[$0].id == next })
    }
}

extension DoNowOffer {
    /// What's said under the button, or in its place.
    public func words(for index: Int, in live: LiveSession, catalog: ExerciseCatalog) -> String {
        func name(_ index: Int) -> String { catalog.resolve(live.items[index].exerciseID).name }
        let item = live.items[index]
        switch self {
        case .ready(let partners, let first):
            guard let current = live.current?.item else { return "" }
            if partners.isEmpty { return "\(name(current)) waits until it's done." }
            let pair = partners.map(name).formatted(.list(type: .and))
            let order = first.map { partners.count == 1 ? ", which goes first" : ". \(name($0)) goes first" } ?? ""
            return "A superset with \(pair)\(order). \(name(current)) waits until they're done."
        case .alternates(let partners):
            return "A superset with \(partners.map(name).formatted(.list(type: .and))). You alternate, so it comes up by itself."
        case .done:
            if let result = item.mobility { return "Done: \(result.words)." }
            return item.sets.contains(where: item.canCorrect) ? "Done. Tap a set to correct it." : "Done."
        case .skipped:
            return item.takesMoreSets ? "Skipped. To do it after all, add a set from its menu." : "Skipped."
        }
    }
}
