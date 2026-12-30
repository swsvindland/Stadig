import Foundation

/// The newest-wins decisions every store of records makes, named once so SwiftData's `RecordStore`
/// and any other store (SQLite on Android) decide the same way from the same versions.
public enum RecordRules {
    /// The version that speaks for a record among its copies (CloudKit may deliver two): the
    /// greatest by `precedes`. Equal copies keep the first, as `max(by:)` does.
    public static func newest(_ versions: some Sequence<RecordVersion>) -> RecordVersion? {
        versions.max { $0.precedes($1) }
    }

    /// What a save of `incoming` does about the stored copy.
    public enum SaveDecision: Equatable, Sendable {
        /// Write it into every row of the record.
        case write
        /// The stored copy is newer to the millisecond; ignore the save.
        case olderThanStored
        /// A live copy was written by a newer app (a higher schema than this one knows); leave it.
        case newerSchemaStored
    }

    /// A save is ignored when older to the millisecond, or when a live copy has a newer schema. A save in a
    /// deletion's own millisecond wins, unlike in `precedes`: it was made after the delete, as when Stadig
    /// Macro's `setState` deletes a day's status and saves it again under the same id. Writing it into every
    /// row of the record replaces the tombstone, so other devices agree.
    public static func save(_ incoming: RecordVersion, over current: RecordVersion?, knownSchema: Int) -> SaveDecision {
        guard let current else { return .write }
        if incoming.updatedAt.wholeMilliseconds < current.updatedAt.wholeMilliseconds { return .olderThanStored }
        if !current.deleted && current.schemaVersion > knownSchema { return .newerSchemaStored }
        return .write
    }

    /// Whether a delete has anything to do: some copy is live or still holds a payload.
    public static func needsTombstone(_ copies: [RecordVersion]) -> Bool {
        copies.contains { !$0.deleted || !$0.payload.isEmpty }
    }

    /// A tombstone's stamp: now, or a millisecond past the last edit when that is later, so the
    /// deletion beats the copy it replaces.
    public static func deletionStamp(now: Date, after current: RecordVersion) -> Date {
        Date(wholeMilliseconds: max(now.wholeMilliseconds, current.updatedAt.wholeMilliseconds + 1))
    }

    /// A changed record's stamp: `now`, or a millisecond past the copy it was changed from when that is later: a clock can have been set
    /// back since, and a save older than the stored copy is ignored. Give it the copy that was read, not whatever is stored by then: a
    /// change made without having seen a newer copy isn't the later one.
    public static func changeStamp(now: Date, after read: Date?) -> Date {
        guard let read else { return now }
        return Date(wholeMilliseconds: max(now.asStamp.wholeMilliseconds, read.asStamp.wholeMilliseconds + 1))
    }

    /// An imported version replaces the stored one only when the stored one precedes it.
    public static func importReplaces(_ incoming: RecordVersion, over current: RecordVersion?) -> Bool {
        guard let current else { return true }
        return current.precedes(incoming)
    }

    /// A backup's order: kind, then updatedAt, then the id's string.
    public static func backupOrder(_ a: RecordVersion, _ b: RecordVersion) -> Bool {
        if a.kind != b.kind { return a.kind < b.kind }
        if a.updatedAt != b.updatedAt { return a.updatedAt < b.updatedAt }
        return a.uuid.comes(before: b.uuid)
    }
}

extension UUID {
    /// Whether this id's string sorts ahead of `other`'s, which is the order of their bytes. Making the strings took longer than the rest
    /// of a sort.
    func comes(before other: UUID) -> Bool {
        withUnsafeBytes(of: uuid) { a in withUnsafeBytes(of: other.uuid) { b in a.lexicographicallyPrecedes(b) } }
    }
}
