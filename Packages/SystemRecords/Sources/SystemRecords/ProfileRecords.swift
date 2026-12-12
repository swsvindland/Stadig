import Foundation
import SystemCore

// The records both apps keep of the shared setup answers and life-mode periods. Kinds never change once
// shipped; bump a schemaVersion (and teach `migrate`) when a record's shape changes.

extension LifeModeRecord: StoredRecord {
    public static var kind: String { "life-mode" }
    /// 2 added the period's `deletedAt` (a delete is a tombstone that syncs): a version that only
    /// knows 1 would read a deleted period as live, so it leaves these out. 1 needs no change.
    public static var schemaVersion: Int { 2 }
}

extension ProfileRecord: StoredRecord {
    public static var kind: String { "profile" }
    public static var schemaVersion: Int { 1 }
}
