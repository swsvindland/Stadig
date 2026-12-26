import BridgeSupport
import Foundation
import LiftEngine
import SQLiteStore
import SystemCore
import SystemRecords

// What a person takes with them: a backup file, one restored, and their records as CSV. The files are made where Kotlin says, and it keeps
// them or shares them. Everything here runs on the one Swift thread, so a screen asked for meanwhile waits. The log has how long each took,
// with counts and sizes and never a file's name.

extension LiftApp {
    /// Writes a backup of everything into `folder`, which is made if it isn't there, as `BridgeJSON` of a `BackupMade`. It's in its place
    /// whole or not at all: a failure is `.storage`, and leaves what was there before.
    public func makeBackupJSON(folder: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        try restoreLive(moment)
        let began = ContinuousClock.now
        let name = Export.backupName(on: moment.today)
        let url = URL(fileURLWithPath: folder, isDirectory: true).appending(path: name)
        try Self.files("make a backup") { try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true) }
        let receipt: BackupReceipt
        do {
            receipt = try database.exportBackup(app: .liftTrack, created: moment.now, to: url)
        } catch {
            throw LiftCoreError(error)
        }
        Self.log.notice("Made a backup: \(receipt.records) records, \(receipt.bytes) bytes, \(Self.milliseconds(since: began)) ms")
        return BridgeJSON.string(
            BackupMade(
                path: url.path(percentEncoded: false), name: name, bytes: receipt.bytes, records: receipt.records,
                photos: receipt.kinds[ProgressPhoto.kind] ?? 0))
    }

    /// Merges the backup at `path` into the store, as `BridgeJSON` of a `RestoreAnswer`: the newest copy of each record wins, and the
    /// session in progress goes on. A file that isn't a backup, or not one for here, is an answer that says so. Anything else that goes
    /// wrong is `.storage`, with the store as it was. Once the records are in it's no failure any more, also when they can't be read again
    /// (`RestoreAnswer.status`).
    public func restoreBackupJSON(path: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        try restoreLive(moment)
        let began = ContinuousClock.now
        let data = try Self.files("read the backup") { try Data(contentsOf: URL(fileURLWithPath: path), options: .mappedIfSafe) }
        let summary: BackupSummary
        do {
            summary = try database.importBackup(data, app: .liftTrack)
        } catch {
            switch error {
            case .notABackup, .backupFromNewerVersion, .backupFromOtherApp:
                try refresh(moment)
                return BridgeJSON.string(RestoreAnswer(refused: error.errorDescription, records: 0, status: status(moment)))
            default: throw LiftCoreError(error)
            }
        }
        Self.log.notice("Restored a backup: \(summary.records) records of \(data.count) bytes, \(Self.milliseconds(since: began)) ms")
        forgetRecords()
        do {
            // Before the status is made: a new phone is set up by it.
            try refresh(moment)
        } catch {
            Self.log.error("Couldn't read again after a restore: \(String(describing: error), privacy: .public)")
            return BridgeJSON.string(RestoreAnswer(refused: nil, records: summary.records, status: nil))
        }
        return BridgeJSON.string(RestoreAnswer(refused: nil, records: summary.records, status: status(moment)))
    }

    /// Writes the records as CSV files into a folder of the day's own in `folder`, as `BridgeJSON` of a `CSVMade`. One made earlier that
    /// day goes first, so nothing is left in it of what isn't there any more.
    public func makeCSVJSON(folder: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        try restoreLive(moment)
        let state = try current(moment)
        guard let profile = state.profile else { return BridgeJSON.string(CSVMade(files: [])) }
        let began = ContinuousClock.now
        let files = Export.files(liftState(state, profile: profile, moment))
        let place = URL(fileURLWithPath: folder, isDirectory: true).appending(path: Export.folderName(on: moment.today), directoryHint: .isDirectory)
        let made = try Self.files("write the CSV files") { try Self.write(files, into: place) }
        Self.log.notice("Made \(made.count) CSV files, \(Self.milliseconds(since: began)) ms")
        return BridgeJSON.string(CSVMade(files: made))
    }

    /// Writes the files into a folder made anew at `place`, all of them or none: half of someone's history mustn't be taken for all of it.
    static func write(_ files: [ExportFile], into place: URL) throws -> [CSVFileView] {
        let manager = FileManager.default
        let path = place.path(percentEncoded: false)
        do {
            if manager.fileExists(atPath: path) { try manager.removeItem(atPath: path) }
            try manager.createDirectory(atPath: path, withIntermediateDirectories: true)
            return try files.map { file in
                let url = place.appending(path: file.name)
                try file.data.write(to: url)
                return CSVFileView(name: file.name, path: url.path(percentEncoded: false))
            }
        } catch {
            // As far as it goes. What's left goes as the next one is made.
            try? manager.removeItem(atPath: path)
            throw error
        }
    }

    /// Debug builds' "Erase everything", as `BridgeJSON` of the `AppStatus` after it: nobody is set up. The session in progress goes too.
    public func debugErase(nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        try restoreLive(moment)
        do {
            try database.eraseAll()
        } catch {
            throw LiftCoreError(error)
        }
        forgetRecords()
        forgetSession()
        try refresh(moment)
        return BridgeJSON.string(status(moment))
    }

    /// What `work` does with files, whose errors have the file's name in their words: the log gets what it was for and the code.
    private static func files<Result>(_ what: String, _ work: () throws -> Result) throws(LiftCoreError) -> Result {
        do {
            return try work()
        } catch {
            let system = error as NSError
            throw .storage("Couldn't \(what): \(system.domain) \(system.code)")
        }
    }

    private static func milliseconds(since began: ContinuousClock.Instant) -> Int {
        let (seconds, attoseconds) = (ContinuousClock.now - began).components
        return Int(seconds) * 1000 + Int(attoseconds / 1_000_000_000_000_000)
    }
}
