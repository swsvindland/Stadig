// A backup made, one restored, and the CSV files. DataContract.kt mirrors these field for field, strictly decoded; the backup-made.json,
// restore-*.json and csv-made.json files hold the two to one shape (ContractTests).

/// A backup written to a file: whole and on the disk, or there would be an error instead.
struct BackupMade: Codable, Equatable {
    var path: String
    /// What it's called wherever it's kept: "Stadig Lift 2026-12-16.liftbackup".
    var name: String
    var bytes: Int
    /// The records in it, as a restore counts them, and how many of those are progress photos.
    var records: Int
    var photos: Int
}

/// What became of a file someone picked to restore.
struct RestoreAnswer: Codable, Equatable {
    /// Why it can't be restored, for the person to read. Nothing was changed then.
    var refused: String?
    /// How many records it put in or made newer. None when what's here was as new already.
    var records: Int
    /// Nil when the records are in and couldn't be read again, or a file shared with Stadig Macro couldn't be written after them. The person
    /// is told that, and not that nothing was restored: the same file restored once more does no harm, and finishes it.
    var status: AppStatus?
}

struct CSVMade: Codable, Equatable {
    /// One for each table. None before setup.
    var files: [CSVFileView]
}

struct CSVFileView: Codable, Equatable {
    var name: String
    var path: String
}
