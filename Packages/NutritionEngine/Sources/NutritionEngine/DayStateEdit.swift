import Foundation
import SystemCore

/// Marking a day finished, partly logged or fasted, and taking the mark back.
public enum DayStateEdit {
    /// What a day can be marked: a day with food in it finished or partly logged, one with none a fast or not logged.
    public static func choices(hasEntries: Bool) -> [DayState] { hasEntries ? [.complete, .partial] : [.fasting, .partial] }

    /// Whether `day` is asked how complete it is: with food in it or a mark on it, and always once it's gone by, when an empty one was
    /// a fast or wasn't logged. An empty today isn't asked yet. A day to come never is: it can't be marked.
    public static func asks(about day: Day, today: Day, hasEntries: Bool, state: DayState?) -> Bool {
        day <= today && (hasEntries || state != nil || day < today)
    }

    /// What marking `day` does to the `stored` records, or taking its mark back with a nil `state`. Nil for a day to come: it isn't
    /// done, fasted or anything else yet. `delete` are the day's records now, of which two devices can each have made one; `save` is
    /// the one to write, under the first's id.
    ///
    /// A store ignores a save that's older than what it holds, a deletion included, so `save` is stamped `now` or past the latest
    /// of the day's records, whichever is later: one can be from a clock ahead of this one, or from this same moment. Its id is in
    /// `delete` too, so save it first, then delete the others, never `save.id`. Or delete them all, then stamp it again and save
    /// it, as the iPhone does; stamped by a clock at or behind one of the records, a mark is still lost that way.
    public static func change(
        to state: DayState?, on day: Day, today: Day, now: Date, stored: [DayStatus]
    ) -> (delete: [UUID], save: DayStatus?)? {
        guard day <= today else { return nil }
        let existing = stored.filter { $0.day == day }
        let latest = existing.map(\.updatedAt).max()
        let stamp = max(now, latest?.addingTimeInterval(0.001) ?? now)
        return (existing.map(\.id), state.map { DayStatus(id: existing.first?.id ?? UUID(), day: day, state: $0, updatedAt: stamp) })
    }
}
