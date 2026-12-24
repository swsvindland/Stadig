import Foundation
import SystemCore
import Testing

@testable import SQLiteStore
@testable import SystemRecords

/// Rows written the way an older or a newer app would, through backups, and files from either.
@Suite("RecordDatabase upgrades")
struct RecordDatabaseUpgradeTests {
    private func restore(_ records: [BackupRecord], into database: RecordDatabase) throws {
        try database.importBackup(SystemJSON.encoder().encode(BackupFile(app: .liftTrack, created: t, records: records)), app: .liftTrack)
    }

    private func exported(_ database: RecordDatabase) throws -> [BackupRecord] {
        try BackupFile(data: database.exportBackup(app: .liftTrack, created: t)).records
    }

    /// A record's payload as its row holds it, byte for byte: an export lays it out again.
    private func storedPayload(_ id: UUID, in database: RecordDatabase) throws -> Data? {
        var payload: Data?
        try database.connection.query("SELECT payload FROM record WHERE uuid = ?1", [.text(id.uuidString)]) { payload = $0.blob(0) }
        return payload
    }

    @Test func anOlderRowReadsMigrated() throws {
        let database = try RecordDatabase.inMemory()
        let id = UUID()
        let old = BackupRecord(
            kind: "lift", uuid: id, updatedAt: t, schemaVersion: 1,
            payload: try v1Payload(id: id, title: "Squat", reps: 3, updatedAt: t), deleted: false)
        try restore([old], into: database)
        let stored = try #require(try storedPayload(id, in: database))
        #expect(try database.all(Lift.self) == [Lift(id: id, name: "Squat", reps: 3, notes: "", updatedAt: t)])
        #expect(try database.get(Lift.self, id: id)?.name == "Squat")
        // Still as it was stored until the record is saved.
        #expect(try exported(database).map(\.schemaVersion) == [1])
        #expect(try storedPayload(id, in: database) == stored)
        try database.save([Lift(id: id, name: "Squat", updatedAt: ms(t, 1))])
        #expect(try exported(database).map(\.schemaVersion) == [2])
    }

    @Test func aNewerRowIsLeftOutAndKept() throws {
        let database = try RecordDatabase.inMemory()
        let id = UUID()
        let payload = Data(#"{"future":true}"#.utf8)
        try restore([BackupRecord(kind: "lift", uuid: id, updatedAt: t, schemaVersion: 3, payload: payload, deleted: false)], into: database)
        #expect(try database.all(Lift.self).isEmpty)
        #expect(try database.get(Lift.self, id: id) == nil)
        #expect(try database.deletedIDs(Lift.self).isEmpty)
        try database.save([Lift(id: id, name: "Mine", updatedAt: ms(t, 10))])
        #expect(try database.all(Lift.self).isEmpty)
        let row = try #require(try exported(database).first)
        #expect(row.schemaVersion == 3)
        #expect(row.payload == payload)
        #expect(row.updatedAt == t)
    }

    /// `ids` lists what `all` and `get` read: an older row, which migrates, and not one from a newer app.
    @Test func idsLeaveOutANewerRow() throws {
        let database = try RecordDatabase.inMemory()
        let (older, current, newer) = (UUID(), UUID(), UUID())
        try restore(
            [
                BackupRecord(
                    kind: "lift", uuid: older, updatedAt: t, schemaVersion: 1,
                    payload: try v1Payload(id: older, title: "Squat", reps: 3, updatedAt: t),
                    deleted: false),
                BackupRecord(kind: "lift", uuid: newer, updatedAt: t, schemaVersion: 3, payload: Data(#"{"future":true}"#.utf8), deleted: false),
            ], into: database)
        try database.save([Lift(id: current, name: "Bench", updatedAt: t)])
        let ids = try database.ids(Lift.self)
        #expect(ids.count == 2 && Set(ids) == [older, current])
        #expect(try Set(database.all(Lift.self).map(\.id)) == Set(ids))
        for id in ids { #expect(try database.get(Lift.self, id: id) != nil) }
    }

    @Test func aNewerFileIsRefusedAndUntouched() throws {
        try withTemporaryFile { url in
            do {
                let database = try RecordDatabase(url: url)
                try database.save([Lift(name: "kept", updatedAt: t)])
            }
            let raw = try SQLiteConnection(path: url.path(percentEncoded: false))
            try raw.exec("PRAGMA user_version = 2")
            raw.close()
            let folder = url.deletingLastPathComponent()
            let before = try folderContents(folder)
            // The system's SQLite leaves `-wal` and `-shm` behind after a close, the vendored one doesn't: either
            // way, a refusal adds none and changes none of what is there.
            #expect(before.keys.contains("records.sqlite"))
            #expect(throws: SystemStoreError.newerDatabase(stored: 2, known: 1)) { try RecordDatabase(url: url) }
            #expect(try folderContents(folder) == before)
        }
    }

    /// Every file in a folder by name, with its bytes.
    private func folderContents(_ folder: URL) throws -> [String: Data] {
        var files: [String: Data] = [:]
        for name in try FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false)) {
            files[name] = try Data(contentsOf: folder.appending(path: name))
        }
        return files
    }

    /// A newer app killed mid-run: its `user_version` is only in the `-wal`. The refusal leaves the main file
    /// and the `-wal` byte for byte as they were (a `-shm` may appear: it is only an index of the `-wal`).
    @Test func aNewerVersionStillInTheWalIsRefusedAndNotCheckpointed() throws {
        try withTemporaryFile { url in
            do {
                let database = try RecordDatabase(url: url)
                try database.save([Lift(name: "kept", updatedAt: t)])
            }
            let writer = try SQLiteConnection(path: url.path(percentEncoded: false))
            defer { writer.close() }
            try writer.exec("PRAGMA journal_mode = WAL")
            try writer.exec("PRAGMA wal_autocheckpoint = 0")
            try writer.exec("PRAGMA user_version = 2")
            // What a killed process leaves: copy the files while the writer is still open.
            let copy = url.deletingLastPathComponent().appending(path: "killed/records.sqlite")
            try FileManager.default.createDirectory(at: copy.deletingLastPathComponent(), withIntermediateDirectories: true)
            for suffix in ["", "-wal"] {
                try FileManager.default.copyItem(
                    atPath: url.path(percentEncoded: false) + suffix, toPath: copy.path(percentEncoded: false) + suffix)
            }
            let walBefore = try Data(contentsOf: URL(filePath: copy.path(percentEncoded: false) + "-wal"))
            #expect(!walBefore.isEmpty)
            let mainBefore = try Data(contentsOf: copy)
            #expect(throws: SystemStoreError.newerDatabase(stored: 2, known: 1)) { try RecordDatabase(url: copy) }
            #expect(try Data(contentsOf: copy) == mainBefore)
            #expect(try Data(contentsOf: URL(filePath: copy.path(percentEncoded: false) + "-wal")) == walBefore)
        }
    }

    /// The re-read in `prepare` guards a file that turned newer after the look in `init`; no input reaches it
    /// through `init(url:)` any more, so it is called directly.
    @Test func prepareRefusesANewerFileBeforeAnyWrite() throws {
        try withTemporaryFile { url in
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let first = try SQLiteConnection(path: url.path(percentEncoded: false))
            try first.exec("PRAGMA user_version = 2")
            first.close()
            let before = try Data(contentsOf: url)
            let connection = try SQLiteConnection(path: url.path(percentEncoded: false))
            #expect(throws: SystemStoreError.newerDatabase(stored: 2, known: 1)) { try RecordDatabase.prepare(connection, wal: true) }
            #expect(try Data(contentsOf: url) == before)
            #expect(try raw(url).queryInt("SELECT count(*) FROM sqlite_master") == 0)
        }
    }

    /// The same for one that turned newer after `prepare`'s own look, just before the table is made.
    @Test func theTableIsNotMadeInAFileThatTurnedNewer() throws {
        try withTemporaryFile { url in
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            do { try raw(url).exec("PRAGMA user_version = 2") }
            let before = try Data(contentsOf: url)
            do {
                let connection = try raw(url)
                #expect(throws: SystemStoreError.newerDatabase(stored: 2, known: 1)) { try RecordDatabase.makeTable(connection) }
            }
            #expect(try Data(contentsOf: url) == before)
        }
    }

    private func raw(_ url: URL) throws -> SQLiteConnection { try SQLiteConnection(path: url.path(percentEncoded: false)) }

    @Test func aFileWithoutTheTableGetsIt() throws {
        try withTemporaryFile { url in
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data().write(to: url)
            let database = try RecordDatabase(url: url)
            #expect(try database.all(Lift.self).isEmpty)
            let a = Lift(name: "a", updatedAt: t)
            try database.save([a])
            #expect(try database.all(Lift.self) == [a])
            let raw = try SQLiteConnection(path: url.path(percentEncoded: false))
            #expect(try raw.queryInt("PRAGMA user_version") == Int64(RecordDatabase.fileVersion))
        }
    }

    /// The table is made and the version set in one transaction, so only a file from somewhere else has one without the
    /// other. Either way it gets what's missing and keeps its rows.
    @Test func aFileWithATableAndNoVersionGetsOne() throws {
        try withTemporaryFile { url in
            let kept = Lift(name: "kept", updatedAt: t)
            do { try RecordDatabase(url: url).save([kept]) }
            do { try raw(url).exec("PRAGMA user_version = 0") }
            #expect(try RecordDatabase(url: url).all(Lift.self) == [kept])
            #expect(try raw(url).queryInt("PRAGMA user_version") == Int64(RecordDatabase.fileVersion))
        }
    }

    @Test func aFileWithAVersionAndNoTableGetsIt() throws {
        try withTemporaryFile { url in
            do { _ = try RecordDatabase(url: url) }
            do { try raw(url).exec("DROP TABLE record") }
            let database = try RecordDatabase(url: url)
            let a = Lift(name: "a", updatedAt: t)
            try database.save([a])
            #expect(try database.all(Lift.self) == [a])
        }
    }

    @Test func recordsSurviveReopening() throws {
        try withTemporaryFile { url in
            let a = Lift(name: "a", updatedAt: t)
            do {
                let database = try RecordDatabase(url: url)
                try database.save([a])
            }
            #expect(try RecordDatabase(url: url).all(Lift.self) == [a])
        }
    }
}
