import Foundation
import SystemCore

/// A reminder of a moment in the running fast.
public struct FastReminder: Hashable, Sendable, Identifiable {
    /// How the id of each begins, and of nothing else that's sent.
    public static let idPrefix = "fast-"

    /// The fast, which of its milestones it is, and its time in seconds. The time is in it, so a changed goal or start replaces the
    /// notification. A phone finds what an earlier version of the app asked for by it, so it's never spelled another way.
    public var id: String
    public var milestone: FastMilestone
}

extension Fasting {
    /// The reminders wanted, soonest first: the running fast's milestones still to come, up to
    /// the next meal logged for later (``FoodLog/nextMeal(since:)``), which ends the fast at its time. Whoever asks looks first whether
    /// the person wants them (``MacroSettings/remindsOfFasts``) and has meal timing on.
    public static func reminders(_ fast: Fast, nextMeal: Date?, now: Date) -> [FastReminder] {
        let meal = nextMeal ?? .distantFuture
        return milestones(fast).enumerated().filter { $0.element.at > now && $0.element.at < meal }.map { index, milestone in
            // Whole seconds, in 64 bits: a phone's `Int` can be of 32, which are full in 2038.
            FastReminder(
                id: "\(FastReminder.idPrefix)\(fast.id.uuidString)-\(index)-\(Int64(milestone.at.timeIntervalSince1970))", milestone: milestone)
        }
    }

    /// When a running fast is over if nobody says anything more: at the next meal logged for later (``FoodLog/nextMeal(since:)``), or once
    /// it's forgotten, whichever is first. ``runs(_:entries:now:)`` says the same when the time comes. It's for what's shown with the app
    /// closed, where nobody asks that again.
    public static func overAt(_ fast: Fast, nextMeal: Date?) -> Date {
        // Ended by hand, by a clock that's ahead of this one: it runs until then here, and isn't forgotten. An end before the start, which
        // only a damaged backup has, is the start.
        if let end = fast.end {
            let hand = max(fast.start, end)
            return min(nextMeal ?? hand, hand)
        }
        let forgotten = fast.goalEnd.addingTimeInterval(forgottenAfterGoal)
        return min(nextMeal ?? forgotten, forgotten)
    }
}
