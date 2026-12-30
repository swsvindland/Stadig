import Foundation
import SystemRecords

/// The session in progress, on disk, so it survives the app being closed: how it's written, how it's read back,
/// and what a session left too long becomes (`SessionEnding.closing`).
public enum LiveSessionFile {
    public static let name = "live-session.json"
    public static let unreadableName = "live-session.unreadable.json"

    /// How long a session left open stays open, counted from the last thing done in it.
    public static let restoreWindow: TimeInterval = 6 * 3600

    public enum Found: Equatable, Sendable {
        /// No file.
        case nothing
        /// Left less than the window ago: carry on.
        case open(LiveSession)
        /// Left past the window: what was logged is kept (`SessionEnding.closing`). The file is still there: the
        /// caller removes it (`write(nil, to:)`) before it saves the record.
        case left(LiveSession)
        /// Moved to `unreadableName` beside it, an older one there removed first; `setAside` is false when the move failed.
        case unreadable(reason: String, setAside: Bool)
    }

    /// Reads the session at `url`. A file that doesn't decode is moved aside, never deleted or written over. A file
    /// that does is never removed here.
    public static func read(_ url: URL, now: Date) -> Found {
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else { return .nothing }
        let session: LiveSession
        do {
            session = try SystemJSON.decoder().decode(LiveSession.self, from: Data(contentsOf: url))
        } catch {
            // Moved aside rather than dropped: the next session would write over it here.
            let aside = url.deletingLastPathComponent().appending(path: unreadableName)
            try? FileManager.default.removeItem(at: aside)
            do {
                try FileManager.default.moveItem(at: url, to: aside)
                return .unreadable(reason: error.localizedDescription, setAside: true)
            } catch {
                return .unreadable(reason: error.localizedDescription, setAside: false)
            }
        }
        return session.isLeft(now: now) ? .left(session) : .open(session)
    }

    /// Writes the session with SystemJSON, atomically, making the folder; nil removes the file (none there is fine).
    /// Throws what the file system threw.
    public static func write(_ session: LiveSession?, to url: URL) throws {
        if let session {
            let data = try SystemJSON.encoder().encode(session)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: url, options: .atomic)
        } else if FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) {
            try FileManager.default.removeItem(at: url)
        }
    }
}

extension LiveSession {
    /// When it counts as left, if nothing more is done in it.
    public var openUntil: Date { updatedAt.addingTimeInterval(LiveSessionFile.restoreWindow) }

    /// Whether it was left for good: it's over then, and `SessionEnding.closing` ends it at the last thing done in it. That goes for one an
    /// app still holds in memory as for one it reads from the file.
    public func isLeft(now: Date) -> Bool { now >= openUntil }
}
