import ExerciseLibrary
import Foundation
import SystemCore

/// One row of the History table: a Stadig Lift session or an outside activity, with plain sort keys
/// for every column (a missing value sorts as the least).
public struct HistoryRow: Identifiable, Hashable, Sendable {
    public enum Kind: Hashable, Sendable {
        case session
        case activity(ActivityType)
    }

    /// A session's heaviest work, by estimated one-rep max.
    public struct TopSet: Hashable, Sendable {
        public var set: LoggedSet
        public var e1rm: Double
    }

    public var id: UUID
    public var kind: Kind
    public var date: Date
    /// The session's title, or the activity's type.
    public var name: String
    public var minutes: Int
    /// Work sets logged, a rest-pause or drop set counted as two; 0 for an outside activity.
    public var workSets: Int
    public var topSet: TopSet?
    /// Where it was recorded: the device a session ran on, or where an activity came from ("Health ·
    /// Trail Log", "Logged by hand", "Declared").
    public var source: String
    /// An outside activity's effort, 1–10.
    public var effort: Int?
    /// Lowercased name and exercise names, for the search field.
    public var searchText: String

    public var isSession: Bool { kind == .session }
    /// Sort key for the top-set column.
    public var topSetE1RM: Double { topSet?.e1rm ?? 0 }

    /// Every session and outside activity, newest first. The top set is read by each exercise's own
    /// load basis and the person's trust, as the analysis reads it.
    public static func rows(sessions: [SessionRecord], activities: [ActivityLog], catalog: ExerciseCatalog, trust: TrustState) -> [HistoryRow] {
        let reading = trust.reading
        let sessionRows = sessions.map { session -> HistoryRow in
            var top: TopSet?
            var names: [String] = []
            for log in session.exercises {
                for set in log.sets where set.kind.countsAsWork {
                    let exercise = catalog.resolve(set.exerciseID)
                    if let e1rm = StrengthEstimator.estimate(set, basis: exercise.loadBasis, reading: reading), e1rm > (top?.e1rm ?? 0) {
                        top = TopSet(set: set, e1rm: e1rm)
                    }
                }
                names.append(catalog.resolve(log.exerciseID).name)
            }
            return HistoryRow(
                id: session.id, kind: .session, date: session.start, name: session.title, minutes: session.minutes,
                workSets: session.workSetCount, topSet: top, source: session.device, effort: nil,
                searchText: ([session.title] + names).joined(separator: " ").lowercased())
        }
        let activityRows = activities.map { log -> HistoryRow in
            let source: String =
                switch log.source {
                case .health(_, let name): "Health · \(name)"
                case .manual: "Logged by hand"
                case .declared: "Declared"
                }
            return HistoryRow(
                id: log.id, kind: .activity(log.type), date: log.start, name: log.type.label, minutes: log.minutes, workSets: 0, topSet: nil,
                source: source, effort: log.intensity, searchText: "\(log.type.label) \(log.note)".lowercased())
        }
        return (sessionRows + activityRows).sorted { $0.date > $1.date }
    }

    /// Whether every word of a search appears in the row's name or its exercises.
    public func matches(_ query: String) -> Bool {
        let words = query.lowercased().split(whereSeparator: \.isWhitespace)
        return words.allSatisfy { searchText.contains($0) }
    }
}

// MARK: - The table's order

extension HistoryRow {
    /// The table's columns, which it can be sorted by.
    public enum Column: String, CaseIterable, Sendable {
        case date, name, minutes, sets, top, source
    }

    /// Where each of these words comes in a list, much as iOS's table puts them: "Day 2" before "Day 10", "Élan" beside "Elan", and capitals
    /// no different from small letters. By one rule wherever the phone is, where iOS asks its language. So here "Legs" comes before "legs"
    /// and there after it, and what isn't a letter of A to Z goes by its place in Unicode: "Æ" and an emoji after Z, "_" and "~" after the
    /// digits or the letters.
    fileprivate static func places(_ words: some Sequence<String>) -> [String: Int] {
        let keyed = Set(words).map { (word: $0, key: key(of: $0)) }
        let sorted = keyed.sorted { a, b in
            if a.key != b.key { return a.key.lexicographicallyPrecedes(b.key) }
            return (a.word.count, a.word) < (b.word.count, b.word)
        }
        return Dictionary(uniqueKeysWithValues: sorted.enumerated().map { ($1.word, $0) })
    }

    /// A word as it's compared: folded, each of its scalars by its number, and digits in a row, of any script, as the one number they are.
    /// Foundation's own numeric comparison goes round in a circle over such digits (5, a, ٣, 5), and a sort by it is in no order at all.
    private static func key(of word: String) -> [UInt32] {
        var key: [UInt32] = []
        /// Those of the number being read, without the noughts it begins with.
        var digits: [UInt32]?
        func endNumber() {
            // Where "0" to "9" would be, the shorter number first.
            if let read = digits { key += [48, UInt32(read.count)] + read }
            digits = nil
        }
        for scalar in word.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil).unicodeScalars {
            let properties = scalar.properties
            if [.decimal, .digit].contains(properties.numericType), let value = properties.numericValue {
                let read = digits ?? []
                digits = value == 0 && read.isEmpty ? read : read + [UInt32(value)]
            } else {
                endNumber()
                key.append(scalar.value)
            }
        }
        endNumber()
        return key
    }
}

extension [HistoryRow] {
    /// The rows in a column's order. Equal ones stay as they were, newest first, whichever way the column goes: iOS's table sorts so too.
    public func sorted(by column: HistoryRow.Column, descending: Bool) -> [HistoryRow] {
        switch column {
        case .date: sorted(by: \.date, descending)
        case .name: sorted(byPlaceOf: \.name, descending)
        case .minutes: sorted(by: \.minutes, descending)
        case .sets: sorted(by: \.workSets, descending)
        case .top: sorted(by: \.topSetE1RM, descending)
        case .source: sorted(byPlaceOf: \.source, descending)
        }
    }

    /// A long history has few names, so they're compared once and the rows by their places.
    private func sorted(byPlaceOf word: (HistoryRow) -> String, _ descending: Bool) -> [HistoryRow] {
        let places = HistoryRow.places(map(word))
        return sorted(by: { places[word($0)] ?? 0 }, descending)
    }

    private func sorted<Key: Comparable>(by key: (HistoryRow) -> Key, _ descending: Bool) -> [HistoryRow] {
        let keyed = enumerated().map { (offset: $0.offset, key: key($0.element), row: $0.element) }
        return keyed.sorted { a, b in
            if a.key == b.key { return a.offset < b.offset }
            return descending ? a.key > b.key : a.key < b.key
        }.map(\.row)
    }
}
