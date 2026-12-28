import Foundation
import SystemCore

/// What one app takes from the other's folder, where each has its own (Android has no App Group). Both keep a copy of every file and hand
/// over what they write, as `FamilySync` does between a person's devices. Which app reads first makes no difference: once both have, and
/// neither has written since, the two folders hold the same.
public enum SharedExchange {
    /// Nothing larger is read. The largest there is, a summary with some weeks of sessions, has tens of kilobytes.
    public static let largestFile = 4 << 20

    /// The files `app` writes, and so hands to the other. Never its copy of one the other wrote.
    public static func served(by app: AppID) -> [String] {
        let both = [SharedKey.profile.path, SharedKey.lifeModes.path]
        return switch app {
        case .liftTrack: both + [SharedKey.calendar.path, SharedKey.summary(.liftTrack).path, SharedKey.scores(.liftTrack).path]
        case .macroTrack: both + [SharedKey.nutrition.path, SharedKey.summary(.macroTrack).path, SharedKey.scores(.macroTrack).path]
        case .knowledge, .hub: []
        }
    }

    /// Of the `files` in a backup, those to restore where each app has its own folder: all but the apps' files that this app can't read. By
    /// its date a damaged one could take a good one's place, and one from a newer app would keep out whatever the other app writes next
    /// (`take`). They're still in the backup once this app is updated. `left` hears of each, and why.
    public static func readable(_ files: [String: Data], left: (SharedFileProblem) -> Void) -> [String: Data] {
        files.filter { path, file in
            guard let problem = Kind.all[path]?.problem(file) else { return true }
            left(problem)
            return false
        }
    }

    /// Whether a file at `path` would have the name of a folder that the apps' files are in, or be in a folder with the name of one of
    /// them. The apps couldn't write theirs any more.
    static func isInTheWay(_ path: String) -> Bool {
        Kind.all.keys.contains { $0.hasPrefix(path + "/") || path.hasPrefix($0 + "/") }
    }

    /// What became of a file that was handed over.
    public enum Taken: Hashable, Sendable {
        /// Written as it came.
        case written
        /// Each had life modes the other lacked, and the list of them all was written.
        case merged
        /// The very file that's here.
        case same
        /// The one here is the later, or has all that came.
        case older
        /// Both apps write it, and this one doesn't know its schema. It stays with the other, and this one goes on with its own.
        case newerSchema
        /// Not a file the other hands over, or too large, or damaged.
        case refused
    }

    /// Takes a file `app` handed over as its own at `path` into `me`'s folder, whole or not at all. One call at a time: nothing else
    /// may write in the folder meanwhile.
    ///
    /// The later file wins, by the date in its envelope, and of two with one date the one whose bytes sort last, so that both folders end
    /// with the same. Life modes are merged period by period, whichever file is the later: by its date alone, a trip set in one app could
    /// wait unseen in the other after a reading that failed. A damaged file here gives way, whatever date it says.
    public static func take(_ file: Data, at path: String, from app: AppID, into files: SharedFiles, by me: AppID, now: Date) throws -> Taken {
        guard served(by: app).contains(path), let kind = Kind.all[path], file.count <= largestFile, let coming = EnvelopeHeader.read(file)
        else { return .refused }
        let here = files.data(at: path)
        if here == file { return .same }
        let bothWrite = served(by: me).contains(path)
        if coming.schemaVersion > kind.schemaVersion {
            if bothWrite { return .newerSchema }
        } else if !kind.reads(file) {
            // Its date could be the later, and it would replace a good one.
            return .refused
        }
        // What's here and is no envelope gives way, as it does in a restore.
        guard let here, let onDisk = EnvelopeHeader.read(here) else {
            try files.put(file, at: path)
            return .written
        }
        // A file from a newer app than this stays, as in a restore. One this app can read has no such right: both write the profile, and
        // the app that was updated first would never hear of the other's changes again.
        if onDisk.schemaVersion > max(coming.schemaVersion, kind.schemaVersion) { return .older }

        var isLater = later(coming, file, than: onDisk, here)
        if path == SharedKey.lifeModes.path, let theirs = Kind.lifeModes(file), let mine = Kind.lifeModes(here) {
            // The later file goes first in both apps, so that two edits of one period in the same millisecond end the same in both.
            let merged = LifeModePeriod.merge(isLater ? [theirs, mine] : [mine, theirs])
            if merged != theirs, merged != mine {
                let past = RecordRules.changeStamp(now: now, after: coming.writtenAt)
                try files.write(merged, to: .lifeModes, by: me, now: past, pastTheCopy: true)
                return .merged
            }
            // The same periods in both: the files' dates decide which envelope they're in, or two apps reading at once would swap for ever.
            if merged != mine { isLater = true } else if merged != theirs { isLater = false }
        } else if onDisk.schemaVersion <= kind.schemaVersion, !kind.reads(here) {
            // Damaged here, so there's nothing to merge, and the date it says would keep a good one out.
            isLater = true
        } else if !bothWrite {
            // Only the other app writes it, so a date that can't be right came from its clock once, and would keep all its news out until
            // then. A day is more than any zone or a clock that's a little off. (Past a day in both, the later wins as ever.)
            let tomorrow = now.addingTimeInterval(86_400)
            if onDisk.writtenAt.asStamp > tomorrow, coming.writtenAt.asStamp <= tomorrow { isLater = true }
        }
        guard isLater else { return .older }
        try files.put(file, at: path)
        return .written
    }

    private static func later(_ coming: EnvelopeHeader, _ file: Data, than onDisk: EnvelopeHeader, _ here: Data) -> Bool {
        let (theirs, mine) = (coming.writtenAt.asStamp, onDisk.writtenAt.asStamp)
        return theirs == mine ? here.lexicographicallyPrecedes(file) : theirs > mine
    }

    /// One of the files the apps write, whatever its payload.
    private struct Kind: Sendable {
        let schemaVersion: Int
        /// Why the bytes can't be read. Nil when they decode, migrated when they're older.
        let problem: @Sendable (Data) -> SharedFileProblem?

        init<T>(_ key: SharedKey<T>) {
            schemaVersion = key.schemaVersion
            problem = { file in
                var problem: SharedFileProblem?
                _ = key.open(file) { problem = $0 }
                return problem
            }
        }

        func reads(_ file: Data) -> Bool { problem(file) == nil }

        static let all: [String: Kind] = [
            SharedKey.profile.path: Kind(.profile),
            SharedKey.lifeModes.path: Kind(.lifeModes),
            SharedKey.calendar.path: Kind(.calendar),
            SharedKey.nutrition.path: Kind(.nutrition),
            SharedKey.summary(.liftTrack).path: Kind(.summary(.liftTrack)),
            SharedKey.summary(.macroTrack).path: Kind(.summary(.macroTrack)),
            SharedKey.scores(.liftTrack).path: Kind(.scores(.liftTrack)),
            SharedKey.scores(.macroTrack).path: Kind(.scores(.macroTrack)),
        ]

        static func lifeModes(_ file: Data) -> [LifeModePeriod]? { SharedKey.lifeModes.open(file) { _ in }?.payload }
    }
}
