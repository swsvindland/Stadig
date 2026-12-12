import Foundation
import LiftEngine
import SQLiteStore
import SystemRecords

/// Stadig Lift's records on this device. One per process, used on the bridge's Swift thread: the database isn't safe
/// to share between threads.
///
/// The records are SystemRecords' `RecordDatabase`, in the SQLite file Kotlin names: `lift.sqlite` in the app's
/// `noBackupFilesDir`, so Android's Auto Backup never carries it. The same rows, migrations and newest-wins reading as
/// the Apple apps' store, decided by the same code.
public final class LiftStore {
    let database: RecordDatabase

    /// Opens the file at `path`, creating it and its folder if they aren't there. A file a newer version of the app
    /// wrote is `.newerData`, and is left as it was; anything else SQLite or the file system refuses is `.storage`.
    public init(path: String) throws(LiftCoreError) {
        do {
            database = try RecordDatabase(url: URL(fileURLWithPath: path))
        } catch {
            throw LiftCoreError(error)
        }
    }

    /// The history, as `BridgeJSON` of a `HistoryScreen`: what Kotlin decodes.
    public func historyJSON() throws(LiftCoreError) -> String {
        BridgeJSON.string(try history())
    }

    /// The history as a value; `historyJSON()` is its JSON.
    func history() throws(LiftCoreError) -> HistoryScreen {
        do {
            return HistoryScreen(try database.all(SessionRecord.self))
        } catch {
            throw LiftCoreError(error)
        }
    }

    /// Saves `record`, as `RecordDatabase` decides: an older copy than the one stored is ignored.
    func save(_ record: SessionRecord) throws(LiftCoreError) {
        do {
            try database.save([record])
        } catch {
            throw LiftCoreError(error)
        }
    }
}

extension LiftCoreError {
    /// A store's error as the bridge reports it: a newer file is the one Kotlin tells apart (`NewerData`), and
    /// everything else is `.storage`, with the store's own words for the log.
    init(_ error: SystemStoreError) {
        switch error {
        case .newerDatabase: self = .newerData
        default: self = .storage(String(describing: error))
        }
    }
}
