import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// The history table's order (`[HistoryRow].sorted`), over a year of training and rows made for it.
@Suite("History table")
struct HistoryTableTests {
    static let rows: [HistoryRow] = {
        let state = LongTraining(years: 1).state
        return HistoryRow.rows(
            sessions: state.sessions, activities: state.activities, catalog: state.catalog, trust: Analyst.analyse(state).trust)
    }()

    static func row(_ name: String, minutes: Int = 60, daysAgo: Int = 0, source: String = "iPhone") -> HistoryRow {
        HistoryRow(
            id: UUID(), kind: .session, date: Fixture.start.date().addingTimeInterval(Double(-daysAgo) * 86_400), name: name, minutes: minutes,
            workSets: 0, topSet: nil, source: source, effort: nil, searchText: name.lowercased())
    }

    /// Every row in its place by the column's own value, and equal ones as they were. iOS's table sorts its rows by these key paths itself,
    /// and the names as the Finder does: Android's Foundation has no such comparators, so there the names' order is the tests' below.
    @Test(arguments: HistoryRow.Column.allCases, [false, true]) func sortsAsTheTableDid(column: HistoryRow.Column, descending: Bool) {
        let named = ["Day 10", "Day 2", "day 3", "Upper A", "Upper B", "Lower A", "Full body", "BJJ", "Élan", "Zone 2"]
        let rows = Self.rows + named.enumerated().map { Self.row($1, daysAgo: 400 + $0, source: ["Mac", "Health · Trail Log", "iPad"][$0 % 3]) }
        #expect(rows.count > 150)
        let sorted = rows.sorted(by: column, descending: descending)
        #expect(sorted.count == rows.count && Set(sorted.map(\.id)) == Set(rows.map(\.id)))
        let places = Dictionary(uniqueKeysWithValues: rows.enumerated().map { ($1.id, $0) })
        for (row, next) in zip(sorted, sorted.dropFirst()) {
            func isInOrder<Value: Comparable>(_ value: (HistoryRow) -> Value) -> Bool {
                if value(row) == value(next) { return places[row.id, default: 0] < places[next.id, default: 0] }
                return (value(row) < value(next)) != descending
            }
            switch column {
            case .date: #expect(isInOrder(\.date))
            case .minutes: #expect(isInOrder(\.minutes))
            case .sets: #expect(isInOrder(\.workSets))
            case .top: #expect(isInOrder(\.topSetE1RM))
            case .name: #expect(row.name != next.name || isInOrder(\.name))
            case .source: #expect(row.source != next.source || isInOrder(\.source))
            }
        }
        #if canImport(Darwin)
        let order: SortOrder = descending ? .reverse : .forward
        let comparator =
            switch column {
            case .date: KeyPathComparator(\HistoryRow.date, order: order)
            case .name: KeyPathComparator(\HistoryRow.name, comparator: .localizedStandard, order: order)
            case .minutes: KeyPathComparator(\HistoryRow.minutes, order: order)
            case .sets: KeyPathComparator(\HistoryRow.workSets, order: order)
            case .top: KeyPathComparator(\HistoryRow.topSetE1RM, order: order)
            case .source: KeyPathComparator(\HistoryRow.source, comparator: .localizedStandard, order: order)
            }
        #expect(sorted.map(\.id) == rows.sorted(using: comparator).map(\.id))
        #endif
    }

    @Test func numbersInANameCountAsNumbers() {
        let rows = ["Day 10", "day 3", "Day 2", "BJJ"].map { Self.row($0) }
        #expect(rows.sorted(by: .name, descending: false).map(\.name) == ["BJJ", "Day 2", "day 3", "Day 10"])
        #expect(rows.sorted(by: .name, descending: true).map(\.name) == ["Day 10", "day 3", "Day 2", "BJJ"])
    }

    @Test func anAccentKeepsItsLettersPlace() {
        let rows = ["Zone 2", "Élan", "Full body", "Elan", "Drilling"].map { Self.row($0) }
        #expect(rows.sorted(by: .name, descending: false).map(\.name) == ["Drilling", "Elan", "Élan", "Full body", "Zone 2"])
    }

    /// Other scripts' digits, digits in circles and what else counts as a number: any two names go the way round they have among all of
    /// them, however the rows were stored, so a name that comes in moves no other.
    @Test func namesHaveOneOrder() {
        let names = [
            "3", "٣", "①", "5", "10", "a", "A", "Z", "½", "⑩", "三", "３", "²", "2", "02", "2a", "٢a", "Day 2", "Day 10", "Day ٣", "Day ①",
            "legs", "Legs", "Élan", "Elan", "_", "~", "🏋️", "Day", "١٠", "9", "Ⅲ", "0", "00", "Æ", "",
        ]
        func sorted(_ names: [String]) -> [String] { names.map { Self.row($0) }.sorted(by: .name, descending: false).map(\.name) }
        let order = sorted(names)
        for turned in names.indices { #expect(sorted(Array(names[turned...] + names[..<turned])) == order) }
        #expect(sorted(names.reversed()) == order)
        for (index, name) in order.enumerated() {
            for later in order[(index + 1)...] { #expect(sorted([later, name]) == [name, later], "\(name), then \(later)") }
        }
        #expect(sorted(["Day 10", "Day ٣", "Day ①", "Day 2"]) == ["Day ①", "Day 2", "Day ٣", "Day 10"], "they count as the numbers they are")
        #expect(sorted(["Day 02", "Day 3", "Day 2"]) == ["Day 2", "Day 02", "Day 3"])
    }

    @Test func equalOnesStayNewestFirst() {
        let rows = [(60, 0), (45, 1), (60, 2), (45, 3), (60, 4)].map { Self.row("\($0.1)", minutes: $0.0, daysAgo: $0.1) }
        #expect(rows.sorted(by: .minutes, descending: true).map(\.name) == ["0", "2", "4", "1", "3"])
        #expect(rows.sorted(by: .minutes, descending: false).map(\.name) == ["1", "3", "0", "2", "4"])
        #expect(rows.sorted(by: .source, descending: true) == rows)
    }

    /// An activity has no sets and no top set, which is the least there is.
    @Test func whatHasNoneComesLast() throws {
        for column in [HistoryRow.Column.sets, .top] {
            let sorted = Self.rows.sorted(by: column, descending: true)
            let first = try #require(sorted.firstIndex { !$0.isSession })
            #expect(first > 0 && sorted[first...].allSatisfy { $0.workSets == 0 || $0.topSet == nil }, "\(column)")
        }
    }
}
