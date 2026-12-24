import Foundation
import SystemCore

/// Marking a day finished, partly logged or fasted, and taking the mark back.
public enum DayStateEdit {
    /// What a day can be marked: a day with food in it finished or partly logged, one with none a fast or not logged.
    public static func choices(hasEntries: Bool) -> [DayState] { hasEntries ? [.complete, .partial] : [.fasting, .partial] }

    /// What marking `day` does to the `stored` records, or taking its mark back with a nil `state`. Nil for a day to come: it isn't
    /// done, fasted or anything else yet. `delete` are the day's records now, of which two devices can each have made one; `save` is
    /// the one to write, under the first's id.
    ///
    /// Delete first, and stamp `save` (`updatedAt`) after that. It's under an id just deleted, and a store keeps a deletion over a
    /// save that's older than it.
    public static func change(to state: DayState?, on day: Day, today: Day, stored: [DayStatus]) -> (delete: [UUID], save: DayStatus?)? {
        guard day <= today else { return nil }
        let existing = stored.filter { $0.day == day }
        return (existing.map(\.id), state.map { DayStatus(id: existing.first?.id ?? UUID(), day: day, state: $0) })
    }
}
