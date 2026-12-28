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
        guard (1...5000).contains(limit) else { throw .invalidRequest("That many rows isn't a list") }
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

    /// Deletes a record, or puts one of the last deleted back (a `RecordRequest`), as `BridgeJSON` of a `RecordAnswer`. Either can be asked
    /// again when its answer was lost: it's done once, and answered as done.
    public func recordAnswerJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: RecordRequest = try Self.decode(requestJSON)
        let action: RecordAction = try Self.named(request.action, "action")
        let kind: RecordKind = try Self.named(request.kind, "kind of record")
        let key = RecordKey(kind: kind, id: try Self.id(request.id, "record"))
        try restoreLive(moment)
        let before = try current(moment)
        let done =
            switch action {
            case .delete: try delete(kind.type, key, moment)
            case .undo: try undo(key, moment)
            }
        if done { tellHealth(action, key, before: before, moment) }
        // Someone had it on a list to delete it from, and it isn't the store's to delete.
        if !done, action == .delete { screensAreBehind() }
        do {
            try refresh(moment)
        } catch {
            // It's written by now. A store that can't be read again is the next screen's to say: said here, the delete would look as if it
            // hadn't been made, and nobody would be offered its Undo.
            Self.log.error("Couldn't read again after a \(request.action, privacy: .public): \(String(describing: error), privacy: .public)")
        }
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

    /// The last deletes, in memory, for their Undo. More than the last one: Kotlin offers the Undo of one until the answer to the next has
    /// come, and one that failed can be tried again while it's said. One value: whatever replaces the store's records whole (a backup
    /// restored, everything erased) forgets it by making a new one, since an Undo after that would put a record back among others.
    struct LastDeleted {
        /// A photo is most of a megabyte, so not without end.
        static let most = 8

        struct Held {
            var key: RecordKey
            /// Its row before the delete, with what this version of the app doesn't read of it.
            var row: RecordVersion
        }

        /// Oldest first.
        private(set) var held: [Held] = []

        subscript(key: RecordKey) -> RecordVersion? { held.first { $0.key == key }?.row }

        mutating func hold(_ row: RecordVersion, _ key: RecordKey) {
            forget(key)
            held.append(Held(key: key, row: row))
            if held.count > Self.most { held.removeFirst() }
        }

        mutating func forget(_ key: RecordKey) { held.removeAll { $0.key == key } }
    }

    /// Whether the record is deleted and can be put back. It's held only once its deletion is written.
    private func delete<Record: StoredRecord>(_ type: Record.Type, _ key: RecordKey, _ moment: Moment) throws(LiftCoreError) -> Bool {
        guard let row = try self.row(key), !row.deleted else {
            // Gone by another way than this one, it can be on the list of photos still.
            if key.kind == .photo { unlisted(key.id) }
            return lastDeleted[key] != nil
        }
        // One a newer version of the app has saved isn't on any list here. A damaged one couldn't be put back.
        guard row.schemaVersion <= Record.schemaVersion, (try? row.restamped(moment.now)) != nil else { return false }
        try delete(type, ids: [key.id], now: moment.now)
        lastDeleted.hold(row, key)
        if key.kind == .photo { unlisted(key.id) }
        if key.kind == .session {
            // Its summary would open on nothing, and a finish asked for again is answered from the store.
            if pendingSummary == key.id.uuidString { pendingSummary = nil }
            finished[key.id] = nil
        }
        return true
    }

    /// Whether the record is there. The person pressing Undo is the newest there is to go by, so it comes back whoever has deleted it, and
    /// past that deletion: of two at one time a deletion is the one that stands, in a backup or on another device. A copy that's there
    /// already, from an Undo before this one or from elsewhere, stays as it is.
    private func undo(_ key: RecordKey, _ moment: Moment) throws(LiftCoreError) -> Bool {
        guard let deleted = lastDeleted[key] else {
            let row = try self.row(key)
            return row.map { !$0.deleted } ?? false
        }
        try putBack(deleted, now: moment.now)
        lastDeleted.forget(key)
        if key.kind == .photo { relisted(key.id) }
        return true
    }

    /// The record as it's stored, a deletion included.
    func row(_ key: RecordKey) throws(LiftCoreError) -> RecordVersion? {
        do {
            return try database.row(kind: key.kind.type.kind, id: key.id)
        } catch {
            throw LiftCoreError(error)
        }
    }
}
