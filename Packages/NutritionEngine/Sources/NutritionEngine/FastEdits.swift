import Foundation
import SystemCore

// What a person can set about a fast, and what each edit makes of it. The apps and the bridge save what comes back, stamped with
// their own clock.

extension Fasting {
    /// The shortest goal the stepper sets: a night.
    public static let shortestGoal = 12.0

    /// How far the stepper moves a goal: an hour, and half a day from two days on.
    public static func goalStep(at hours: Double) -> Double { hours >= 48 ? 12 : 1 }

    /// The stepper's next goal up; nil at the longest.
    public static func goal(after hours: Double, longest: Double) -> Double? {
        StepControl.next(after: hours, by: goalStep(at: hours), from: shortestGoal, to: longest)
    }

    /// The stepper's next goal down; nil at the shortest. A goal over the longest comes down to it: one of 36 hours set before the
    /// person's weight fell too low for it is a day after one step.
    public static func goal(before hours: Double, longest: Double) -> Double? {
        StepControl.next(before: hours, by: goalStep(at: hours), from: shortestGoal, to: longest)
    }

    /// The earliest a fast running now can have started: the end of the last meal logged before
    /// now (a start before it would be ended by it at once), and at most a week back.
    public static func earliestStart(entries: [FoodEntry], now: Date) -> Date {
        let week = now.addingTimeInterval(-7 * 86_400)
        return max(week, MealTiming.lastMeal(before: now, entries: entries)?.end ?? week)
    }
}

extension FastSafety {
    /// Whether a goal this long needs the safety screen first: over a day, until it's been read once.
    public static func needsScreen(goalHours: Double, seen: Date?) -> Bool { goalHours > screenHours && seen == nil }

    /// The longest goal this person can set now: a day until the safety notes are read (or for
    /// someone fasts over a day aren't offered to), else a week.
    public static func longest(_ block: Block?, seen: Date?) -> Double {
        seen == nil ? min(screenHours, longest(block)) : longest(block)
    }

    /// The block at the weight the trend has, which one odd reading doesn't move, or at the last weigh-in while there's no trend yet.
    public static func block(profile: SharedProfile, trend: WeightTrend.Point?, latest: WeighIn?, today: Day) -> Block? {
        block(profile: profile, weightKg: trend?.trend ?? latest?.kg, today: today)
    }

    /// ``stopIf`` as a sentence, for the safety screen.
    public static var stopSentence: String {
        "Stop and eat if you're \(stopIf.map { $0.lowercased() }.joined(separator: ", "))."
    }
}

/// A fast started, ended, put back and changed. Each leaves the stamp alone but `started`, whose fast is new: whoever saves a change
/// stamps it.
public enum FastEdits {
    /// A fast toward a goal from `start`, or from the last meal's end. `entries` are the last week's.
    public static func started(id: UUID, goalHours: Double, from start: Date?, entries: [FoodEntry], longest: Double, now: Date) -> Fast {
        let from = start ?? Fasting.suggestedStart(entries: entries, now: now)
        return Fast(id: id, start: held(from, entries: entries, now: now), goalHours: held(goalHours, longest: longest), updatedAt: now)
    }

    /// The fast ended by hand, no earlier than it began. Only for one that's running, which the caller checks (``Fasting/active(_:)``):
    /// ending one twice moves its end. `end == nil` isn't that check, since a fast whose end is ahead of a clock set back still runs.
    public static func ended(_ fast: Fast, at end: Date) -> Fast {
        var fast = fast
        fast.end = max(fast.start, end)
        return fast
    }

    /// The fast running again: its end taken back.
    public static func running(_ fast: Fast) -> Fast {
        var fast = fast
        fast.end = nil
        return fast
    }

    /// A different goal or start. The start can't go back past the last meal logged before now: that meal would end the fast at once.
    /// Only for a fast that's running, as with ``ended(_:at:)``: the start of one that's over can be put after its end, and it reads as
    /// no hours at all.
    public static func changed(_ fast: Fast, goalHours: Double?, start: Date?, entries: [FoodEntry], longest: Double, now: Date) -> Fast {
        var fast = fast
        if let goalHours { fast.goalHours = held(goalHours, longest: longest) }
        if let start { fast.start = held(start, entries: entries, now: now) }
        return fast
    }

    /// No goal is over a week, whatever the caller says the longest is.
    private static func held(_ goalHours: Double, longest: Double) -> Double { min(max(1, goalHours), min(longest, Fasting.maxHours)) }

    private static func held(_ start: Date, entries: [FoodEntry], now: Date) -> Date {
        min(max(start, Fasting.earliestStart(entries: entries, now: now)), now)
    }
}
