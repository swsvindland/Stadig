import BridgeSupport
import Foundation
import NutritionEngine
import SQLiteStore
import SystemCore
import SystemRecords

// What a person takes with them: a backup file, one restored, and their records as CSV. The files are made where Kotlin says, and it keeps
// them or shares them. Everything here runs on the one Swift thread, so a screen asked for meanwhile waits. The log has how long each took,
// with counts and sizes, and never a file's name or where it is.

extension MacroApp {
    static let dataLog = StadigLogger(subsystem: "dev.svindland.stadig.macro", category: "data")

    /// Writes a backup of every record into `folder`, which is made if it isn't there, as `BridgeJSON` of a `MacroBackupMade`. It's in its
    /// place whole or not at all: a failure is `.storage`, and leaves what was there before. There are no shared files in it: nothing is
    /// shared with Stadig Lift here yet, and what this app takes up from it is in its own records.
    public func makeBackupJSON(folder: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let began = ContinuousClock.now
        let name = NutritionExport.backupName(on: moment.today)
        let url = URL(fileURLWithPath: folder, isDirectory: true).appending(path: name)
        try Self.files("make a backup") { try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true) }
        let receipt: BackupReceipt
        do {
            receipt = try database.exportBackup(app: .macroTrack, created: moment.now, to: url)
        } catch {
            throw MacroCoreError(error)
        }
        Self.dataLog.notice("Made a backup: \(receipt.records) records, \(receipt.bytes) bytes, \(Self.milliseconds(since: began)) ms")
        return BridgeJSON.string(
            MacroBackupMade(path: url.path(percentEncoded: false), name: name, bytes: receipt.bytes, records: receipt.records))
    }

    /// Merges the backup at `path` into the store, as `BridgeJSON` of a `MacroRestoreAnswer`: the newest copy of each record wins, and an
    /// iPhone's shared files are read past. A file that isn't a backup, or not one for here, is an answer that says so. Anything else that
    /// goes wrong is `.storage`, with the store as it was. Once the records are in it's no failure any more, also when they can't be read
    /// again (`MacroRestoreAnswer.status`). However much the reading after it saves, it's one step of `revision`.
    public func restoreBackupJSON(path: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let began = ContinuousClock.now
        let data = try Self.files("read the backup") { try Data(contentsOf: URL(fileURLWithPath: path), options: .mappedIfSafe) }
        let summary: BackupSummary
        do {
            summary = try database.importBackup(data, app: .macroTrack)
        } catch {
            switch error {
            case .notABackup, .backupFromNewerVersion, .backupFromOtherApp:
                try records(at: moment)
                return BridgeJSON.string(MacroRestoreAnswer(refused: error.errorDescription, records: 0, status: status(moment)))
            default: throw MacroCoreError(error)
            }
        }
        Self.dataLog.notice("Restored a backup: \(summary.records) records of \(data.count) bytes, \(Self.milliseconds(since: began)) ms")
        let after = revision + 1
        for held in Held.allCases { letGo(of: held, after: .restore) }
        var status: MacroAppStatus?
        do throws(MacroCoreError) {
            // Before the status is made: somebody new here is set up by it.
            try analysed(at: moment)
            revision = after
            status = self.status(moment)
        } catch {
            revision = after
            Self.dataLog.error("Couldn't read again after a restore: \(String(describing: error), privacy: .public)")
        }
        return BridgeJSON.string(MacroRestoreAnswer(refused: nil, records: summary.records, status: status))
    }

    /// Writes the records as CSV files into a folder of the day's own in `folder`, as `BridgeJSON` of a `MacroCSVMade`. One made earlier
    /// that day goes first, so nothing is left in it of what isn't there any more. The diary has what's been eaten, and not what's logged
    /// for later.
    public func makeCSVJSON(folder: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let (records, analysed) = try analysed(at: moment, settling: true)
        let began = ContinuousClock.now
        let tables = NutritionExport.tables(
            entries: records.foodLog.eaten, weighIns: records.weighIns, checkIns: records.checkIns, days: records.dayStatus,
            supplements: records.supplementLogs, water: records.water, fasts: analysed.analysis?.fasts ?? [], now: moment.now,
            calendar: moment.calendar)
        let place = URL(fileURLWithPath: folder, isDirectory: true)
            .appending(path: NutritionExport.folderName(on: moment.today), directoryHint: .isDirectory)
        let made = try Self.files("write the CSV files") { try Self.write(NutritionExport.files(tables), into: place) }
        Self.dataLog.notice("Made \(made.count) CSV files, \(Self.milliseconds(since: began)) ms")
        return BridgeJSON.string(MacroCSVMade(files: made))
    }

    /// Writes the files into a folder made anew at `place`, all of them or none: half of someone's log mustn't be taken for all of it.
    static func write(_ files: [NutritionExportFile], into place: URL) throws -> [MacroCSVFile] {
        let manager = FileManager.default
        let path = place.path(percentEncoded: false)
        do {
            if manager.fileExists(atPath: path) { try manager.removeItem(atPath: path) }
            try manager.createDirectory(atPath: path, withIntermediateDirectories: true)
            return try files.map { file in
                let url = place.appending(path: file.name)
                try file.data.write(to: url)
                return MacroCSVFile(name: file.name, path: url.path(percentEncoded: false))
            }
        } catch {
            // As far as it goes. What's left goes as the next one is made.
            try? manager.removeItem(atPath: path)
            throw error
        }
    }

    /// What `work` does with files, whose errors have the file's name in their words: the log gets what it was for and the code.
    private static func files<Result>(_ what: String, _ work: () throws -> Result) throws(MacroCoreError) -> Result {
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

// MARK: - What's let go of

extension MacroApp {
    /// What puts other records in the place of those this handle was made of.
    enum Replaced { case restore, erase }

    /// Everything a handle holds, by its field's name. A field that's added has to be named here, and then `letGo` says what becomes of it
    /// (`everythingHeldIsNamed`).
    enum Held: String, CaseIterable {
        case database, catalog, supplementCatalog, openCatalogs, revision, analyses, records, analysed, due, scores, actions, nowChips
        case usualOffers, search, suggestedLog
        case tileOffers, matchOffers, loggerOffers, loggerSuggestions, failedTaps, openedFoods, sheetSaves, fitsOffers, fixes, drinkOffers, offers
        case unfinished, finishedUnsaid, settingUp, scan, stale, offersLongFasts, beforeRead, beforeReadOf, beforeSave, beforeDelete
    }

    /// Lets go of what's `held` when other records have taken the place of those it's of. After a restore the handle is as one that has been
    /// opened on what the store has now, but for what keeps a tap from being done twice.
    func letGo(of held: Held, after what: Replaced) {
        switch held {
        // They go on: a screen hears of what's new by the count, the store is the same file, and the catalogs have nothing of the person's.
        case .database, .catalog, .supplementCatalog, .openCatalogs, .revision, .analyses: break
        case .records: forgetRecords()
        // With the records. A tap that failed stays known, as one that it's too late for.
        case .scores, .search, .suggestedLog, .loggerSuggestions, .nowChips, .usualOffers, .tileOffers, .matchOffers, .loggerOffers, .fitsOffers,
            .fixes, .drinkOffers, .failedTaps, .sheetSaves:
            break
        // Kept after a restore. The iPhone sets an amount in a saved meal without another stamp for the food, and a backup can bring one:
        // only by the food as it was does the sheet that's open on it know that this is another.
        case .openedFoods: if what == .erase { openedFoods.empty() }
        // The next call reads the records and has them analysed, whatever these say.
        case .analysed: analysed = nil
        case .due, .stale: break
        // An Undo would bring some of what was there back, over what came in. The answers are kept after a restore: a tap whose answer was
        // lost is sent again, and what it logged is there still.
        case .actions: what == .restore ? actions.forgetSteps() : actions.forget()
        // The rest of a change to a plan that may be gone: Try again, or the next change, would save it.
        case .offers: offers = PlansOnOffer()
        case .unfinished: unfinished = [:]
        case .finishedUnsaid: finishedUnsaid = []
        // Somebody who came in with a backup is set up by what's in the store, and after an erase the next setup is a new one.
        case .settingUp: settingUp = SettingUp()
        // What it has found can be of a stack that isn't there any more. The scanner that's open goes on with a new one.
        case .scan: scan = nil
        // What this version of the app offers.
        case .offersLongFasts: break
        case .beforeRead, .beforeReadOf, .beforeSave, .beforeDelete: break
        }
    }
}
