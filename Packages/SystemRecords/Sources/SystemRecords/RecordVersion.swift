import Foundation
import SystemCore

/// One version of one record, as a row or a backup holds it.
public struct RecordVersion: Sendable, Equatable {
    /// The record's type: its `StoredRecord.kind`.
    public var kind: String
    /// The record's own id, the same in every version of it and on every device.
    public var uuid: UUID
    /// When this version was made, or the record deleted. Compared to the millisecond, which is what a store keeps. A date
    /// that can't be one is the oldest there is (`Date.asStamp`), whether it comes from a backup or a row.
    public let updatedAt: Date
    /// The shape `payload` is in: its type's `schemaVersion` when it was written, whatever this app's is.
    public var schemaVersion: Int
    /// The record as SystemJSON. Empty once deleted.
    public var payload: Data
    /// A tombstone: the record is gone, and this version stays to say so to copies that haven't heard.
    public var deleted: Bool

    /// Everything else as given: whoever writes a version rounds its date to the millisecond and empties a deletion's payload.
    public init(kind: String, uuid: UUID, updatedAt: Date, schemaVersion: Int, payload: Data, deleted: Bool) {
        self.kind = kind
        self.uuid = uuid
        self.updatedAt = updatedAt.asStamp
        self.schemaVersion = schemaVersion
        self.payload = payload
        self.deleted = deleted
    }

    /// True when `self` loses to `other` as the copy that speaks for a record: older to the
    /// millisecond, then a live copy before a deletion, then the lower schema version, then the
    /// payload bytes. Total, so every device picks the same winner from the same rows.
    public func precedes(_ other: RecordVersion) -> Bool {
        let mine = updatedAt.wholeMilliseconds
        let theirs = other.updatedAt.wholeMilliseconds
        if mine != theirs { return mine < theirs }
        if deleted != other.deleted { return !deleted }
        if schemaVersion != other.schemaVersion { return schemaVersion < other.schemaVersion }
        // Asked first of every record of a backup that's restored again, where going over the bytes one by one takes the longest.
        return payload != other.payload && payload.lexicographicallyPrecedes(other.payload)
    }
}

/// How a stored payload is read back as its record, whichever store or backup it comes from.
public enum RecordCoding {
    /// Decodes a payload, running the type's migrations step by step when it was stored at an older
    /// schema version. A payload from a newer version than the type knows throws. The record's own stamp is read as its row's is
    /// (`Date.asStamp`), since the apps pick the newer of two records by it too.
    public static func decode<T: StoredRecord>(
        _ type: T.Type, payload: Data, schemaVersion: Int,
        decoder: JSONDecoder
    ) throws -> T {
        guard schemaVersion <= T.schemaVersion else {
            throw SystemStoreError.newerRecordSchema(kind: T.kind, stored: schemaVersion, known: T.schemaVersion)
        }
        guard schemaVersion < T.schemaVersion else { return stamped(try decoder.decode(T.self, from: payload)) }
        try JSONValue.refuseNestedTooDeep(payload)
        guard var json = try JSONSerialization.jsonObject(with: payload) as? [String: Any] else {
            throw SystemStoreError.payloadNotAnObject(kind: T.kind)
        }
        for version in steps(from: schemaVersion, to: T.schemaVersion) {
            try T.migrate(&json, from: version)
        }
        return stamped(try decoder.decode(T.self, from: JSONSerialization.data(withJSONObject: json)))
    }

    /// For a store's log: which record couldn't be read or written, and why, by the error's kind and place (`LogWords`). A kind that is
    /// private is named by its id alone.
    public static func words<T: StoredRecord>(_ type: T.Type, _ id: UUID, _ error: any Error) -> String {
        T.isPrivate ? "\(T.kind) \(id)" : "\(T.kind) \(id): \(LogWords.of(error))"
    }

    private static func stamped<T: StoredRecord>(_ record: T) -> T {
        let stamp = record.updatedAt.asStamp
        guard stamp != record.updatedAt else { return record }
        var record = record
        record.updatedAt = stamp
        return record
    }

    /// The versions to migrate from, in turn, to bring what was stored at `stored` up to `current`. Schemas start at 1. A
    /// damaged backup can say anything under that, and it's migrated as the first is: counting up from what it says could take
    /// for ever, on every read.
    public static func steps(from stored: Int, to current: Int) -> Range<Int> { min(max(stored, 1), current)..<current }
}

/// Where a record sits in `all`: the newest `updatedAt` (its row's) first, ties broken by the id's
/// string, descending, so every read lists the same records in the same order.
public struct RecordOrder: Sendable {
    /// Its row's `updatedAt`.
    public var updatedAt: Date
    /// The record's id, for records of the same moment.
    public var uuid: UUID

    /// The place of the record `version` speaks for, known without decoding it.
    public init(_ version: RecordVersion) {
        updatedAt = version.updatedAt
        uuid = version.uuid
    }

    /// Whether this record is listed ahead of `other`. Neither is only when both are the same record at the same moment.
    public func comesBefore(_ other: RecordOrder) -> Bool {
        if updatedAt != other.updatedAt { return updatedAt > other.updatedAt }
        // Foods logged together share a moment, so a launch compares a good many.
        return other.uuid.comes(before: uuid)
    }
}

/// A record's identity across its rows: its kind and id.
public struct RowKey: Hashable, Sendable {
    /// The record's type: its `StoredRecord.kind`. Two kinds may use the same id.
    public var kind: String
    /// The record's own id.
    public var uuid: UUID

    /// The key every row of that record shares.
    public init(kind: String, uuid: UUID) {
        self.kind = kind
        self.uuid = uuid
    }
}
