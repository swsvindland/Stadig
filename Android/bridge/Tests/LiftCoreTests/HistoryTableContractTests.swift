import Foundation
import Testing

@testable import LiftCore

extension LiftCoreSuites.ContractTests {
    /// Between them the files have every optional, so Kotlin's mirror has to name each of them.
    @Test func theHistoryTableMatchesTheContract() throws {
        try check(HistoryTableRequest.contractTyped, against: "history-table-request.json")
        try check(try HistoryTableScreen.contractThree(), against: "history-table.json")
        try check(ActivityDetailScreen.contractClass, against: "activity-detail.json")
        try check(RecordBatchRequest.contractTwo, against: "record-batch-request.json")

        #expect(Set(try object("history-table-request.json").keys) == ["query", "column", "descending", "limit"])
        let rows = try #require(try object("history-table.json")["rows"] as? [[String: Any]])
        // What isn't there is left out, not written as null.
        #expect(Set(rows.map { $0["top"] != nil }) == [true, false] && rows.allSatisfy { $0["recordedOn"] != nil && $0["row"] != nil })
        let detail = try object("activity-detail.json")
        #expect(["averageBpm", "distance", "sourceName", "martial"].allSatisfy { detail[$0] != nil })
        #expect((detail["martial"] as? [String: Any])?["gassedAfter"] != nil)
        #expect(Set(try object("record-batch-request.json").keys) == ["action", "items", "batchID"])
    }

    private func object(_ name: String) throws -> [String: Any] {
        let bytes = try Data(contentsOf: Self.contract.appendingPathComponent(name))
        return try #require(try JSONSerialization.jsonObject(with: bytes) as? [String: Any])
    }
}

extension HistoryTableRequest {
    /// `history-table-request.json`.
    static let contractTyped = HistoryTableRequest(query: "bench press", column: "top", descending: true, limit: 200)
}

extension HistoryTableScreen {
    /// December's three, as `history-screen.json` has them, and one more to ask for: `history-table.json`.
    static func contractThree() throws -> HistoryTableScreen {
        try LiftCoreSuites.HistoryTableScreenTests.table(try LiftCoreSuites.HistoryScreenTests.contractApp(), limit: 3)
    }
}

extension ActivityDetailScreen {
    /// A class with everything there can be of one: `activity-detail.json`.
    static let contractClass = ActivityDetailScreen(
        found: true, id: "4C1B8E53-9A2D-4F07-8D6E-B35A7F20C918", label: "BJJ", mark: "bjj", startMillis: 1_797_271_200_000, minutes: 75, effort: 8,
        averageBpm: 141, distance: DistanceView(amount: 5.24, unit: "km"), source: "health", sourceName: "Trail Log", note: "Left knee fine",
        martial: MartialView(classType: "Open mat", rounds: 5, gassedAfter: 4))
}

extension RecordBatchRequest {
    /// `record-batch-request.json`.
    static let contractTwo = RecordBatchRequest(
        action: "delete",
        items: [
            RecordItem(kind: "session", id: LiftCoreSuites.HistoryScreenTests.contractSession.uuidString),
            RecordItem(kind: "activity", id: "4C1B8E53-9A2D-4F07-8D6E-B35A7F20C918"),
        ], batchID: "E3A95C17-60BD-4F28-9B74-1D8F2C6A5E03")
}
