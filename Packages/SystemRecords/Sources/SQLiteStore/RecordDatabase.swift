import Foundation
import SystemCore
import SystemRecords

let databaseLog = StadigLogger(subsystem: "dev.svindland.stadig", category: "records")

/// What a write did with one record. An older record over a newer app's copy is skipped for two
/// reasons: `newerSchemaStored` is the one given, by `save` and `insert` alike.
public enum RecordOutcome: Hashable, Sendable {
    case written
    /// The stored copy is as new or newer, a deletion included.
    case notNewer
    /// The stored copy is from a newer version of the app.
    case newerSchemaStored
    /// The record couldn't be written as JSON.
    case notEncoded
}

/// Records just made, as stored, and what happened to the ones that weren't. Each id is in one of the two, once.
public struct RecordInsert<Record: StoredRecord>: Sendable {
    public var stored: [Record]
    public var skipped: [UUID: RecordOutcome]
}

/// One app's records in a SQLite file: `RecordStore`'s rows, rules and API, for Swift on Android (and
/// any platform without SwiftData). Not thread-safe: one caller at a time (the bridge's Swift thread).
///
/// The same rows as SwiftData's `RecordRow` (`kind`, `uuid`, `updatedAt`, `schemaVersion`, `payload`,
/// `tombstone`), one per record, and the same decisions: every newest-wins rule is `RecordRules`'.
/// Unlike `RecordStore`, which logs a failed save and carries on, this throws, so a screen can say so.
public final class RecordDatabase {
    /// `PRAGMA user_version` of a file this version of the app writes.
    public static let fileVersion = 1

    /// The file, to open it again after a rollback that failed. Nil for a database in memory.
    private let url: URL?
    private(set) var connection: SQLiteConnection
    /// Tests: the next write batch rolls back at its commit and throws this.
    var nextCommitFailure: SystemStoreError?
    /// Tests: the next `ROLLBACK` isn't run and fails with this, so its transaction stays open.
    var nextRollbackFailure: SystemStoreError?
    /// Tests: called before each record a backup file gets is read, with how many are written. What it throws stops the backup.
    var beforeBackupRecord: ((Int) throws(SystemStoreError) -> Void)?

    /// Creates the file and its table, or opens them. A file whose `user_version` is newer than
    /// `fileVersion` was written by a newer app: that throws `.newerDatabase` before anything is
    /// written: the main file and its `-wal` stay byte for byte as they were. (Looking at a file whose
    /// `-wal` holds commits can make a `-shm` beside it; that is only SQLite's index of the `-wal`.)
    /// Opening a file that has its table and version writes nothing to it.
    public init(url: URL) throws(SystemStoreError) {
        let path = url.path(percentEncoded: false)
        if FileManager.default.fileExists(atPath: path) {
            try Self.refuse(at: path)
        } else {
            do {
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            } catch {
                throw SystemStoreError.database(code: 14, message: "Couldn't create the folder: \(error.localizedDescription)")
            }
        }
        self.url = url
        connection = try SQLiteConnection(path: path)
        try Self.prepare(connection, wal: true)
    }

    /// Throws for a file from a newer app, with `needingRecords` for one without the table or the version too, and
    /// `SQLiteConnection`'s own error for one that isn't there.
    ///
    /// The file is looked at read-only, and closed before anything that changes it: setting WAL mode on an existing file
    /// rewrites its header. With commits in a `-wal` (a killed process leaves them) the version may be only there, and
    /// only a connection that reads the `-wal` sees it; a read-only one never checkpoints it into the main file. Without
    /// them the lock-free look suffices and makes no `-shm` at all.
    private static func refuse(at path: String, needingRecords: Bool = false) throws(SystemStoreError) {
        let walSize = (try? FileManager.default.attributesOfItem(atPath: path + "-wal")[.size] as? Int) ?? nil
        let check = try SQLiteConnection(path: path, immutable: (walSize ?? 0) == 0, readOnly: true)
        defer { check.close() }
        _ = try knownVersion(check)
        // Here and not only by the connection that will write: closing that one folds a `-wal` into the file it refused.
        if needingRecords, try lacksRecords(check) { throw noRecords }
    }

    private static let noRecords = SystemStoreError.database(code: 1, message: "the file has no record table, or no version")

    /// Whether a file is without the table or the version, as a new one is. One from a newer app throws.
    private static func lacksRecords(_ connection: SQLiteConnection) throws(SystemStoreError) -> Bool {
        let stored = try knownVersion(connection)
        let tables = try connection.queryInt("SELECT count(*) FROM sqlite_master WHERE type = 'table' AND name = 'record'")
        return stored < Int64(fileVersion) || tables == 0
    }

    /// Opens the file again after a rollback that failed closed it: every call that reads or writes starts here, so a file
    /// that couldn't be opened is tried again at the next one, without the app being started again.
    ///
    /// Only the file that was there. One that's gone throws, and so does one without the table or the version: made anew,
    /// either would read as nothing ever logged, and the next save would go into it.
    ///
    /// Never from inside a transaction (`stored`, `write`): on a connection just opened, each statement of what was left of
    /// it would commit on its own.
    private func openAgainIfClosed() throws(SystemStoreError) {
        guard let url, !connection.isOpen else { return }
        let path = url.path(percentEncoded: false)
        try Self.refuse(at: path, needingRecords: true)
        let again = try SQLiteConnection(path: path, createIfMissing: false)
        try Self.prepare(again, wal: true, makingTable: false)
        connection = again
        databaseLog.notice("Opened the database again after a rollback that failed")
    }

    private init(memory: SQLiteConnection) throws(SystemStoreError) {
        url = nil
        connection = memory
        try Self.prepare(connection, wal: false)
    }

    /// A database that lives only as long as the object.
    public static func inMemory() throws(SystemStoreError) -> RecordDatabase {
        try RecordDatabase(memory: SQLiteConnection(path: ":memory:"))
    }

    /// Sets a connection up, and the file with it when it lacks the table or the version; without `makingTable`, such a
    /// file throws. Both are read again here, through the connection that will write: a guard for a file that changed since
    /// the look above (another process), so an older app never stamps its version over a newer one.
    static func prepare(_ connection: SQLiteConnection, wal: Bool, makingTable: Bool = true) throws(SystemStoreError) {
        do throws(SystemStoreError) {
            let lacksRecords = try lacksRecords(connection)
            if lacksRecords, !makingTable { throw noRecords }
            // WAL mode is kept in the file, and asking for it in one that has it writes nothing.
            if wal { try connection.exec("PRAGMA journal_mode = WAL") }
            // This one is the connection's own, so it's asked for each time.
            try connection.exec("PRAGMA synchronous = NORMAL")
            if lacksRecords { try makeTable(connection) }
        } catch {
            // Closing rolls back whatever the failed setup left open.
            connection.close()
            throw error
        }
    }

    /// Makes the table if it isn't there and stamps the version, in one transaction. The version is read once more
    /// inside it, where no other process can change it before the stamp.
    static func makeTable(_ connection: SQLiteConnection) throws(SystemStoreError) {
        try connection.exec("BEGIN IMMEDIATE")
        _ = try knownVersion(connection)
        try connection.exec(
            """
            CREATE TABLE IF NOT EXISTS record (
                kind TEXT NOT NULL, uuid TEXT NOT NULL, updatedAt INTEGER NOT NULL, schemaVersion INTEGER NOT NULL,
                payload BLOB NOT NULL, tombstone INTEGER NOT NULL DEFAULT 0, PRIMARY KEY (kind, uuid)) WITHOUT ROWID;
            PRAGMA user_version = \(fileVersion);
            COMMIT;
            """)
    }

    /// The file's version. One newer than this app knows throws.
    private static func knownVersion(_ connection: SQLiteConnection) throws(SystemStoreError) -> Int64 {
        let stored = try connection.queryInt("PRAGMA user_version") ?? 0
        guard stored <= Int64(fileVersion) else { throw .newerDatabase(stored: Int(stored), known: fileVersion) }
        return stored
    }

    deinit { connection.close() }

    // MARK: Reading

    /// Every live record of a type: decoded, migrated if stored at an older schema version,
    /// deletions excluded. Newest first. Records written by a newer app version (a schema version
    /// this type doesn't know), and ones that won't decode, are left out.
    public func all<T: StoredRecord>(_ type: T.Type) throws(SystemStoreError) -> [T] {
        try openAgainIfClosed()
        let decoder = SystemJSON.decoder()
        let live = try versions(of: T.kind).filter { !$0.deleted }.sorted { RecordOrder($0).comesBefore(RecordOrder($1)) }
        return live.compactMap { Self.decode(T.self, $0, decoder) }
    }

    /// The ids of the records of a type whose copy is a deletion. A record that's only missing, or
    /// that this app version can't read, isn't among them.
    public func deletedIDs<T: StoredRecord>(_ type: T.Type) throws(SystemStoreError) -> Set<UUID> {
        try openAgainIfClosed()
        return Set(try versions(of: T.kind).filter(\.deleted).map(\.uuid))
    }

    /// The ids of the records that aren't deleted, without reading their payloads: for records too big to
    /// read all at once. In the same order every time (the ids' own). One written by a newer app version
    /// is left out, as `all` leaves it out; one whose payload won't decode is among them, and `get` gives
    /// nil for it.
    public func ids<T: StoredRecord>(_ type: T.Type) throws(SystemStoreError) -> [UUID] {
        try openAgainIfClosed()
        var found: [UUID] = []
        try connection.query(
            "SELECT uuid FROM record WHERE kind = ?1 AND tombstone = 0 AND schemaVersion <= ?2 ORDER BY uuid",
            [.text(T.kind), .integer(Int64(T.schemaVersion))]
        ) { row in
            if let id = UUID(uuidString: row.text(0)) {
                found.append(id)
            } else {
                databaseLog.error("Skipped a \(T.kind, privacy: .public) row with an id that isn't a UUID")
            }
        }
        return found
    }

    /// One record, or nil if it doesn't exist, was deleted, or can't be read by this app version.
    public func get<T: StoredRecord>(_ type: T.Type, id: UUID) throws(SystemStoreError) -> T? {
        try openAgainIfClosed()
        guard let current = try stored(kind: T.kind, id: id) else { return nil }
        return Self.decode(T.self, current, SystemJSON.decoder())
    }

    /// When the stored copy was last written, a deletion's stamp included, so an edit can be stamped
    /// later than it; nil when there's none. A copy from a newer app version has one too, but no stamp
    /// takes its place: a save over it is refused whatever its own (`RecordOutcome.newerSchemaStored`).
    public func stamp<T: StoredRecord>(of type: T.Type, id: UUID) throws(SystemStoreError) -> Date? {
        try openAgainIfClosed()
        return try stored(kind: T.kind, id: id)?.updatedAt
    }

    // MARK: Writing

    /// Upserts by (kind, id). A record older than the stored copy (by `updatedAt`, to the
    /// millisecond) is ignored, as is a write over a copy saved by a newer app version. The batch is
    /// one transaction: if the commit fails, this throws and none of it is written. Otherwise it answers
    /// for every record, by id (the last one given, if an id comes twice).
    ///
    /// With `allOrNone`, a record that isn't written takes the rest of the batch with it: this throws `.notWritten`, for records that
    /// only make sense together, or a caller that has to say when a change wasn't kept.
    @discardableResult
    public func save<T: StoredRecord>(_ records: [T], allOrNone: Bool = false) throws(SystemStoreError) -> [UUID: RecordOutcome] {
        guard !records.isEmpty else { return [:] }
        let encoder = SystemJSON.encoder()
        var outcomes: [UUID: RecordOutcome] = [:]
        try transaction { () throws(SystemStoreError) in
            for record in records {
                var stamped = record
                stamped.updatedAt = record.updatedAt.asStamp.roundedToMilliseconds
                let payload: Data
                do {
                    payload = try encoder.encode(stamped)
                } catch {
                    databaseLog.error("Couldn't encode \(RecordCoding.words(T.self, record.id, error), privacy: .public)")
                    outcomes[record.id] = .notEncoded
                    continue
                }
                let incoming = RecordVersion(
                    kind: T.kind, uuid: record.id, updatedAt: stamped.updatedAt,
                    schemaVersion: T.schemaVersion, payload: payload, deleted: false)
                // A row per record, so the copy that speaks for it is the one row.
                let current = try stored(kind: T.kind, id: record.id)
                let decision = RecordRules.save(incoming, over: current, knownSchema: T.schemaVersion)
                if let current, decision != .write {
                    outcomes[record.id] = Self.skipped(T.self, record.id, over: current)
                    continue
                }
                try write(incoming)
                outcomes[record.id] = .written
            }
            if allOrNone, let refused = outcomes.values.first(where: { $0 != .written }) {
                throw .notWritten(kind: T.kind, reason: String(describing: refused))
            }
        }
        return outcomes
    }

    /// Saves records just made, with ids nothing else has, and returns them as stored (dates to the
    /// millisecond). A throw means nothing of the batch was written; an answer means the rest was, and
    /// every record is in `stored` or in `skipped` by its id (for the last one given, if an id comes
    /// twice: a newer copy given before it is kept, and the answer says the last wasn't newer; and one that
    /// was written before a last one that can't be encoded is kept too, though the answer is
    /// `.notEncoded`). A record whose id is somehow taken follows the same newest-wins order as an import
    /// (the older copy loses), where `RecordStore` would keep both as duplicate rows.
    @discardableResult
    public func insert<T: StoredRecord>(_ records: [T]) throws(SystemStoreError) -> RecordInsert<T> {
        var result = RecordInsert<T>(stored: [], skipped: [:])
        guard !records.isEmpty else { return result }
        let encoder = SystemJSON.encoder()
        let decoder = SystemJSON.decoder()
        var answered: Set<UUID> = []
        try transaction { () throws(SystemStoreError) in
            for record in records {
                if !answered.insert(record.id).inserted {
                    result.stored.removeAll { $0.id == record.id }
                    result.skipped[record.id] = nil
                }
                var stamped = record
                stamped.updatedAt = record.updatedAt.asStamp.roundedToMilliseconds
                let payload: Data
                do {
                    payload = try encoder.encode(stamped)
                } catch {
                    databaseLog.error("Couldn't encode \(RecordCoding.words(T.self, record.id, error), privacy: .public)")
                    result.skipped[record.id] = .notEncoded
                    continue
                }
                let version = RecordVersion(
                    kind: T.kind, uuid: record.id, updatedAt: stamped.updatedAt, schemaVersion: T.schemaVersion, payload: payload,
                    deleted: false)
                if let current = try stored(kind: T.kind, id: record.id), !RecordRules.importReplaces(version, over: current) {
                    result.skipped[record.id] = Self.skipped(T.self, record.id, over: current)
                    continue
                }
                try write(version)
                // Its row is written, so it's stored even if it somehow won't read back.
                result.stored.append(Self.decode(T.self, version, decoder) ?? stamped)
            }
        }
        return result
    }

    /// Soft delete: the record's row keeps its place with `tombstone` set, the payload cleared and
    /// `updatedAt` moved past the last edit, so the deletion beats older copies. One transaction.
    public func delete<T: StoredRecord>(_ type: T.Type, ids: some Collection<UUID>, now: Date) throws(SystemStoreError) {
        try delete([(type, Set(ids))], now: now)
    }

    /// As `delete(_:ids:now:)`, for records of more than one kind: all of them go, or none.
    public func delete(_ records: [(type: any StoredRecord.Type, ids: Set<UUID>)], now: Date) throws(SystemStoreError) {
        guard records.contains(where: { !$0.ids.isEmpty }) else { return }
        try transaction { () throws(SystemStoreError) in
            for (type, ids) in records {
                for id in ids {
                    guard let current = try stored(kind: type.kind, id: id), RecordRules.needsTombstone([current]) else { continue }
                    try write(
                        RecordVersion(
                            kind: type.kind, uuid: id, updatedAt: RecordRules.deletionStamp(now: now, after: current),
                            schemaVersion: type.schemaVersion, payload: Data(), deleted: true))
                }
            }
        }
    }

    /// A record's row as it's stored, whether it's deleted or not: what `putBack` takes.
    public func row(kind: String, id: UUID) throws(SystemStoreError) -> RecordVersion? {
        try openAgainIfClosed()
        return try stored(kind: kind, id: id)
    }

    /// Puts a deleted record back as `row` had it, which was read before the delete. It's stamped `now`, or a millisecond past the deletion
    /// that stands if that's later, whoever made it. A live copy means it's back already, and is left alone. Whether it was written.
    @discardableResult
    public func putBack(_ row: RecordVersion, now: Date) throws(SystemStoreError) -> Bool { try putBack([row], now: now) }

    /// As `putBack(_:now:)`, for several deleted together: all of them are back, or none is. Whether any was written.
    @discardableResult
    public func putBack(_ rows: [RecordVersion], now: Date) throws(SystemStoreError) -> Bool {
        var written = false
        try transaction { () throws(SystemStoreError) in
            for row in rows {
                let current = try stored(kind: row.kind, id: row.uuid)
                if let current, !current.deleted { continue }
                let back: RecordVersion
                do {
                    back = try row.restamped(RecordRules.changeStamp(now: now, after: max(current?.updatedAt ?? row.updatedAt, row.updatedAt)))
                } catch {
                    throw SystemStoreError.database(code: 1, message: "Couldn't put a \(row.kind) back: \(LogWords.of(error))")
                }
                try write(back)
                written = true
            }
        }
        return written
    }

    /// Removes every row of every kind.
    public func eraseAll() throws(SystemStoreError) {
        try transaction { () throws(SystemStoreError) in try connection.run("DELETE FROM record") }
    }

    // MARK: Backup

    /// The whole database (one entry per record, deletions included so they carry over) as a
    /// readable `BackupFile` JSON, with every file in `shared`: without it, none.
    public func exportBackup(app: AppID, created: Date, shared: SharedFiles? = nil) throws(SystemStoreError) -> Data {
        try openAgainIfClosed()
        let records = try allVersions().sorted(by: RecordRules.backupOrder).map(BackupRecord.init)
        let file = BackupFile(app: app, created: created, records: records, shared: shared?.allFiles() ?? [:])
        do {
            return try SystemJSON.encoder(pretty: true).encode(file)
        } catch {
            throw SystemStoreError.database(code: 1, message: "Couldn't write the backup: \(error.localizedDescription)")
        }
    }

    /// `exportBackup(app:created:shared:)`'s bytes, written to `url` with one record in memory at a time: with years of photos the
    /// whole of it is more than a phone gives an app. `url` holds the whole backup or, when this throws, whatever it held
    /// before. Its folder has to be there: while this writes, the file is beside `url`, as `<name>.<uuid>.partial`.
    ///
    /// What's in it is the same too: a row whose id isn't a UUID is left out, a payload that isn't a JSON object or array goes
    /// in as base64, and one that can't be read stops the backup.
    @discardableResult
    public func exportBackup(app: AppID, created: Date, to url: URL, shared: SharedFiles? = nil) throws(SystemStoreError) -> BackupReceipt {
        try openAgainIfClosed()
        let layout = try BackupLayout(BackupFile(app: app, created: created, records: [], shared: shared?.allFiles() ?? [:]))
        let file = try ReplacementFile(for: url)
        defer { file.discard() }
        // One transaction for every read, so what another connection saves meanwhile is in none of them. A read has nothing
        // to keep, so it always ends as a failure does: a transaction left open here would outlive the call.
        try connection.exec("BEGIN")
        defer { rollBack() }

        // Payloads stay behind: listed with them, every photo would be in memory at once. The id as it's stored finds the row
        // again, whatever its case.
        var listed: [(version: RecordVersion, storedID: String)] = []
        try connection.query("SELECT kind, uuid, updatedAt, 0, x'', 0 FROM record") { row in
            if let version = Self.version(row) { listed.append((version, row.text(1))) }
        }
        listed.sort { RecordRules.backupOrder($0.version, $1.version) }

        var receipt = BackupReceipt()
        try file.write(layout.head)
        try connection.prepared(Self.rowByID) { rowByID throws(SystemStoreError) in
            for (index, entry) in listed.enumerated() {
                try beforeBackupRecord?(index)
                guard let version = try Self.stored(rowByID, kind: entry.version.kind, storedID: entry.storedID) else {
                    throw .database(code: 11, message: "Couldn't write the backup: a record that was listed isn't there")
                }
                try file.write(layout.record(BackupRecord(version), isFirst: index == 0))
                guard !version.deleted else { continue }
                receipt.records += 1
                receipt.kinds[version.kind, default: 0] += 1
            }
        }
        try file.write(layout.tail)
        try file.finish()
        receipt.bytes = file.bytes
        databaseLog.notice("Wrote a backup: \(receipt.records) records, \(receipt.bytes) bytes")
        return receipt
    }

    /// Merges a backup into the database: for each record the newest wins (a deletion in the backup
    /// that is newer than the stored copy deletes it). Payloads keep their schema version and migrate
    /// whenever they're read. Throws, changing nothing, if the data isn't a backup, comes from a newer
    /// app version, was written by another app than `app`, or names a path no shared file can have (`SharedFiles.validate`).
    ///
    /// The files the apps share merge into `shared` after the records, the later copy of each staying (`SharedFiles.merge`); without it
    /// they're read past. One of them that this app can't read stays in the backup, and that's no failure (`SharedExchange.readable`). If
    /// any can't be written the records and the others are in: `.sharedFilesNotRestored` says so, with what was restored. Those at `leavingOut`
    /// stay in the backup whatever they are: the app makes them again itself. The summary counts live records restored or updated, and the
    /// files written.
    @discardableResult
    public func importBackup(
        _ data: Data, app: AppID, shared: SharedFiles? = nil, leavingOut: Set<String> = []
    ) throws(SystemStoreError) -> BackupSummary {
        let file: BackupFile
        do {
            file = try BackupFile(data: data)
        } catch let error as SystemStoreError {
            throw error
        } catch {
            throw SystemStoreError.notABackup
        }
        guard file.app == app else { throw SystemStoreError.backupFromOtherApp(file.app) }
        if let shared { try shared.validate(paths: file.shared.keys.sorted()) }
        var summary = BackupSummary()
        try transaction { () throws(SystemStoreError) in
            summary = BackupSummary()
            try connection.prepared(Self.rowByID) { rowByID throws(SystemStoreError) in
                try connection.prepared(Self.replaceRow) { replaceRow throws(SystemStoreError) in
                    for record in file.records {
                        let incoming = RecordVersion(record)
                        let current = try Self.stored(rowByID, kind: record.kind, storedID: record.uuid.uuidString)
                        guard RecordRules.importReplaces(incoming, over: current) else { continue }
                        try Self.write(replaceRow, incoming)
                        if !incoming.deleted {
                            summary.records += 1
                            summary.kinds[incoming.kind, default: 0] += 1
                        }
                    }
                }
            }
        }
        if let shared {
            let readable = SharedExchange.readable(file.shared.filter { !leavingOut.contains($0.key) }) { problem in
                databaseLog.notice("Left a shared file in the backup: \(String(describing: problem), privacy: .public)")
            }
            do {
                try shared.merge(readable, written: &summary.sharedFiles)
            } catch {
                throw .sharedFilesNotRestored(summary, reason: LogWords.of(error))
            }
        }
        databaseLog.notice(
            "Imported a backup from \(file.app.rawValue, privacy: .public): \(summary.records) records, \(summary.sharedFiles) shared files")
        return summary
    }

    // MARK: Internals

    /// Why a record wasn't written over the stored copy, for a save and an insert alike.
    private static func skipped<T: StoredRecord>(_ type: T.Type, _ id: UUID, over current: RecordVersion) -> RecordOutcome {
        guard !current.deleted && current.schemaVersion > T.schemaVersion else {
            databaseLog.debug("Ignored an older \(T.kind, privacy: .public) \(id, privacy: .public)")
            return .notNewer
        }
        databaseLog.notice(
            "Not overwriting \(T.kind, privacy: .public) \(id, privacy: .public): stored at schema \(current.schemaVersion), this app knows \(T.schemaVersion)"
        )
        return .newerSchemaStored
    }

    /// Runs `body` in one transaction: committed if it returns, rolled back if it or the commit throws. What it throws
    /// is that first failure, whatever becomes of the rollback.
    private func transaction(_ body: () throws(SystemStoreError) -> Void) throws(SystemStoreError) {
        try openAgainIfClosed()
        try connection.exec("BEGIN IMMEDIATE")
        var failure: SystemStoreError?
        do throws(SystemStoreError) {
            try body()
            if let injected = nextCommitFailure {
                nextCommitFailure = nil
                throw injected
            }
            try connection.exec("COMMIT")
        } catch {
            failure = error
        }
        guard let failure else { return }
        rollBack()
        throw failure
    }

    /// Ends the transaction a failure left open, or a backup's read, if there is one: SQLite rolls some back itself, on a full
    /// disk for one, and a `ROLLBACK` then could only fail.
    ///
    /// A transaction that can't be rolled back can't stay either: every read would show the batch that failed, and every
    /// write would be refused. So the connection is closed, which drops what wasn't committed, and the next call opens the
    /// file again (`openAgainIfClosed`). A database in memory went with its connection, and refuses every call from then on.
    private func rollBack() {
        guard connection.isInTransaction else { return }
        do throws(SystemStoreError) {
            if let injected = nextRollbackFailure {
                nextRollbackFailure = nil
                throw injected
            }
            try connection.exec("ROLLBACK")
            return
        } catch {
            databaseLog.error("Couldn't roll back: \(String(describing: error), privacy: .public)")
        }
        connection.close()
    }

    private static let columns = "kind, uuid, updatedAt, schemaVersion, payload, tombstone"

    private static func version(_ row: SQLiteRow) -> RecordVersion? {
        guard let uuid = UUID(uuidString: row.text(1)) else {
            databaseLog.error("Skipped a \(row.text(0), privacy: .public) row with an id that isn't a UUID")
            return nil
        }
        return RecordVersion(
            kind: row.text(0), uuid: uuid, updatedAt: Date(wholeMilliseconds: row.int(2)),
            schemaVersion: schemaVersion(row.int(3), as: Int.self), payload: row.blob(4), deleted: row.int(5) != 0)
    }

    /// A row's schema version as an `Int`, which holds 32 bits on an `armeabi-v7a` phone. One too big for it
    /// is the biggest there is: a newer app's, so it isn't shown, or written over by a save.
    static func schemaVersion<I: FixedWidthInteger>(_ column: Int64, as type: I.Type) -> I { I(exactly: column) ?? .max }

    private func versions(of kind: String) throws(SystemStoreError) -> [RecordVersion] {
        var found: [RecordVersion] = []
        try connection.query("SELECT \(Self.columns) FROM record WHERE kind = ?1", [.text(kind)]) { row in
            if let version = Self.version(row) { found.append(version) }
        }
        return found
    }

    private func allVersions() throws(SystemStoreError) -> [RecordVersion] {
        var found: [RecordVersion] = []
        try connection.query("SELECT \(Self.columns) FROM record") { row in
            if let version = Self.version(row) { found.append(version) }
        }
        return found
    }

    private func stored(kind: String, id: UUID) throws(SystemStoreError) -> RecordVersion? {
        try stored(kind: kind, storedID: id.uuidString)
    }

    private func stored(kind: String, storedID: String) throws(SystemStoreError) -> RecordVersion? {
        try connection.prepared(Self.rowByID) { rowByID throws(SystemStoreError) in
            try Self.stored(rowByID, kind: kind, storedID: storedID)
        }
    }

    private func write(_ version: RecordVersion) throws(SystemStoreError) {
        try connection.prepared(Self.replaceRow) { replaceRow throws(SystemStoreError) in try Self.write(replaceRow, version) }
    }

    private static let rowByID = "SELECT \(columns) FROM record WHERE kind = ?1 AND uuid = ?2"

    private static func stored(_ rowByID: SQLiteStatement, kind: String, storedID: String) throws(SystemStoreError) -> RecordVersion? {
        var found: RecordVersion?
        try rowByID.query([.text(kind), .text(storedID)]) { row in found = version(row) }
        return found
    }

    private static let replaceRow = """
        INSERT INTO record (kind, uuid, updatedAt, schemaVersion, payload, tombstone) VALUES (?1, ?2, ?3, ?4, ?5, ?6)
        ON CONFLICT (kind, uuid) DO UPDATE SET
            updatedAt = excluded.updatedAt, schemaVersion = excluded.schemaVersion,
            payload = excluded.payload, tombstone = excluded.tombstone
        """

    private static func write(_ replaceRow: SQLiteStatement, _ version: RecordVersion) throws(SystemStoreError) {
        try replaceRow.query(
            [
                .text(version.kind), .text(version.uuid.uuidString), .integer(version.updatedAt.wholeMilliseconds),
                .integer(Int64(version.schemaVersion)), .blob(version.payload), .integer(version.deleted ? 1 : 0),
            ]
        ) { _ in }
    }

    private static func decode<T: StoredRecord>(_ type: T.Type, _ version: RecordVersion, _ decoder: JSONDecoder) -> T? {
        guard !version.deleted else { return nil }
        do {
            return try RecordCoding.decode(T.self, payload: version.payload, schemaVersion: version.schemaVersion, decoder: decoder)
        } catch {
            databaseLog.error("Couldn't read \(RecordCoding.words(T.self, version.uuid, error), privacy: .public)")
            return nil
        }
    }
}
