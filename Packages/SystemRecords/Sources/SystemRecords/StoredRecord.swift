import Foundation

/// A record type an app keeps in its database. Stored as one encoded JSON payload per row, so a
/// record always syncs whole.
public protocol StoredRecord: Codable, Sendable, Identifiable where ID == UUID {
    /// The row kind, e.g. "session". Unique per record type and never changed once shipped.
    static var kind: String { get }
    /// Bump when the Codable shape changes, and teach `migrate` the step from the previous version.
    static var schemaVersion: Int { get }
    /// Upgrades an older payload's JSON object by one version (from `version` to `version + 1`).
    /// Called once per step, oldest first. Dates in the object are milliseconds since 1970.
    /// Default: no change.
    static func migrate(_ json: inout [String: Any], from version: Int) throws
    /// When this version of the record was made. Newest wins, to the millisecond, on every device.
    var updatedAt: Date { get set }
}

extension StoredRecord {
    public static func migrate(_ json: inout [String: Any], from version: Int) throws {}
}
