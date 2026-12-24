import Foundation
import OSLog
import Observation
import SwiftData
import Synchronization
import SystemCore
import SystemRecords

let storeLog = Logger(subsystem: "dev.svindland.stadig", category: "store")

/// An app's own database: every record kind in one SwiftData model, synced through the app's
/// private CloudKit database when it can be, and readable as plain `StoredRecord` values.
///
/// Newest wins, to the millisecond, everywhere: on save, on import, and when CloudKit has delivered
/// more than one row for the same record. Reads migrate older payloads in memory; a row is only
/// rewritten at the new schema version when the record is next saved, so a device still running the
/// previous app version can keep reading it until then.
@MainActor @Observable
public final class RecordStore {
    nonisolated static let iCloudStatus = "iCloud"
    nonisolated static let localStatus = "This device only"
    nonisolated static let memoryStatus = "Memory only"

    /// Bumps on every local change (save, delete, erase, import) and when CloudKit delivers remote
    /// changes. `all` and `get` read it, so a SwiftUI view that calls them re-renders on its own.
    /// `revision(of:)` says which kinds moved.
    public private(set) var revision: Int = 0
    /// Where the data lives, in words: "iCloud", "This device only" or "Memory only".
    public private(set) var syncStatus: String
    /// What CloudKit last reported doing for this store: syncing, up to date, or failing and why.
    public private(set) var syncState: SyncState
    /// The CloudKit container the store syncs with; nil when it keeps its data on this device.
    public let cloudKitContainer: String?

    private let name: String
    private let container: ModelContainer?
    private let storeURL: URL?
    /// Who this instance's saves are by in the store's history. The remote-change notification fires
    /// for every save, this process's own included, so this is how a refresh tells CloudKit's
    /// changes (and another process's) from the echo of a save it already accounted for.
    private let author: String
    @ObservationIgnored private var context: ModelContext?
    /// Decoded `all` results by record kind, each a `DecodedKind`. A local save or delete patches its
    /// own kind in place, so logging a food decodes that food and not every other, and leaves the
    /// other kinds alone. A remote change patches in the records it touched, read from the store's
    /// history. An erase, a restore, a big batch, a remote change too big or too unclear to patch
    /// (one that removed rows outright), or a save that failed drops them instead, to be read again.
    @ObservationIgnored private var cache: [String: any CachedKind] = [:]
    /// The `revision` at which each kind last changed, and at which every kind did (an erase, or a
    /// remote change that couldn't be patched).
    @ObservationIgnored private var kindRevisions: [String: Int] = [:]
    @ObservationIgnored private var everyKindRevision = 0
    @ObservationIgnored private var remoteObserver: NotificationObservation?
    @ObservationIgnored private var syncObserver: NotificationObservation?
    /// The store's identifier in CloudKit's events, read from its file the first time one arrives.
    @ObservationIgnored private var eventIdentifier: String?
    /// Asks iCloud why it turns this store's records down, which the event can't say; nil off
    /// iCloud. Tests swap it.
    @ObservationIgnored var askWhyRefused: (@Sendable () async -> String?)?
    /// That question, asked once a launch, at the first export turned down.
    @ObservationIgnored private(set) var refusalQuestion: Task<Void, Never>?
    /// What the next save throws, as a full disk would, rolled back like any failed save. Tests set it.
    @ObservationIgnored var nextSaveFailure: (any Error)?
    @ObservationIgnored private var remoteRefresh: Task<Void, Never>?
    @ObservationIgnored private var remoteChangeNoticed: ContinuousClock.Instant?
    /// The newest history transaction already accounted for.
    @ObservationIgnored private var historyToken: DefaultHistoryToken?
    @ObservationIgnored private var changeObservers: [WeakChangeObservation] = []
    /// How many times a record's rows were looked for by reading the whole table. Tests hold it still.
    @ObservationIgnored private(set) var tableSearches = 0

    /// A burst of remote-change notifications (a CloudKit import posts several) waits for this much
    /// quiet before refreshing, but never longer than `remoteMaxDelay` after the first, so a long
    /// import still shows up as it lands.
    static let remoteQuietPeriod: Duration = .milliseconds(250)
    static let remoteMaxDelay: Duration = .seconds(1)
    /// The most rows a remote change patches into the caches. Past it (a new device's first sync, a
    /// restore on another device) reading each changed kind whole is quicker than placing each
    /// record in turn.
    static let remotePatchLimit = 256
    private static let rowEntity = Schema.entityName(for: RecordRow.self)

    /// `cloudKitContainer`: e.g. "iCloud.dev.svindland.stadig.lift"; nil or `inMemory` keeps the data on
    /// this device only. If the CloudKit store can't open, falls back to a local store at the same
    /// file, then to memory, logging why. Never crashes.
    public convenience init(name: String, cloudKitContainer: String?, inMemory: Bool = false) {
        self.init(name: name, cloudKitContainer: cloudKitContainer, inMemory: inMemory, directory: nil)
    }

    /// `directory` overrides where the store file goes (Application Support/SystemStore by default).
    init(name: String, cloudKitContainer: String?, inMemory: Bool, directory: URL?) {
        self.name = name
        let author = "RecordStore-\(UUID().uuidString)"
        self.author = author
        let schema = Schema(versionedSchema: RecordStoreSchemaV1.self)
        var candidates: [(status: String, configuration: ModelConfiguration, url: URL?)] = []
        if !inMemory {
            let folder = directory ?? URL.applicationSupportDirectory.appending(path: "SystemStore", directoryHint: .isDirectory)
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                let url = folder.appending(path: "\(name).store", directoryHint: .notDirectory)
                if let cloudKitContainer, Bundle.main.bundleIdentifier == nil {
                    // A command-line tool or test runner: CloudKit's push registration asserts on a
                    // missing bundle identifier when the store is torn down, crashing the process.
                    storeLog.notice("\(name, privacy: .public): no bundle identifier, so no CloudKit (\(cloudKitContainer, privacy: .public))")
                } else if let cloudKitContainer {
                    candidates.append(
                        (
                            Self.iCloudStatus,
                            ModelConfiguration(name, schema: schema, url: url, cloudKitDatabase: .private(cloudKitContainer)),
                            url
                        ))
                }
                candidates.append((Self.localStatus, ModelConfiguration(name, schema: schema, url: url, cloudKitDatabase: .none), url))
            } catch {
                storeLog.error(
                    "\(name, privacy: .public): can't create \(folder.path(percentEncoded: false), privacy: .public): \(String(describing: error), privacy: .public)"
                )
            }
        }
        candidates.append(
            (
                Self.memoryStatus,
                ModelConfiguration(name, schema: schema, isStoredInMemoryOnly: true, groupContainer: .none, cloudKitDatabase: .none),
                nil
            ))

        var opened: (container: ModelContainer, status: String, url: URL?)?
        for candidate in candidates {
            do {
                let container = try ModelContainer(
                    for: schema, migrationPlan: RecordStoreMigrationPlan.self,
                    configurations: [candidate.configuration])
                opened = (container, candidate.status, candidate.url)
                break
            } catch {
                storeLog.error(
                    "\(name, privacy: .public): couldn't open the \(candidate.status, privacy: .public) store: \(String(describing: error), privacy: .public)"
                )
            }
        }

        container = opened?.container
        storeURL = opened?.url
        syncStatus = opened?.status ?? "Unavailable"
        let place: SyncState.Place =
            switch opened?.status {
            case Self.iCloudStatus: .iCloud
            case Self.localStatus: .thisDevice
            case Self.memoryStatus: .memory
            default: .unavailable
            }
        syncState = SyncState(place: place)
        self.cloudKitContainer = place == .iCloud ? cloudKitContainer : nil
        context = opened.map { Self.makeContext($0.container, author: author) }

        if let opened {
            if opened.status != candidates.first?.status {
                storeLog.notice("\(name, privacy: .public): fell back to \(opened.status, privacy: .public)")
            }
        } else {
            storeLog.fault("\(name, privacy: .public): no store could be opened; reads are empty and writes are dropped")
        }

        if storeURL != nil {
            historyToken = newestHistoryToken()
            // NSPersistentStoreRemoteChangeNotification, with the store's URL under NSPersistentStoreURLKey
            // ("storeURL"): posted when CloudKit imports changes, when another process writes the
            // store, and after this store's own saves (which the refresh tells apart by author).
            let token = NotificationCenter.default.addObserver(
                forName: Notification.Name("NSPersistentStoreRemoteChangeNotification"), object: nil, queue: .main
            ) { [weak self] note in
                let changedURL = note.userInfo?["storeURL"] as? URL
                MainActor.assumeIsolated { self?.storeChangedRemotely(at: changedURL) }
            }
            remoteObserver = NotificationObservation(token)
        }
        if place == .iCloud, let cloudKitContainer {
            syncObserver = SyncEvent.observe { [weak self] event, store in self?.received(event, fromStore: store) }
            let recordType = "CD_\(Self.rowEntity)"
            askWhyRefused = { await SyncProblem.missingRecordType(recordType, inContainer: cloudKitContainer) }
        }
    }

    // MARK: Observing

    /// The `revision` at which records of this type last changed: a local save, delete or import of
    /// the kind, an erase, or a remote change that touched the kind (or one too big to tell, which
    /// counts for every kind). An app model can skip re-reading the kinds that didn't move.
    public func revision<T: StoredRecord>(of type: T.Type) -> Int {
        _ = revision
        return max(kindRevisions[T.kind] ?? 0, everyKindRevision)
    }

    /// Calls `handler` on the main actor when changes made elsewhere arrive (CloudKit importing
    /// another device's edits, or another process writing the store), once per burst, after
    /// `revision` has moved and the caches are brought up to date. This store's own writes don't call it: the
    /// caller made them and knows. Keep the returned token alive; releasing it stops the calls.
    public func observeChanges(_ handler: @escaping @MainActor @Sendable () -> Void) -> AnyObject {
        let observation = RecordStoreObservation(handler)
        changeObservers.removeAll { $0.observation == nil }
        changeObservers.append(WeakChangeObservation(observation: observation))
        return observation
    }

    // MARK: Reading

    /// Every live record of a type: decoded, migrated if stored at an older schema version,
    /// de-duplicated by id keeping the newest `updatedAt`, deletions excluded. Newest first. Records
    /// written by a newer app version (a schema version this type doesn't know) are left out.
    public func all<T: StoredRecord>(_ type: T.Type) -> [T] {
        _ = revision
        if let cached = cache[T.kind] as? DecodedKind<T> { return cached.records }
        let decoded = decodeAll(T.self)
        cache[T.kind] = decoded
        return decoded.records
    }

    /// `all`, read from the rows.
    private func decodeAll<T: StoredRecord>(_ type: T.Type) -> DecodedKind<T> {
        var newest: [UUID: RecordVersion] = [:]
        var decoded = DecodedKind<T>()
        for row in fetchRows(kind: T.kind) {
            let version = RecordVersion(row, kind: T.kind)
            decoded.rowIDs[version.uuid, default: []].append(row.persistentModelID)
            if let current = newest[version.uuid], !current.precedes(version) { continue }
            newest[version.uuid] = version
        }
        let live = newest.values.filter { !$0.deleted }
        // Sorted by their places, which are quicker to move about than the records.
        let order = live.indices.map { (position: RecordOrder(live[$0]), index: $0) }.sorted { $0.position.comesBefore($1.position) }
        for (record, entry) in zip(Self.decodeAll(T.self, order.map { live[$0.index] }), order) {
            if let record { decoded.append(record, at: entry.position) }
        }
        return decoded
    }

    /// How many records a core decodes before it takes some more: enough that sharing them out costs
    /// next to nothing, and few enough that a year of workouts, which are big, still goes around.
    nonisolated static let decodeBatch = 32

    /// Each version decoded, in the order given, nil where it can't be. A few batches or more go over
    /// every core at once: opening an app waits for years of records here, and each decodes by itself.
    nonisolated static func decodeAll<T: StoredRecord>(_ type: T.Type, _ versions: [RecordVersion]) -> [T?] {
        let batches = stride(from: 0, to: versions.count, by: decodeBatch).map { $0..<min($0 + decodeBatch, versions.count) }
        guard batches.count > 1 else {
            let decoder = SystemJSON.decoder()
            return versions.map { decode(T.self, $0, decoder) }
        }
        let decoded = Mutex([[T?]](repeating: [], count: batches.count))
        DispatchQueue.concurrentPerform(iterations: batches.count) { i in
            let decoder = SystemJSON.decoder()
            let records = versions[batches[i]].map { decode(T.self, $0, decoder) }
            decoded.withLock { $0[i] = records }
        }
        return decoded.withLock { $0.flatMap(\.self) }
    }

    /// The ids of the records of a type whose newest copy is a deletion, made on this device or
    /// synced from another. A record that's only missing (not synced yet, or left behind with an
    /// iCloud account this device signed out of) or that this app version can't read isn't among
    /// them, so whatever acts on deletions (taking a copy out of Health, say) never mistakes those
    /// for one.
    public func deletedIDs<T: StoredRecord>(_ type: T.Type) -> Set<UUID> {
        _ = revision
        var newest: [UUID: RecordVersion] = [:]
        for row in fetchRows(kind: T.kind) {
            let version = RecordVersion(row, kind: T.kind)
            if let current = newest[version.uuid], !current.precedes(version) { continue }
            newest[version.uuid] = version
        }
        return Set(newest.values.filter(\.deleted).map(\.uuid))
    }

    /// One record, or nil if it doesn't exist, was deleted, or can't be read by this app version.
    public func get<T: StoredRecord>(_ type: T.Type, id: UUID) -> T? {
        _ = revision
        guard let version = Self.newest(rows(of: id, kind: T.kind)) else { return nil }
        return Self.decode(T.self, version, SystemJSON.decoder())
    }

    // MARK: Writing

    /// Upserts by (kind, id). A record older than the stored copy (by `updatedAt`, to the
    /// millisecond) is ignored, as is a write over a copy saved by a newer app version. Set
    /// `updatedAt` to now before saving an edit.
    public func save<T: StoredRecord>(_ record: T) {
        save([record])
    }

    public func save<T: StoredRecord>(_ records: [T]) {
        guard let context, !records.isEmpty else { return }
        let encoder = SystemJSON.encoder()
        let bulk = records.count > 32
        var rowsByID: [UUID: [RecordRow]] = bulk ? Dictionary(grouping: fetchRows(kind: T.kind), by: \.uuid) : [:]
        var changes = 0
        // What each record's rows now hold: the last write of it in the batch.
        var written: [UUID: WrittenRecord] = [:]
        for record in records {
            var stamped = record
            stamped.updatedAt = record.updatedAt.asStamp.roundedToMilliseconds
            let payload: Data
            do {
                payload = try encoder.encode(stamped)
            } catch {
                storeLog.error(
                    "Couldn't encode \(T.kind, privacy: .public) \(record.id, privacy: .public): \(String(describing: error), privacy: .public)")
                continue
            }
            let rows = rowsByID[record.id] ?? (bulk ? [] : self.rows(of: record.id, kind: T.kind))
            rowsByID[record.id] = rows
            let incoming = RecordVersion(
                kind: T.kind, uuid: record.id, updatedAt: stamped.updatedAt,
                schemaVersion: T.schemaVersion, payload: payload, deleted: false)
            let current = Self.newest(rows)
            switch RecordRules.save(incoming, over: current, knownSchema: T.schemaVersion) {
            case .write: break
            case .olderThanStored:
                storeLog.debug("Ignored an older \(T.kind, privacy: .public) \(record.id, privacy: .public)")
                continue
            case .newerSchemaStored:
                storeLog.notice(
                    "Not overwriting \(T.kind, privacy: .public) \(record.id, privacy: .public): stored at schema \(current?.schemaVersion ?? 0), this app knows \(T.schemaVersion)"
                )
                continue
            }
            let result = write(incoming, into: rows, context: context)
            rowsByID[record.id] = result.rows
            if result.changed {
                changes += 1
                written[record.id] = WrittenRecord(version: incoming, rows: result.rows)
            }
        }
        // A big batch (an import, sample data) is read again in one go rather than patched in record
        // by record, each a search and a shift of the whole list.
        commit(changes, kind: T.kind, context, patch: bulk ? nil : { self.patchCache(T.self, with: Array(written.values)) })
    }

    /// Saves records just made, with ids nothing else has, and returns them as stored (dates to the
    /// millisecond), or nothing when the save failed and none of them are. `save` without looking
    /// for an earlier copy: finding one by id reads the whole table, which over years of records is
    /// most of what a save costs.
    @discardableResult
    public func insert<T: StoredRecord>(_ records: [T]) -> [T] {
        guard let context, !records.isEmpty else { return [] }
        let encoder = SystemJSON.encoder()
        let decoder = SystemJSON.decoder()
        var written: [WrittenRecord] = []
        var stored: [T] = []
        for record in records {
            var stamped = record
            stamped.updatedAt = record.updatedAt.asStamp.roundedToMilliseconds
            let payload: Data
            do {
                payload = try encoder.encode(stamped)
            } catch {
                storeLog.error(
                    "Couldn't encode \(T.kind, privacy: .public) \(record.id, privacy: .public): \(String(describing: error), privacy: .public)")
                continue
            }
            let version = RecordVersion(
                kind: T.kind, uuid: record.id, updatedAt: stamped.updatedAt, schemaVersion: T.schemaVersion, payload: payload, deleted: false)
            written.append(WrittenRecord(version: version, rows: write(version, into: [], context: context).rows))
            if let saved = Self.decode(T.self, version, decoder) { stored.append(saved) }
        }
        let saved = commit(written.count, kind: T.kind, context, patch: written.count > 32 ? nil : { self.patchCache(T.self, with: written) })
        return saved ? stored : []
    }

    /// Soft delete: the record's rows keep their place with `deleted` set, the payload cleared and
    /// `updatedAt` moved past the last edit, so the deletion syncs and beats older copies.
    public func delete<T: StoredRecord>(_ type: T.Type, id: UUID) {
        delete(type, ids: [id])
    }

    /// `delete` for several records in one save, so a batch is one change to read and to sync.
    public func delete<T: StoredRecord>(_ type: T.Type, ids: some Collection<UUID>) {
        guard let context, !ids.isEmpty else { return }
        let bulk = ids.count > 32
        let rowsByID: [UUID: [RecordRow]] = bulk ? Dictionary(grouping: fetchRows(kind: T.kind), by: \.uuid) : [:]
        var tombstones: [WrittenRecord] = []
        var changes = 0
        for id in Set(ids) {
            let rows = rowsByID[id] ?? (bulk ? [] : self.rows(of: id, kind: T.kind))
            guard let current = Self.newest(rows), RecordRules.needsTombstone(rows.map { RecordVersion($0) }) else { continue }
            let stamp = RecordRules.deletionStamp(now: Date(), after: current)
            let tombstone = RecordVersion(
                kind: T.kind, uuid: id, updatedAt: stamp, schemaVersion: T.schemaVersion,
                payload: Data(), deleted: true)
            let result = write(tombstone, into: rows, context: context)
            tombstones.append(WrittenRecord(version: tombstone, rows: result.rows))
            if result.changed { changes += 1 }
        }
        commit(changes, kind: T.kind, context, patch: bulk ? nil : { self.patchCache(T.self, with: tombstones) })
    }

    /// Removes every row of every kind. With iCloud on, that erases the data on every device.
    public func eraseAll() {
        guard let context else { return }
        do {
            for row in try context.fetch(FetchDescriptor<RecordRow>()) {
                context.delete(row)
            }
            try context.save()
        } catch {
            storeLog.error("\(self.name, privacy: .public): erase failed: \(String(describing: error), privacy: .public)")
            context.rollback()
        }
        changed(kinds: nil)
    }

    // MARK: Backup

    /// The whole database (one entry per record, deletions included so they carry over) plus every
    /// file in the shared container, as a readable `BackupFile` JSON.
    public func exportBackup(app: AppID, shared: SharedContainer?) throws -> Data {
        try Self.writeBackup(app: app, records: backupRecords(), shared: shared)
    }

    /// `exportBackup`, encoding off the main actor: for a store with years of records the JSON takes
    /// seconds. Only reading the rows happens here.
    public func exportBackup(app: AppID, shared: SharedContainer?) async throws -> Data {
        let records = try backupRecords()
        return try await Self.writeBackupDetached(app: app, records: records, shared: shared)
    }

    /// Merges a backup into the store: for each record the newest `updatedAt` wins (a deletion in
    /// the backup that is newer than the stored copy deletes it). Payloads keep their schema version
    /// and are migrated whenever they're read, so a backup from an older app version restores. Shared
    /// files merge the same way (see `SharedContainer.restore`). Throws, changing nothing, if the data
    /// isn't a backup, was written by another app than `app` (record kinds like "settings" and
    /// "session" mean different things in each app), comes from a newer app version, or names an
    /// invalid shared path. If writing the shared files fails after the records were saved, that
    /// error is thrown with the records already restored and `revision` moved, so reload either way.
    ///
    /// The summary counts what changed: live records restored or updated, by kind, and shared files written.
    @discardableResult
    public func importBackup(_ data: Data, app: AppID, shared: SharedContainer?) throws -> BackupSummary {
        try restore(BackupFile(data: data), app: app, shared: shared)
    }

    /// `importBackup`, reading the file off the main actor first: the JSON is the slow part of a big
    /// backup. The merge itself runs here.
    @discardableResult
    public func importBackup(_ data: Data, app: AppID, shared: SharedContainer?) async throws -> BackupSummary {
        let file = try await Self.readBackupDetached(data)
        return try restore(file, app: app, shared: shared)
    }

    private func backupRecords() throws -> [BackupRecord] {
        guard let context else { throw SystemStoreError.storeUnavailable }
        var newest: [RowKey: RecordVersion] = [:]
        for row in try context.fetch(FetchDescriptor<RecordRow>()) {
            let version = RecordVersion(row)
            let key = RowKey(kind: row.kind, uuid: row.uuid)
            if let current = newest[key], !current.precedes(version) { continue }
            newest[key] = version
        }
        return newest.values
            .sorted(by: RecordRules.backupOrder)
            .map(BackupRecord.init)
    }

    nonisolated private static func writeBackup(app: AppID, records: [BackupRecord], shared: SharedContainer?) throws -> Data {
        let file = BackupFile(app: app, created: Date(), records: records, shared: shared?.allFiles() ?? [:])
        return try SystemJSON.encoder(pretty: true).encode(file)
    }

    /// `@concurrent`, so it runs on the global executor rather than the caller's (main) actor, also
    /// if the package turns on nonisolated(nonsending) by default.
    @concurrent nonisolated private static func writeBackupDetached(
        app: AppID, records: [BackupRecord],
        shared: SharedContainer?
    ) async throws -> Data {
        try writeBackup(app: app, records: records, shared: shared)
    }

    @concurrent nonisolated private static func readBackupDetached(_ data: Data) async throws -> BackupFile {
        try BackupFile(data: data)
    }

    private func restore(_ file: BackupFile, app: AppID, shared: SharedContainer?) throws -> BackupSummary {
        guard file.app == app else { throw SystemStoreError.backupFromOtherApp(file.app) }
        guard let context else { throw SystemStoreError.storeUnavailable }
        if let shared { try shared.validate(paths: file.shared.keys) }

        var rowsByKey = Dictionary(grouping: try context.fetch(FetchDescriptor<RecordRow>())) { RowKey(kind: $0.kind, uuid: $0.uuid) }
        var summary = BackupSummary()
        var changedKinds: Set<String> = []
        for record in file.records {
            let incoming = RecordVersion(record)
            let key = RowKey(kind: record.kind, uuid: record.uuid)
            let rows = rowsByKey[key] ?? []
            guard RecordRules.importReplaces(incoming, over: Self.newest(rows)) else { continue }
            let result = write(incoming, into: rows, context: context)
            rowsByKey[key] = result.rows
            guard result.changed else { continue }
            changedKinds.insert(incoming.kind)
            if !incoming.deleted {
                summary.records += 1
                summary.kinds[incoming.kind, default: 0] += 1
            }
        }
        if !changedKinds.isEmpty {
            do {
                try context.save()
            } catch {
                context.rollback()
                changed(kinds: changedKinds)
                throw error
            }
            // Before the shared files, so a failure writing them can't leave the records saved but
            // the caches and `revision` saying they aren't.
            changed(kinds: changedKinds)
        }
        if let shared, !file.shared.isEmpty {
            summary.sharedFiles = try shared.merge(file.shared)
        }
        storeLog.notice(
            "\(self.name, privacy: .public): imported a backup from \(file.app.rawValue, privacy: .public): \(summary.records) records, \(summary.sharedFiles) shared files"
        )
        return summary
    }

    // MARK: Internals

    private static func makeContext(_ container: ModelContainer, author: String) -> ModelContext {
        let context = ModelContext(container)
        context.autosaveEnabled = false
        context.author = author
        return context
    }

    /// The row that speaks for a record when CloudKit has delivered more than one.
    private static func newest(_ rows: [RecordRow]) -> RecordVersion? {
        RecordRules.newest(rows.map { RecordVersion($0) })
    }

    /// Every row of one record. `RecordRow` has no index on its id, so finding one by it reads the
    /// whole table, most of what an edit cost over years of records; reading a kind remembers where
    /// its rows are instead. (An index wouldn't reach stores people already have without a migration,
    /// after which CloudKit imports everything again: agent-docs/decisions.md.)
    ///
    /// Searches the table for a record it doesn't know, and whenever what it remembers may be short
    /// of a row: a row has gone, or someone else has written since the store last read their changes.
    private func rows(of id: UUID, kind: String) -> [RecordRow] {
        if !changedElsewhere, let ids = cache[kind]?.rowIDs[id] {
            let rows = fetchRows(FetchDescriptor(predicate: #Predicate { ids.contains($0.persistentModelID) }), kind: kind)
            if rows.count == ids.count { return rows }
        }
        tableSearches += 1
        return fetchRows(FetchDescriptor(predicate: #Predicate { $0.kind == kind && $0.uuid == id }), kind: kind)
    }

    private func fetchRows(kind: String) -> [RecordRow] {
        fetchRows(FetchDescriptor(predicate: #Predicate { $0.kind == kind }), kind: kind)
    }

    private func fetchRows(_ descriptor: FetchDescriptor<RecordRow>, kind: String) -> [RecordRow] {
        guard let context else { return [] }
        do {
            return try context.fetch(descriptor)
        } catch {
            storeLog.error("Couldn't fetch \(kind, privacy: .public) rows: \(String(describing: error), privacy: .public)")
            return []
        }
    }

    nonisolated static func decode<T: StoredRecord>(_ type: T.Type, _ version: RecordVersion, _ decoder: JSONDecoder) -> T? {
        guard !version.deleted else { return nil }
        do {
            return try RecordCoding.decode(T.self, payload: version.payload, schemaVersion: version.schemaVersion, decoder: decoder)
        } catch {
            storeLog.error(
                "Couldn't read \(T.kind, privacy: .public) \(version.uuid, privacy: .public): \(String(describing: error), privacy: .public)")
            return nil
        }
    }

    /// Writes `version` into every row of its record, so duplicate rows converge, or into a new row.
    private func write(_ version: RecordVersion, into rows: [RecordRow], context: ModelContext) -> (rows: [RecordRow], changed: Bool) {
        guard !rows.isEmpty else {
            let row = RecordRow(
                kind: version.kind, uuid: version.uuid, updatedAt: version.updatedAt,
                schemaVersion: version.schemaVersion, payload: version.payload, deleted: version.deleted)
            context.insert(row)
            return ([row], true)
        }
        var changed = false
        for row in rows {
            if row.updatedAt == version.updatedAt && row.schemaVersion == version.schemaVersion
                && row.tombstone == version.deleted && row.payload == version.payload
            {
                continue
            }
            row.updatedAt = version.updatedAt
            row.schemaVersion = version.schemaVersion
            row.payload = version.payload
            row.tombstone = version.deleted
            changed = true
        }
        return (rows, changed)
    }

    /// Saves a write to one kind, records the change and says whether it was saved. `patch` brings
    /// the kind's decoded cache up to date once the save has gone through; without one, or when the
    /// save fails and is rolled back, the cache is dropped and read again.
    @discardableResult
    private func commit(_ changes: Int, kind: String, _ context: ModelContext, patch: (() -> Void)? = nil) -> Bool {
        guard changes > 0 else { return false }
        var saved = false
        do {
            if let failure = nextSaveFailure {
                nextSaveFailure = nil
                throw failure
            }
            try context.save()
            saved = true
            patch?()
        } catch {
            storeLog.error("\(self.name, privacy: .public): save failed: \(String(describing: error), privacy: .public)")
            context.rollback()
        }
        changed(kinds: [kind], cachePatched: saved && patch != nil)
        return saved
    }

    /// Patches a kind's decoded `all`, if it has been read, with versions just saved: each takes its
    /// place in the order (a deletion or a payload that won't decode just leaves). A saved record is
    /// decoded from the payload it was stored as, so the cache holds what a fresh read would, dates
    /// to the millisecond and all.
    private func patchCache<T: StoredRecord>(_ type: T.Type, with written: [WrittenRecord]) {
        patchCache(kind: T.kind, with: written)
    }

    /// `patchCache` for a kind known only by name, as a remote change names them.
    private func patchCache(kind: String, with written: [WrittenRecord]) {
        guard var decoded = cache.removeValue(forKey: kind) else { return }
        decoded.patch(with: written, decoder: SystemJSON.decoder())
        cache[kind] = decoded
    }

    /// Records that `kinds` changed (nil: every kind), dropping their decoded caches unless the
    /// caller has just patched them.
    private func changed(kinds: Set<String>?, cachePatched: Bool = false) {
        revision += 1
        if let kinds {
            for kind in kinds {
                if !cachePatched { cache[kind] = nil }
                kindRevisions[kind] = revision
            }
        } else {
            cache.removeAll()
            kindRevisions.removeAll()
            everyKindRevision = revision
        }
    }

    /// Coalesces a burst of remote-change notifications into one refresh (see `remoteQuietPeriod`).
    func storeChangedRemotely(at url: URL?) {
        if let url, let storeURL,
            url.resolvingSymlinksInPath().standardizedFileURL != storeURL.resolvingSymlinksInPath().standardizedFileURL
        {
            return
        }
        let now = ContinuousClock.now
        let first = remoteChangeNoticed ?? now
        remoteChangeNoticed = first
        remoteRefresh?.cancel()
        let deadline = min(now + Self.remoteQuietPeriod, first + Self.remoteMaxDelay)
        remoteRefresh = Task { [weak self] in
            try? await Task.sleep(until: deadline, clock: .continuous)
            guard !Task.isCancelled else { return }
            self?.refreshAfterRemoteChange()
        }
    }

    /// A CloudKit event, for this store or another one in the process (the family's).
    func received(_ event: SyncEvent, fromStore identifier: String) {
        if eventIdentifier == nil, let storeURL { eventIdentifier = SyncEvent.storeIdentifier(at: storeURL) }
        guard identifier == eventIdentifier else { return }
        if event.kind == .import, event.ended != nil {
            // The import's rows are in the store by now. Read them before saying it's over, so what
            // waits on the import (`ICloudArrival`) finds the data with it, not a moment later when
            // the remote-change notification's quiet period is up.
            remoteRefresh?.cancel()
            refreshAfterRemoteChange()
        }
        changingSyncState { $0.apply(event) }
        if event.kind == .export, event.refused, refusalQuestion == nil, let askWhyRefused {
            refusalQuestion = Task { [weak self] in
                guard let reason = await askWhyRefused() else { return }
                self?.changingSyncState { $0.explainRefusals(reason) }
            }
        }
    }

    private func changingSyncState(_ change: (inout SyncState) -> Void) {
        let before = syncState.problem
        change(&syncState)
        if let problem = syncState.problem, problem != before {
            storeLog.error("\(self.name, privacy: .public): iCloud isn't syncing: \(problem, privacy: .public)")
        } else if before != nil, syncState.problem == nil {
            storeLog.notice("\(self.name, privacy: .public): iCloud is syncing again")
        }
    }

    /// When the store holds changes this instance didn't make: a fresh context, so no stale object
    /// survives, every cache cleared, a revision bump and the observers told. The echo of this
    /// store's own saves changes nothing; they were accounted for when they were made.
    private func refreshAfterRemoteChange() {
        remoteRefresh = nil
        remoteChangeNoticed = nil
        let newest = newestHistoryToken()
        let foreign = foreignChanges(since: historyToken)
        historyToken = newest ?? historyToken
        guard foreign != .none else { return }
        if let container { context = Self.makeContext(container, author: author) }
        // A CloudKit import is usually a few records from another device. Re-reading every kind for
        // them decoded years of records on the main thread at each import, which is most of what
        // opening an app after using another device cost.
        if case .rows(let ids) = foreign, let records = newestRecords(ofRows: ids) {
            for (kind, changes) in records { patchCache(kind: kind, with: changes) }
            changed(kinds: Set(records.keys), cachePatched: true)
        } else {
            changed(kinds: nil)
        }
        changeObservers.removeAll { $0.observation == nil }
        for observer in changeObservers {
            observer.observation?.handler()
        }
    }

    private func newestHistoryToken() -> DefaultHistoryToken? {
        guard let context else { return nil }
        var descriptor = HistoryDescriptor<DefaultHistoryTransaction>(sortBy: [SortDescriptor(\.transactionIdentifier, order: .reverse)])
        descriptor.fetchLimit = 1
        do {
            return try context.fetchHistory(descriptor).first?.token
        } catch {
            storeLog.error("\(self.name, privacy: .public): couldn't read the store's history: \(String(describing: error), privacy: .public)")
            return nil
        }
    }

    /// What the transactions after `token` by anyone but this instance did to record rows; ones that
    /// only touch CloudKit's bookkeeping don't count.
    private enum ForeignChanges: Equatable {
        case none
        /// Rows inserted or updated, and nothing else.
        case rows(Set<PersistentIdentifier>)
        /// Rows removed outright (which says nothing of their kind), more than `remotePatchLimit`, or
        /// a history that couldn't be read: every kind may have moved.
        case unknown
    }

    /// The transactions after `token` by anyone but this instance. The nil check is spelled out because
    /// the predicate runs as SQL, where `author != x` is false for a NULL author.
    private func foreignHistory(since token: DefaultHistoryToken?) -> HistoryDescriptor<DefaultHistoryTransaction> {
        let author = self.author
        guard let token else { return HistoryDescriptor(predicate: #Predicate { $0.author == nil || $0.author != author }) }
        return HistoryDescriptor(predicate: #Predicate { $0.token > token && ($0.author == nil || $0.author != author) })
    }

    /// Whether anyone else has written to the store since it last read their changes, asked of its
    /// history: the notification that says so waits its turn on the main queue, and comes for this
    /// store's own saves too. CloudKit's bookkeeping counts, as telling it apart means reading it.
    private var changedElsewhere: Bool {
        guard let context, storeURL != nil else { return false }
        var descriptor = foreignHistory(since: historyToken)
        descriptor.fetchLimit = 1
        do {
            return try !context.fetchHistory(descriptor).isEmpty
        } catch {
            storeLog.error("\(self.name, privacy: .public): couldn't read the store's history: \(String(describing: error), privacy: .public)")
            return true
        }
    }

    private func foreignChanges(since token: DefaultHistoryToken?) -> ForeignChanges {
        guard let context else { return .none }
        let transactions: [DefaultHistoryTransaction]
        do {
            transactions = try context.fetchHistory(foreignHistory(since: token))
        } catch {
            // Can't tell whose they are: refresh, the safe side.
            storeLog.error("\(self.name, privacy: .public): couldn't read the store's history: \(String(describing: error), privacy: .public)")
            return .unknown
        }
        var ids: Set<PersistentIdentifier> = []
        for transaction in transactions {
            for change in transaction.changes where change.changedPersistentIdentifier.entityName == Self.rowEntity {
                if case .delete = change { return .unknown }
                ids.insert(change.changedPersistentIdentifier)
            }
        }
        // Without a token (a store that was empty at launch) every foreign transaction came back,
        // which the limit keeps to a size worth patching.
        guard ids.count <= Self.remotePatchLimit else { return .unknown }
        return ids.isEmpty ? .none : .rows(ids)
    }

    /// The version that now speaks for each record the rows belong to, by kind, read from every row
    /// of those records (CloudKit may hold a second copy that still wins). Nil when a row can't be
    /// found any more or the store can't be read, so the caller reads everything again.
    private func newestRecords(ofRows ids: Set<PersistentIdentifier>) -> [String: [WrittenRecord]]? {
        guard let context else { return nil }
        let wanted = Array(ids)
        do {
            let changed = try context.fetch(FetchDescriptor<RecordRow>(predicate: #Predicate { wanted.contains($0.persistentModelID) }))
            guard changed.count == ids.count else { return nil }
            let uuids = Array(Set(changed.map(\.uuid)))
            let keys = Set(changed.map { RowKey(kind: $0.kind, uuid: $0.uuid) })
            let rows = try context.fetch(FetchDescriptor<RecordRow>(predicate: #Predicate { uuids.contains($0.uuid) }))
            let records = Dictionary(grouping: rows) { RowKey(kind: $0.kind, uuid: $0.uuid) }
                .filter { keys.contains($0.key) }
                .compactMap { _, rows in Self.newest(rows).map { WrittenRecord(version: $0, rows: rows) } }
            return Dictionary(grouping: records, by: \.version.kind)
        } catch {
            storeLog.error("\(self.name, privacy: .public): couldn't read the changed rows: \(String(describing: error), privacy: .public)")
            return nil
        }
    }

    // MARK: Test hooks

    /// Inserts a row exactly as given, the way a CloudKit import or an older app version would.
    func insertRawRow(kind: String, uuid: UUID, updatedAt: Date, schemaVersion: Int, payload: Data, deleted: Bool = false) {
        guard let context else { return }
        context.insert(
            RecordRow(
                kind: kind, uuid: uuid, updatedAt: updatedAt, schemaVersion: schemaVersion,
                payload: payload, deleted: deleted))
        commit(1, kind: kind, context)
    }

    func rows(kind: String) -> [RecordRow] { fetchRows(kind: kind) }

    /// `all` read from the rows, past the cache, to check a patched cache against.
    func uncachedAll<T: StoredRecord>(_ type: T.Type) -> [T] { decodeAll(T.self).records }

    var storeFileURL: URL? { storeURL }
}

/// A record as the store now holds it: the version that speaks for it, and every row it's in.
struct WrittenRecord {
    var version: RecordVersion
    var rows: [RecordRow]
}

/// A kind's decoded `all`, patched without knowing its record type, as a remote change does.
protocol CachedKind {
    /// Where every record of the kind is: its row, or rows when CloudKit has delivered more than
    /// one. Deletions and records that won't decode have theirs here too.
    var rowIDs: [UUID: [PersistentIdentifier]] { get }
    /// Brings it up to date with these records as the store now holds them, once they're saved (a new
    /// row's identifier is a stand-in until then): each takes its place in the order, and a deletion
    /// or a payload that won't decode leaves.
    mutating func patch(with written: [WrittenRecord], decoder: JSONDecoder)
}

/// One kind's `all`, with where each record sits, so a local write can patch it in place.
struct DecodedKind<T: StoredRecord>: CachedKind {
    private(set) var records: [T] = []
    /// Parallel to `records`.
    private var order: [RecordOrder] = []
    var rowIDs: [UUID: [PersistentIdentifier]] = [:]

    /// Adds a record after the others; `all` builds the list in order.
    mutating func append(_ record: T, at position: RecordOrder) {
        records.append(record)
        order.append(position)
    }

    mutating func remove(_ id: UUID) {
        guard let index = order.firstIndex(where: { $0.uuid == id }) else { return }
        records.remove(at: index)
        order.remove(at: index)
    }

    /// Inserts a record at its place in the order. It mustn't be in the list already.
    mutating func insert(_ record: T, at position: RecordOrder) {
        var low = 0
        var high = order.count
        while low < high {
            let middle = (low + high) / 2
            if order[middle].comesBefore(position) { low = middle + 1 } else { high = middle }
        }
        records.insert(record, at: low)
        order.insert(position, at: low)
    }

    mutating func patch(with written: [WrittenRecord], decoder: JSONDecoder) {
        for entry in written {
            let version = entry.version
            rowIDs[version.uuid] = entry.rows.map(\.persistentModelID)
            remove(version.uuid)
            if let record = RecordStore.decode(T.self, version, decoder) { insert(record, at: RecordOrder(version)) }
        }
    }
}

/// A `RecordStore.observeChanges` registration; the store holds it weakly, so releasing it ends the calls.
final class RecordStoreObservation {
    let handler: @MainActor @Sendable () -> Void

    init(_ handler: @escaping @MainActor @Sendable () -> Void) { self.handler = handler }
}

struct WeakChangeObservation {
    weak var observation: RecordStoreObservation?
}

/// Removes a NotificationCenter block observer when released.
final class NotificationObservation {
    private let token: any NSObjectProtocol

    init(_ token: any NSObjectProtocol) { self.token = token }

    deinit { NotificationCenter.default.removeObserver(token) }
}
