import Foundation
import SystemCore

/// Foods eaten together: logged within a short while of each other. A day is a list of these,
/// however many there are.
public struct Moment: Hashable, Sendable, Identifiable {
    public var entries: [FoodEntry]

    public init(entries: [FoodEntry]) { self.entries = entries }

    public var id: UUID { entries.first?.id ?? UUID() }
    public var start: Date { entries.first?.date ?? .distantPast }
    public var end: Date { entries.last?.date ?? .distantPast }
    public var nutrients: Nutrients { Nutrients.sum(entries.map(\.nutrients)) }
}

public enum Timeline {
    /// Entries this close to the one before belong to the same moment.
    public static let gap: TimeInterval = 45 * 60

    /// The moments of each day from `first` to `last`, days in order and each day's earliest first, as
    /// ``moments(_:gap:)`` of that day's entries gives them, by where their entries are in `entries`:
    /// what goes over months of the log reads only what it needs of them.
    static func momentsByDay(
        _ entries: [FoodEntry], from first: Day, through last: Day, gap: TimeInterval = gap
    ) -> [(day: Day, start: Date, end: Date, indices: [Int])] {
        var read: [(day: Day, date: Date, index: Int)] = []
        for i in entries.indices where entries[i].day >= first && entries[i].day <= last {
            read.append((entries[i].day, entries[i].date, i))
        }
        read.sort { a, b in
            if a.day != b.day { return a.day < b.day }
            return a.date != b.date ? a.date < b.date : a.index < b.index
        }
        var moments: [(day: Day, start: Date, end: Date, indices: [Int])] = []
        for entry in read {
            if let last = moments.indices.last, moments[last].day == entry.day, entry.date.timeIntervalSince(moments[last].end) <= gap {
                moments[last].end = entry.date
                moments[last].indices.append(entry.index)
            } else {
                moments.append((entry.day, entry.date, entry.date, [entry.index]))
            }
        }
        return moments
    }

    /// A day's entries as moments, earliest first.
    public static func moments(_ entries: [FoodEntry], gap: TimeInterval = gap) -> [Moment] {
        var moments: [Moment] = []
        for entry in entries.sorted(by: { $0.date < $1.date }) {
            if let last = moments.last?.entries.last, entry.date.timeIntervalSince(last.date) <= gap {
                moments[moments.count - 1].entries.append(entry)
            } else {
                moments.append(Moment(entries: [entry]))
            }
        }
        return moments
    }
}
