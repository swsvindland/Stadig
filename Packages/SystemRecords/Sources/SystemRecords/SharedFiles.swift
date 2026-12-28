import Foundation
import SystemCore

/// How a shared file is read and changed on disk.
public struct SharedFileAccess: Sendable {
    public enum Change: Sendable { case replacing, deleting }

    let read: @Sendable (URL) -> Data?
    let change: @Sendable (URL, Change, (URL) throws -> Void) throws -> Void

    /// `read` gives a file's bytes, nil when there are none. `change` runs its body with the place to write to or delete, and throws what
    /// it throws: a body that didn't run must throw too.
    public init(
        read: @escaping @Sendable (URL) -> Data?, change: @escaping @Sendable (URL, Change, (URL) throws -> Void) throws -> Void
    ) {
        self.read = read
        self.change = change
    }

    /// With nobody else to keep away: on Android each app has a folder of its own, where only it writes.
    public static let direct = SharedFileAccess(read: { try? Data(contentsOf: $0) }, change: { url, _, body in try body(url) })
}

/// Why a shared file that's there reads as nothing: its path and what kind of trouble, never a word of what's in it.
public enum SharedFileProblem: Hashable, Sendable {
    /// It doesn't decode, by the error's kind and place (`LogWords`).
    case unreadable(path: String, kind: String)
    /// It was written with a newer schema than the key knows.
    case newerSchema(path: String, onDisk: Int, known: Int)
}

/// The shared files in a folder: small JSON files, each in a versioned envelope `{schemaVersion, writtenBy, writtenAt, payload}`, that the
/// apps publish for each other. Read, written and merged here. The folder, what keeps other processes away meanwhile (`access`) and
/// telling the other apps are its owner's: SystemStore's `SharedContainer` on Apple's platforms, the app's own core on Android.
public struct SharedFiles: Sendable {
    /// Where the files live. Created on the first write.
    public let directory: URL
    private let access: SharedFileAccess
    private let problem: @Sendable (SharedFileProblem) -> Void

    public init(directory: URL, access: SharedFileAccess, problem: @escaping @Sendable (SharedFileProblem) -> Void) {
        self.directory = directory
        self.access = access
        self.problem = problem
    }

    // MARK: Reading

    /// The payload at `key`, migrated if it was written with an older schema. Nil if there's no file,
    /// it can't be read, or it was written with a newer schema than the key knows.
    public func read<T>(_ key: SharedKey<T>) -> T? {
        envelope(key)?.payload
    }

    /// The whole envelope at `key` (who wrote it and when), migrated to the key's schema version.
    public func envelope<T>(_ key: SharedKey<T>) -> SharedEnvelope<T>? {
        data(at: key.path).flatMap { key.open($0, problem: problem) }
    }

    /// The bytes at a path in the folder, nil when there are none.
    func data(at path: String) -> Data? {
        guard let url = try? fileURL(path) else { return nil }
        return access.read(url)
    }

    // MARK: Writing

    /// Writes `value` whole or not at all. Refuses, with `SystemStoreError.newerSharedSchema`, when the file on disk was
    /// written with a newer schema than the key knows, rather than overwrite data this app version doesn't understand.
    ///
    /// `pastTheCopy` dates it at least a millisecond past the one on disk, whatever `now` says: where each app has its own folder the
    /// later date decides, and one written after a clock was set back would never reach the other.
    public func write<T>(_ value: T, to key: SharedKey<T>, by app: AppID, now: Date, pastTheCopy: Bool) throws {
        var envelope = SharedEnvelope(schemaVersion: key.schemaVersion, writtenBy: app, writtenAt: now, payload: value)
        var data = try SystemJSON.encoder().encode(envelope)
        let url = try fileURL(key.path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try access.change(url, .replacing) { url in
            if let existing = try? Data(contentsOf: url), let header = EnvelopeHeader.read(existing) {
                if header.schemaVersion > key.schemaVersion {
                    throw SystemStoreError.newerSharedSchema(path: key.path, onDisk: header.schemaVersion, known: key.schemaVersion)
                }
                if pastTheCopy {
                    envelope.writtenAt = RecordRules.changeStamp(now: now, after: header.writtenAt)
                    data = try SystemJSON.encoder().encode(envelope)
                }
            }
            try data.write(to: url, options: .atomic)
        }
    }

    /// `write`, skipped when the file at `key` already holds the same content, so readers aren't woken
    /// and the payload's own "updated" stamp keeps saying when the content last changed. `carryOver`
    /// copies the stamps that don't count as content from the file on disk into the new value before
    /// the two are compared (as encoded bytes, so dates match to the millisecond they're stored at);
    /// `stamp` dates the value, by `now`, when it is written, and the envelope says `writtenAt`, asked at that moment and not before what's
    /// there was read. Returns whether it wrote.
    @discardableResult
    public func writeIfChanged<T>(
        _ value: T, to key: SharedKey<T>, by app: AppID, now: Date, writtenAt: () -> Date, pastTheCopy: Bool,
        carryOver: (inout T, T) -> Void, stamp: (inout T, Date) -> Void
    ) throws -> Bool {
        var value = value
        // Only against a file at the key's own schema version: an older one is rewritten, so it's
        // upgraded on disk too.
        if let data = data(at: key.path), EnvelopeHeader.read(data)?.schemaVersion == key.schemaVersion,
            let previous = try? key.decodeEnvelope(data)?.payload
        {
            var unchanged = value
            carryOver(&unchanged, previous)
            let encoder = SystemJSON.encoder()
            if try encoder.encode(unchanged) == encoder.encode(previous) { return false }
        }
        stamp(&value, now)
        try write(value, to: key, by: app, now: writtenAt(), pastTheCopy: pastTheCopy)
        return true
    }

    /// `writeIfChanged` for a payload with one "updated" date: it's ignored in the comparison and set
    /// to `now` when the value is written.
    @discardableResult
    public func writeIfChanged<T>(
        _ value: T, to key: SharedKey<T>, by app: AppID, stamp: WritableKeyPath<T, Date>, now: Date, pastTheCopy: Bool
    ) throws -> Bool {
        try writeIfChanged(
            value, to: key, by: app, now: now, writtenAt: { now }, pastTheCopy: pastTheCopy,
            carryOver: { $0[keyPath: stamp] = $1[keyPath: stamp] },
            stamp: { $0[keyPath: stamp] = $1 })
    }

    /// Deletes the file at `key`. Returns whether there was one.
    @discardableResult
    public func remove<T>(_ key: SharedKey<T>) throws -> Bool {
        let url = try fileURL(key.path)
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else { return false }
        try access.change(url, .deleting) { url in
            try FileManager.default.removeItem(at: url)
        }
        return true
    }

    /// The bytes as they came, in place of what's at the path.
    func put(_ data: Data, at path: String) throws {
        let url = try fileURL(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try access.change(url, .replacing) { url in try data.write(to: url, options: .atomic) }
    }

    // MARK: Backup

    /// Every file in the folder, by relative path ("core/profile.json"), for backups.
    public func allFiles() -> [String: Data] {
        let root = directory.path(percentEncoded: false)
        guard let enumerator = FileManager.default.enumerator(atPath: root) else { return [:] }
        var files: [String: Data] = [:]
        while let path = enumerator.nextObject() as? String {
            if path.split(separator: "/").contains(where: { $0.hasPrefix(".") }) { continue }
            let url = directory.appending(path: path, directoryHint: .notDirectory)
            var isDirectory: ObjCBool = false
            guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false), isDirectory: &isDirectory),
                !isDirectory.boolValue, let data = access.read(url)
            else { continue }
            files[path] = data
        }
        return files
    }

    /// Restores files from a backup, merging: a file whose copy on disk is newer (a later
    /// `writtenAt`, or a newer schema version) is left alone; everything else is written. One that says a damaged date is
    /// older than any real one (`Date.asStamp`), so it's replaced, and never replaces. Throws,
    /// writing nothing, if `validate` refuses any path. Returns how many files it wrote.
    @discardableResult
    public func merge(_ files: [String: Data]) throws -> Int {
        var written = 0
        try merge(files, written: &written)
        return written
    }

    /// `merge`, counting in `written` as it goes: a file that fails holds up none of the others, and somebody may have to be told of
    /// those. The first failure is thrown once all have been tried.
    public func merge(_ files: [String: Data], written: inout Int) throws {
        let targets = try files.keys.sorted().map { path in (url: try fileURL(path), data: files[path] ?? Data()) }
        var failure: (any Error)?
        for target in targets {
            do {
                if try merge(target.data, at: target.url) { written += 1 }
            } catch {
                failure = failure ?? error
            }
        }
        if let failure { throw failure }
    }

    /// One file, as `merge` does each. Whether it was written.
    private func merge(_ data: Data, at url: URL) throws -> Bool {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        var wrote = false
        try access.change(url, .replacing) { url in
            if let existing = try? Data(contentsOf: url) {
                if existing == data { return }
                if let onDisk = EnvelopeHeader.read(existing), let incoming = EnvelopeHeader.read(data),
                    onDisk.schemaVersion > incoming.schemaVersion || onDisk.writtenAt.asStamp > incoming.writtenAt.asStamp
                {
                    return
                }
            }
            try data.write(to: url, options: .atomic)
            wrote = true
        }
        return wrote
    }

    /// Checks paths before an import touches anything: `invalidPath` for one that's empty, absolute or climbs out of the folder, and for
    /// one that could never be written, or would be in the way of the apps' own files.
    public func validate(paths: some Sequence<String>) throws(SystemStoreError) {
        for path in paths { _ = try fileURL(path) }
    }

    // MARK: Files

    /// The longest name a file system here gives a file or a folder, in bytes.
    private static let longestName = 255

    private func fileURL(_ path: String) throws(SystemStoreError) -> URL {
        let components = path.split(separator: "/", omittingEmptySubsequences: false)
        guard !path.isEmpty, !path.hasPrefix("/"), !path.contains("\\"),
            !components.contains(where: { $0.isEmpty || $0 == "." || $0 == ".." || $0.utf8.count > Self.longestName }),
            !SharedExchange.isInTheWay(path)
        else {
            throw SystemStoreError.invalidPath(path)
        }
        return directory.appending(path: path, directoryHint: .notDirectory)
    }
}

extension StatsBoard {
    /// The fitness stats as either app shows them, read from what both publish: its own, and the other app's once that one is set up too,
    /// each saying which app it comes from and how far it moved this month, from the score histories both record.
    public static func lines(files: SharedFiles, today: Day, timeZone: TimeZone) -> [StatLine] {
        lines(
            lift: files.read(.summary(.liftTrack)), macro: files.read(.summary(.macroTrack)),
            histories: [files.read(.scores(.liftTrack)), files.read(.scores(.macroTrack))].compactMap(\.self), today: today, timeZone: timeZone)
    }
}
