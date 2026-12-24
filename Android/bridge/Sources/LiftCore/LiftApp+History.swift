import BridgeSupport
import Foundation
import LiftEngine
import SystemCore
import SystemRecords

// History, a finished session's detail, and the deletes the person can take back. Asking for either page changes nothing a person made, as
// `planJSON` says.

extension LiftApp {
    /// The newest `limit` sessions and activities by month (1 to 5000), as `BridgeJSON` of a `HistoryScreen`. A list that grows asks for the
    /// whole of it each time, to where it has come, so a session deleted or new in between leaves neither a gap nor a double.
    public func historyJSON(limit: Int32, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        guard (1...5000).contains(limit) else { throw .invalidRequest("\(limit) rows isn't a list") }
        try restoreLive(moment)
        return BridgeJSON.string(HistoryScreen(try current(moment), limit: Int(limit), zone: moment.zone))
    }

    /// A finished session in full, as `BridgeJSON` of a `SessionDetailScreen`: one that isn't there any more is not `found`.
    public func sessionDetailJSON(sessionID: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let id = try Self.id(sessionID, "session")
        try restoreLive(moment)
        let state = try current(moment)
        guard let record = state.sessions.first(where: { $0.id == id }) else {
            return BridgeJSON.string(SessionDetailScreen.gone(id, today: moment.today))
        }
        return BridgeJSON.string(try SessionDetailScreen(record, state, catalog: catalog, zone: moment.zone))
    }

    /// Deletes a record, or puts back the one last deleted (a `RecordRequest`), as `BridgeJSON` of a `RecordAnswer`. Either can be asked
    /// again when its answer was lost: it's done once, and answered as done.
    public func recordAnswerJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: RecordRequest = try Self.decode(requestJSON)
        let action: RecordAction = try Self.named(request.action, "action")
        let kind: RecordKind = try Self.named(request.kind, "kind of record")
        let key = RecordKey(kind: kind, id: try Self.id(request.id, "record"))
        try restoreLive(moment)
        let done =
            switch action {
            case .delete: try delete(kind.type, key, moment)
            case .undo: try undo(key, moment)
            }
        try refresh(moment)
        return BridgeJSON.string(RecordAnswer(status: status(moment), done: done))
    }

    enum RecordAction: String {
        case delete, undo
    }

    /// What a person can delete from a list, and take back.
    enum RecordKind: String {
        case session, activity, measurement, photo

        var type: any StoredRecord.Type {
            switch self {
            case .session: SessionRecord.self
            case .activity: ActivityRecord.self
            case .measurement: MeasurementRecord.self
            case .photo: ProgressPhoto.self
            }
        }
    }

    struct RecordKey: Hashable {
        var kind: RecordKind
        var id: UUID
    }

    /// The last delete and the last Undo, in memory. One value: whatever replaces the store's records whole (a backup restored, everything
    /// erased) forgets it by making a new one, since an Undo after that would put a record back among others.
    struct LastDeleted {
        struct Held {
            var key: RecordKey
            /// As it was stored, with what no screen reads of it.
            var record: any StoredRecord
            /// When the store has it deleted.
            var deletedAt: Date
        }

        /// Nil once it's back.
        var held: Held?
        /// The one last put back, until it's deleted again: an Undo of it has landed.
        var putBack: RecordKey?
    }

    /// Whether the record is deleted and can be put back. The one held before it is let go only once this one's deletion is written.
    private func delete<Record: StoredRecord>(_ type: Record.Type, _ key: RecordKey, _ moment: Moment) throws(LiftCoreError) -> Bool {
        let stored: Record?
        do {
            stored = try database.get(type, id: key.id)
        } catch {
            throw LiftCoreError(error)
        }
        guard let stored else { return lastDeleted.held?.key == key }
        try delete(type, ids: [key.id], now: moment.now)
        // The deletion's stamp is the store's sum (`RecordRules.deletionStamp`) over the same copy.
        lastDeleted.held = .init(key: key, record: stored, deletedAt: RecordRules.changeStamp(now: moment.now, after: stored.updatedAt))
        if lastDeleted.putBack == key { lastDeleted.putBack = nil }
        if key.kind == .session {
            // Its summary would open on nothing, and a finish asked for again is answered from the store.
            if pendingSummary == key.id.uuidString { pendingSummary = nil }
            finished[key.id] = nil
        }
        return true
    }

    /// Whether the record is back.
    private func undo(_ key: RecordKey, _ moment: Moment) throws(LiftCoreError) -> Bool {
        guard let held = lastDeleted.held, held.key == key else { return lastDeleted.putBack == key }
        // Past the deletion, and not at it: of two at one time a deletion is the one that stands, in a backup or on another device.
        let refusal = try putBack(held.record, RecordRules.changeStamp(now: moment.now, after: held.deletedAt))
        lastDeleted.held = nil
        // It was deleted again since, somewhere else, or the store has a copy from a newer version of the app: neither is this one's to undo.
        guard refusal == nil else { return false }
        lastDeleted.putBack = key
        return true
    }

    private func putBack<Record: StoredRecord>(_ record: Record, _ time: Date) throws(LiftCoreError) -> LiftCoreError? {
        var record = record
        record.updatedAt = time
        return try write([record])
    }
}
