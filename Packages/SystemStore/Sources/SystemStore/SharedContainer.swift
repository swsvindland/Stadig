import Foundation
import OSLog
import SystemCore
import notify

/// The shared App Group container: small JSON files, each in a versioned envelope
/// `{schemaVersion, writtenBy, writtenAt, payload}`, that the apps publish for each other.
/// Synchronous, coordinated file IO; the files are small. What a file is and which copy wins is
/// `SharedFiles`, in SystemRecords, where Android has it too. Here is what's Apple's: the App Group,
/// the file coordination, and the news to the other apps.
public struct SharedContainer: Sendable {
    public static let groupID = "group.dev.svindland.stadig"
    /// The Darwin notification posted after every write, so other apps (and widgets) can reload.
    public static let changeNotification = "dev.svindland.stadig.changed"

    /// Where the files live: `SystemShared` inside the App Group, the fallback, or the folder given to
    /// `init(directory:)`.
    public var directory: URL { files.directory }
    /// False when the files live anywhere but the App Group: the fallback, or a folder given.
    public let isAppGroup: Bool
    let files: SharedFiles

    /// Uses the App Group directory; falls back to `fallbackDirectory` (or Application
    /// Support/SystemShared) when the group isn't available (no entitlement, tests). On macOS the
    /// group is only trusted inside the App Sandbox: outside it the system hands back a path even
    /// without the entitlement, and touching another app's group container prompts the user.
    public init(groupID: String = SharedContainer.groupID, fallbackDirectory: URL? = nil) {
        if let group = Self.appGroupDirectory(groupID) {
            self.init(in: group, isAppGroup: true)
        } else {
            let fallback =
                fallbackDirectory
                ?? URL.applicationSupportDirectory.appending(path: "SystemShared", directoryHint: .isDirectory)
            self.init(in: fallback, isAppGroup: false)
            storeLog.info(
                "App Group \(groupID, privacy: .public) unavailable; sharing through \(fallback.path(percentEncoded: false), privacy: .public)")
        }
    }

    /// Uses `directory` and nothing else, never the App Group: for tests and in-memory launches,
    /// which must neither read what the other apps published nor write where they'd read it. (A made-up
    /// group id isn't enough: an iOS simulator may hand out a folder for any group.) The folder is
    /// created on the first write.
    public init(directory: URL) {
        self.init(in: directory, isAppGroup: false)
    }

    private init(in directory: URL, isAppGroup: Bool) {
        files = SharedFiles(directory: directory, access: .coordinated) { problem in
            switch problem {
            case .unreadable(let path, let kind):
                storeLog.error("Couldn't read \(path, privacy: .public): \(kind, privacy: .public)")
            case .newerSchema(let path, let onDisk, let known):
                storeLog.notice("\(path, privacy: .public) is at schema \(onDisk); this app knows \(known)")
            }
        }
        self.isAppGroup = isAppGroup
    }

    private static func appGroupDirectory(_ groupID: String) -> URL? {
        #if os(macOS)
        guard ProcessInfo.processInfo.environment["APP_SANDBOX_CONTAINER_ID"] != nil else { return nil }
        #endif
        guard let group = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID) else { return nil }
        // A subfolder, so backups never sweep up the group's Library (preferences, caches).
        let directory = group.appending(path: "SystemShared", directoryHint: .isDirectory)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            return directory
        } catch {
            storeLog.error("App Group \(groupID, privacy: .public) isn't writable: \(String(describing: error), privacy: .public)")
            return nil
        }
    }

    // MARK: Reading

    /// The payload at `key`, migrated if it was written with an older schema. Nil if there's no file,
    /// it can't be read, or it was written with a newer schema than the key knows.
    public func read<T>(_ key: SharedKey<T>) -> T? {
        files.read(key)
    }

    /// The whole envelope at `key` (who wrote it and when), migrated to the key's schema version.
    public func envelope<T>(_ key: SharedKey<T>) -> SharedEnvelope<T>? {
        files.envelope(key)
    }

    // MARK: Writing

    /// Writes `value` atomically under file coordination, then posts `changeNotification`. Refuses,
    /// with `SystemStoreError.newerSharedSchema`, when the file on disk was written with a newer
    /// schema than the key knows, rather than overwrite data this app version doesn't understand.
    public func write<T>(_ value: T, to key: SharedKey<T>, by app: AppID) throws {
        try files.write(value, to: key, by: app, now: Date(), pastTheCopy: false)
        Self.postChange()
    }

    /// `write`, skipped when the file at `key` already holds the same content, so readers aren't woken
    /// and the payload's own "updated" stamp keeps saying when the content last changed. `carryOver`
    /// copies the stamps that don't count as content from the file on disk into the new value before
    /// the two are compared (as encoded bytes, so dates match to the millisecond they're stored at);
    /// `stamp` dates the value when it is written. Returns whether it wrote.
    @discardableResult
    public func writeIfChanged<T>(
        _ value: T, to key: SharedKey<T>, by app: AppID, now: Date = Date(),
        carryOver: (inout T, T) -> Void, stamp: (inout T, Date) -> Void
    ) throws -> Bool {
        // The envelope is dated by the clock when it's written, whatever `now` the payload gets: between devices the later file wins.
        let wrote = try files.writeIfChanged(
            value, to: key, by: app, now: now, writtenAt: { Date() }, pastTheCopy: false, carryOver: carryOver, stamp: stamp)
        if wrote { Self.postChange() }
        return wrote
    }

    /// `writeIfChanged` for a payload with one "updated" date: it's ignored in the comparison and set
    /// to `now` when the value is written.
    @discardableResult
    public func writeIfChanged<T>(
        _ value: T, to key: SharedKey<T>, by app: AppID, stamp: WritableKeyPath<T, Date>,
        now: Date = Date()
    ) throws -> Bool {
        try writeIfChanged(
            value, to: key, by: app, now: now,
            carryOver: { $0[keyPath: stamp] = $1[keyPath: stamp] },
            stamp: { $0[keyPath: stamp] = $1 })
    }

    /// Deletes the file at `key`, if there is one, and posts `changeNotification`.
    public func remove<T>(_ key: SharedKey<T>) throws {
        if try files.remove(key) { Self.postChange() }
    }

    // MARK: Backup

    /// Every file in the container, by relative path ("core/profile.json"), for backups.
    public func allFiles() -> [String: Data] {
        files.allFiles()
    }

    /// Restores files from a backup, merging: a file whose copy on disk is newer (a later
    /// `writtenAt`, or a newer schema version) is left alone; everything else is written. One that says a damaged date is
    /// older than any real one (`Date.asStamp`), so it's replaced, and never replaces. Throws,
    /// writing nothing, if any path is empty, absolute, climbs out of the container or could never be written (`SharedFiles.validate`). A
    /// file that fails holds up none of the others, and the first failure is thrown at the end.
    public func restore(_ files: [String: Data]) throws {
        try merge(files)
    }

    /// `restore`, returning how many files it wrote.
    @discardableResult
    func merge(_ files: [String: Data]) throws -> Int {
        var written = 0
        // Announced even when a file fails, so the ones that were written aren't missed.
        defer { if written > 0 { Self.postChange() } }
        try self.files.merge(files, written: &written)
        return written
    }

    /// Checks paths before an import touches anything.
    func validate(paths: some Sequence<String>) throws {
        try files.validate(paths: paths)
    }

    // MARK: Change notifications

    /// Calls back (on the main actor) when any app, this one included, writes to the container. Keep
    /// the returned token alive; releasing it stops the callbacks.
    public static func observeChanges(_ handler: @escaping @MainActor @Sendable () -> Void) -> AnyObject {
        DarwinObservation(name: changeNotification, handler: handler)
    }

    static func postChange() {
        notify_post(changeNotification)
    }
}

extension SharedFileAccess {
    /// Under file coordination, since every app of the App Group, its widgets and its Watch app have the folder.
    static let coordinated = SharedFileAccess(
        read: { url in
            var data: Data?
            var coordinationError: NSError?
            NSFileCoordinator(filePresenter: nil).coordinate(readingItemAt: url, options: [], error: &coordinationError) { url in
                data = try? Data(contentsOf: url)
            }
            return data
        },
        change: { url, change, body in
            let options: NSFileCoordinator.WritingOptions =
                switch change {
                case .replacing: .forReplacing
                case .deleting: .forDeleting
                }
            var failure: (any Error)?
            var coordinationError: NSError?
            NSFileCoordinator(filePresenter: nil).coordinate(writingItemAt: url, options: options, error: &coordinationError) { url in
                do { try body(url) } catch { failure = error }
            }
            if let failure { throw failure }
            if let coordinationError { throw coordinationError }
        })
}

/// A libnotify registration, cancelled when released.
final class DarwinObservation {
    private var token: Int32 = 0
    private var registered = false

    init(name: String, handler: @escaping @MainActor @Sendable () -> Void) {
        let status = notify_register_dispatch(name, &token, DispatchQueue.main) { _ in
            MainActor.assumeIsolated { handler() }
        }
        registered = status == UInt32(NOTIFY_STATUS_OK)
        if !registered { storeLog.error("Couldn't observe \(name, privacy: .public): notify status \(status)") }
    }

    deinit {
        if registered { notify_cancel(token) }
    }
}
