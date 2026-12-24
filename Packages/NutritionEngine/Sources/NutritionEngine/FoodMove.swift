import Foundation
import SystemCore

/// Where a move or a copy puts each food.
public struct FoodMove: Hashable, Sendable {
    public enum Intent: String, Sendable { case move, copy }

    /// The foods moved, at their new times, to save as edits (``EntryEdits``), which take a food's day
    /// from its time when that changes. One already at that time keeps the day it was on: food logged in
    /// another time zone, moved to the day its time falls on here, stays where it was. None for a copy.
    public var moved: [FoodEntry]
    /// New entries to log.
    public var copies: [FoodEntry]

    /// Foods taken to one place.
    public init(_ chosen: [FoodEntry], _ intent: Intent, to placement: Placement, calendar: Calendar) {
        let dates = Placing.dates(for: chosen, placement, calendar: calendar)
        switch intent {
        case .move:
            moved = Self.moved(chosen, to: dates)
            copies = []
        case .copy:
            moved = []
            copies = Self.copied(chosen, to: dates, calendar: calendar)
        }
    }

    /// Foods taken to chosen days, each at its own time of day. A move goes to the first of them and
    /// leaves copies on the rest.
    public init(_ chosen: [FoodEntry], _ intent: Intent, on days: [Day], calendar: Calendar) {
        let days = days.sorted()
        let first = days.first.map { FoodMove(chosen, intent, to: .sameTimes(on: $0), calendar: calendar) }
        let rest = days.dropFirst().flatMap { day in
            Self.copied(chosen, to: Placing.dates(for: chosen, .sameTimes(on: day), calendar: calendar), calendar: calendar)
        }
        moved = first?.moved ?? []
        copies = (first?.copies ?? []) + rest
    }

    private static func moved(_ entries: [FoodEntry], to dates: [Date]) -> [FoodEntry] {
        zip(entries, dates).map { entry, date in
            var entry = entry
            entry.date = date
            return entry
        }
    }

    /// A new entry takes its day from the device's time zone; these were placed by the calendar's.
    private static func copied(_ entries: [FoodEntry], to dates: [Date], calendar: Calendar) -> [FoodEntry] {
        zip(entries, dates).map { entry, date in
            var copy = LogAgain.copy(entry, to: date, source: .copied)
            copy.day = Day(date, calendar: calendar)
            return copy
        }
    }
}
