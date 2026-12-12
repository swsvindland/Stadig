// The record contract (StoredRecord, SystemJSON, the backup file, CSV, the errors) lives in
// SystemRecords so it builds without SwiftData. Re-exported so the apps and tests keep importing
// SystemStore alone.
@_exported import SystemRecords
