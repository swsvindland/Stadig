import Foundation

/// One version of one record, as a row or a backup holds it.
public struct RecordVersion: Sendable, Equatable {
    public var kind: String
    public var uuid: UUID
    public var updatedAt: Date
    public var schemaVersion: Int
    /// The record as SystemJSON. Empty once deleted.
    public var payload: Data
    public var deleted: Bool

    public init(kind: String, uuid: UUID, updatedAt: Date, schemaVersion: Int, payload: Data, deleted: Bool) {
        self.kind = kind
        self.uuid = uuid
        self.updatedAt = updatedAt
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
        return payload.lexicographicallyPrecedes(other.payload)
    }
}

public enum RecordCoding {
    /// Decodes a payload, running the type's migrations step by step when it was stored at an older
    /// schema version. A payload from a newer version than the type knows throws.
    public static func decode<T: StoredRecord>(
        _ type: T.Type, payload: Data, schemaVersion: Int,
        decoder: JSONDecoder
    ) throws -> T {
        guard schemaVersion <= T.schemaVersion else {
            throw SystemStoreError.newerRecordSchema(kind: T.kind, stored: schemaVersion, known: T.schemaVersion)
        }
        guard schemaVersion < T.schemaVersion else { return try decoder.decode(T.self, from: payload) }
        guard var json = try JSONSerialization.jsonObject(with: payload) as? [String: Any] else {
            throw SystemStoreError.payloadNotAnObject(kind: T.kind)
        }
        for version in schemaVersion..<T.schemaVersion {
            try T.migrate(&json, from: version)
        }
        return try decoder.decode(T.self, from: JSONSerialization.data(withJSONObject: json))
    }

    /// For a store's log: which record couldn't be read or written, and why. The error quotes what it couldn't read, so there's none of it
    /// for a kind that is private.
    public static func words<T: StoredRecord>(_ type: T.Type, _ id: UUID, _ error: any Error) -> String {
        T.isPrivate ? "\(T.kind) \(id)" : "\(T.kind) \(id): \(String(describing: error))"
    }
}

/// Where a record sits in `all`: the newest `updatedAt` (its row's) first, ties broken by the id's
/// string, descending, so every read lists the same records in the same order.
public struct RecordOrder: Sendable {
    public var updatedAt: Date
    public var uuid: UUID

    public init(_ version: RecordVersion) {
        updatedAt = version.updatedAt
        uuid = version.uuid
    }

    public func comesBefore(_ other: RecordOrder) -> Bool {
        if updatedAt != other.updatedAt { return updatedAt > other.updatedAt }
        // The order of their text, which is their bytes' order: foods logged together share a moment, so
        // a launch compares a good many.
        return withUnsafeBytes(of: uuid.uuid) { a in
            withUnsafeBytes(of: other.uuid.uuid) { b in b.lexicographicallyPrecedes(a) }
        }
    }
}

/// A record's identity across its rows: its kind and id.
public struct RowKey: Hashable, Sendable {
    public var kind: String
    public var uuid: UUID

    public init(kind: String, uuid: UUID) {
        self.kind = kind
        self.uuid = uuid
    }
}
