import Foundation

/// How an edit, its Undo and a delete taken back are saved, so the store keeps each over the copy it
/// replaces and a food never forgets when it first went in.
public enum EntryEdits {
    /// Edits ready to save, each stamped past its copy in `stored` and keeping when that was first logged.
    public static func edited(_ edits: [FoodEntry], over stored: [FoodEntry], at now: Date, calendar: Calendar) -> [FoodEntry] {
        let ids = Set(edits.map(\.id))
        let before = Dictionary(stored.lazy.filter { ids.contains($0.id) }.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return edits.map { edit in (before[edit.id] ?? edit).edited(at: now, calendar: calendar) { $0 = edit } }
    }

    /// Entries back as they were before an edit, each on the day it was on, stamped now.
    public static func restored(_ versions: [FoodEntry], over stored: [FoodEntry], at now: Date, calendar: Calendar) -> [FoodEntry] {
        let days = Dictionary(versions.map { ($0.id, $0.day) }, uniquingKeysWith: { first, _ in first })
        return edited(versions, over: stored, at: now, calendar: calendar).map { entry in
            var entry = entry
            entry.day = days[entry.id] ?? entry.day
            return entry
        }
    }

    /// Deleted entries to save again, stamped now, or a millisecond past their own stamp on a clock
    /// behind it. The store keeps whichever is newer, so that beats the delete unless the clock was set
    /// back since: to be sure of it, pass a time past the deletion's. Each is still as first logged, so
    /// a day caught up on Monday and undone on Thursday stays a day logged live.
    public static func broughtBack(_ deleted: [FoodEntry], at now: Date, calendar: Calendar) -> [FoodEntry] {
        deleted.map { $0.edited(at: now, calendar: calendar) }
    }
}
