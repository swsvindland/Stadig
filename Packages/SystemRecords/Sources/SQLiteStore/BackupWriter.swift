import Foundation
import SystemCore
import SystemRecords

// The C library's file calls: Foundation brings them along on Apple's platforms only.
#if canImport(Android)
import Android
#elseif canImport(Glibc)
import Glibc
#endif

/// What `RecordDatabase.exportBackup(app:created:to:shared:)` wrote.
public struct BackupReceipt: Sendable, Equatable {
    /// The file's size.
    public var bytes: Int
    /// Live records in it, as an import counts them (deletions aren't).
    public var records: Int
    /// The same, by record kind.
    public var kinds: [String: Int]

    public init(bytes: Int = 0, records: Int = 0, kinds: [String: Int] = [:]) {
        self.bytes = bytes
        self.records = records
        self.kinds = kinds
    }
}

/// A file written beside the one it takes the place of, so that one stays whole until `finish` puts this one there in a single
/// step. Whoever makes one calls `discard` when it's done with it, whichever way that went. Its errors are the system's words for
/// what went wrong, never a file's name.
final class ReplacementFile {
    private let destination: String
    /// A name of its own, so two backups to one place at once never write to one file.
    private let partial: String
    /// -1 once closed.
    private var descriptor: Int32
    /// In its place, or taken away.
    private var isDone = false
    private(set) var bytes = 0

    init(for url: URL) throws(SystemStoreError) {
        let folder = url.deletingLastPathComponent()
        destination = url.path(percentEncoded: false)
        partial = folder.appending(path: "\(url.lastPathComponent).\(UUID().uuidString).partial").path(percentEncoded: false)
        Self.clearLeftovers(of: url.lastPathComponent, in: folder)
        descriptor = open(partial, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, 0o600)
        guard descriptor >= 0 else { throw Self.failure(code: 14, errno) }
        // Held for as long as the file is open, so it goes with an app that's killed: how `clearLeftovers` knows this one is being
        // written. A backup that starts just before this can still take it away. This one then fails, with nothing to put in place.
        _ = flock(descriptor, LOCK_EX | LOCK_NB)
    }

    /// Takes away what apps killed halfway through writing `name` left, and not a file that's still being written. It's only
    /// tidying: what can't be listed or taken away stays, and the backup goes on.
    private static func clearLeftovers(of name: String, in folder: URL) {
        let files = (try? FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false))) ?? []
        for file in files where file.hasPrefix(name + ".") && file.hasSuffix(".partial") {
            guard UUID(uuidString: String(file.dropFirst(name.count + 1).dropLast(".partial".count))) != nil else { continue }
            let path = folder.appending(path: file).path(percentEncoded: false)
            let leftover = open(path, O_RDWR | O_CLOEXEC)
            guard leftover >= 0 else { continue }
            if flock(leftover, LOCK_EX | LOCK_NB) == 0 { unlink(path) }
            close(leftover)
        }
    }

    func write(_ data: Data) throws(SystemStoreError) {
        var problem: Int32?
        data.withUnsafeBytes { buffer in
            var rest = buffer[...]
            // A write may take only part of what it's given, or be interrupted before it takes any.
            while !rest.isEmpty {
                let taken = systemWrite(descriptor, UnsafeRawBufferPointer(rebasing: rest).baseAddress, rest.count)
                if taken > 0 {
                    rest = rest.dropFirst(taken)
                } else if taken == 0 || errno != EINTR {
                    problem = taken == 0 ? EIO : errno
                    return
                }
            }
        }
        if let problem { throw Self.failure(code: 10, problem) }
        bytes += data.count
    }

    /// Puts the file in its place, once it's on the disk whole.
    func finish() throws(SystemStoreError) {
        guard fsync(descriptor) == 0 else { throw Self.failure(code: 10, errno) }
        guard lseek(descriptor, 0, SEEK_END) == off_t(bytes) else {
            throw .database(code: 10, message: "Couldn't write the backup: the file isn't the length that was written")
        }
        // Before it's closed, which lets go of the lock: a backup that started between the two would take this one for a leftover.
        // Closing has nothing left to fail at, with all of it on the disk.
        guard rename(partial, destination) == 0 else { throw Self.failure(code: 10, errno) }
        isDone = true
        close(descriptor)
        descriptor = -1
    }

    /// Takes an unfinished file away. Does nothing after `finish`, or the second time.
    func discard() {
        guard !isDone else { return }
        isDone = true
        if descriptor >= 0 { close(descriptor) }
        descriptor = -1
        unlink(partial)
    }

    /// SQLite's codes, since they're what a `.database` error has: 13 for a full disk, or `code`.
    static func failure(code: Int32, _ problem: Int32) -> SystemStoreError {
        .database(code: problem == ENOSPC ? 13 : code, message: "Couldn't write the backup: \(String(cString: strerror(problem)))")
    }
}

/// The system's `write`, by a name of its own: inside the class, `write` is the class's.
private func systemWrite(_ descriptor: Int32, _ bytes: UnsafeRawPointer?, _ count: Int) -> Int { write(descriptor, bytes, count) }
