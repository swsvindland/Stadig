import Foundation
import SwiftData
import SystemRecords

/// One SwiftData model for every record kind. CloudKit-compatible: every attribute has a default,
/// no unique constraints, no relationships. CloudKit can deliver two rows for the same record (two
/// devices created it before syncing); readers pick the newest.
@Model
public final class RecordRow {
    public internal(set) var kind: String = ""
    public internal(set) var uuid: UUID = UUID()
    public internal(set) var updatedAt: Date = Date.distantPast
    public internal(set) var schemaVersion: Int = 1
    /// The record as SystemJSON. Empty once deleted.
    public internal(set) var payload: Data = Data()
    /// Persisted as `tombstone`: an attribute named `deleted` would collide with the `isDeleted`
    /// state of the Core Data object underneath (KVC key "deleted").
    var tombstone: Bool = false

    /// A soft-deleted record: kept as a row so the deletion syncs.
    public var deleted: Bool { tombstone }

    init(kind: String, uuid: UUID, updatedAt: Date, schemaVersion: Int, payload: Data, deleted: Bool) {
        self.kind = kind
        self.uuid = uuid
        self.updatedAt = updatedAt
        self.schemaVersion = schemaVersion
        self.payload = payload
        self.tombstone = deleted
    }
}

/// The database schema, versioned from day one. Record shapes version inside their payloads
/// (`StoredRecord.schemaVersion`); this versions the row model itself. CloudKit only allows
/// lightweight changes: add attributes with defaults, never remove or rename.
enum RecordStoreSchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }
    static var models: [any PersistentModel.Type] { [RecordRow.self] }
}

enum RecordStoreMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [RecordStoreSchemaV1.self] }
    static var stages: [MigrationStage] { [] }
}

/// The row as a version of a record, for the rules that pick between versions.
extension RecordVersion {
    /// `kind` is for a caller that fetched by it: each attribute read goes through SwiftData, which
    /// over years of rows adds up.
    init(_ row: RecordRow, kind: String? = nil) {
        self.init(
            kind: kind ?? row.kind, uuid: row.uuid, updatedAt: row.updatedAt, schemaVersion: row.schemaVersion,
            payload: row.payload, deleted: row.tombstone)
    }
}
