import BridgeSupport
import Foundation
import LiftEngine
import SystemCore
import SystemRecords

// History's table, an activity in full, and several records deleted at once. One at a time is `recordAnswerJSON`'s.

extension LiftApp {
    /// History's rows for what's typed, sorted by a column (a `HistoryTableRequest`), as `BridgeJSON` of a `HistoryTableScreen`. A read, as
    /// `planJSON` says. The rows are made once for the records there are, and found and sorted for each letter typed.
    public func historyTableJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: HistoryTableRequest = try Self.decode(requestJSON)
        let column: HistoryRow.Column = try Self.named(request.column, "column")
        guard (1...5000).contains(request.limit) else { throw .invalidRequest("That many rows isn't a table") }
        try restoreLive(moment)
        let state = try current(moment)
        let table = tableRows(state)
        let found = table.rows.filter { $0.matches(request.query) }
        var rows: [HistoryTableRowView] = []
        for row in found.sorted(by: column, descending: request.descending).prefix(request.limit) {
            guard let entry = table.entry(row) else { continue }
            rows.append(try HistoryTableRowView(row, entry, unit: state.gym.unit, catalog: catalog, zone: moment.zone))
        }
        return BridgeJSON.string(
            HistoryTableScreen(
                sessions: state.sessions.count, activities: state.activities.count, rows: rows, matches: found.count,
                more: found.count > rows.count))
    }

    /// An outside activity in full, as `BridgeJSON` of an `ActivityDetailScreen`: one that isn't there any more is not `found`.
    public func activityDetailJSON(activityID: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let id = try Self.id(activityID, "activity")
        try restoreLive(moment)
        let log = try current(moment).activities.first { $0.id == id }
        return BridgeJSON.string(log.map(ActivityDetailScreen.init) ?? .gone(id))
    }

    /// Deletes several sessions and activities, or puts them back (a `RecordBatchRequest`), as `BridgeJSON` of a `RecordAnswer`: all of them
    /// or none, and read again once. Either can be asked again when its answer was lost, as `recordAnswerJSON` says.
    public func recordsJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: RecordBatchRequest = try Self.decode(requestJSON)
        let action: RecordAction = try Self.named(request.action, "action")
        let batch = try Self.id(request.batchID, "batch")
        guard (1...5000).contains(request.items.count) else { throw .invalidRequest("That many records isn't a batch") }
        var keys: [RecordKey] = []
        for item in request.items {
            let kind: RecordKind = try Self.named(item.kind, "kind of record")
            // The last eight deletes are held in memory for their Undo, and that many photos would be most of it.
            guard kind == .session || kind == .activity else { throw .invalidRequest("Only sessions and activities go several at once") }
            keys.append(RecordKey(kind: kind, id: try Self.id(item.id, "record")))
        }
        try restoreLive(moment)
        let before = try current(moment)
        let done =
            switch action {
            case .delete: try delete(keys, batch, moment)
            case .undo: try undo(keys, batch, moment)
            }
        if done { tellHealth(action, keys, before: before, moment) }
        return recordAnswer(done, to: action, moment)
    }

    /// The table's rows, with the records they're of.
    struct HistoryTable {
        /// Newest first.
        var rows: [HistoryRow]
        var sessions: [UUID: SessionRecord]
        var activities: [UUID: ActivityLog]

        func entry(_ row: HistoryRow) -> HistoryFacts.Entry? {
            row.isSession ? sessions[row.id].map { .session($0) } : activities[row.id].map { .activity($0) }
        }
    }

    /// Every session and activity as the table has them: made at the first look, and let go when the records are analysed again. The top
    /// sets are read with the trust the analysis has from these sessions.
    private func tableRows(_ state: ReadState) -> HistoryTable {
        if let historyTable { return historyTable }
        let table = HistoryTable(
            rows: HistoryRow.rows(
                sessions: state.sessions, activities: state.activities, catalog: catalog, trust: state.analysis?.trust ?? TrustState(prior: 0.5)),
            sessions: Dictionary(state.sessions.map { ($0.id, $0) }) { first, _ in first },
            activities: Dictionary(state.activities.map { ($0.id, $0) }) { first, _ in first })
        historyTable = table
        return table
    }

    /// Whether they're deleted and can be put back. One that's gone already is as it should be; one that can't be deleted stops them all.
    private func delete(_ keys: [RecordKey], _ batch: UUID, _ moment: Moment) throws(LiftCoreError) -> Bool {
        var rows: [LastDeleted.Row] = []
        var seen: Set<RecordKey> = []
        for key in keys where seen.insert(key).inserted {
            guard let row = try self.row(key), !row.deleted else { continue }
            guard Self.canBeDeleted(row, key.kind.type, moment) else { return false }
            rows.append(LastDeleted.Row(key: key, row: row))
        }
        // Asked again: deleted by the time before, whose rows are held.
        guard !rows.isEmpty else { return lastDeleted[batch: batch] != nil }
        try delete(rows.map(\.key), now: moment.now)
        lastDeleted.hold(rows, batch: batch)
        for row in rows { wentAway(row.key) }
        return true
    }

    /// Whether they're there. With none held for it, it was put back before and that answer was lost, or it can't be any more.
    private func undo(_ keys: [RecordKey], _ batch: UUID, _ moment: Moment) throws(LiftCoreError) -> Bool {
        guard let held = lastDeleted[batch: batch] else {
            for key in keys { if let row = try self.row(key), !row.deleted { return true } }
            return false
        }
        try putBack(held.map(\.row), now: moment.now)
        lastDeleted.forget(Set(held.map(\.key)))
        return true
    }
}
