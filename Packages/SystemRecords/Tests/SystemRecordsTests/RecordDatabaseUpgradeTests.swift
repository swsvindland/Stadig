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

    private func temporaryFile() -> URL {
        FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString)/records.sqlite")
    }

    @Test func anOlderRowReadsMigrated() throws {
        let database = try RecordDatabase.inMemory()
        let id = UUID()
        let old = BackupRecord(
            kind: "lift", uuid: id, updatedAt: t, schemaVersion: 1,
            payload: try v1Payload(id: id, title: "Squat", reps: 3, updatedAt: t), deleted: false)
        try restore([old], into: database)
        #expect(try database.all(Lift.self) == [Lift(id: id, name: "Squat", reps: 3, notes: "", updatedAt: t)])
        #expect(try database.get(Lift.self, id: id)?.name == "Squat")
        // Still as it was stored until the record is saved.
        #expect(try exported(database).map(\.schemaVersion) == [1])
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

    @Test func aNewerFileIsRefusedAndUntouched() throws {
        let url = temporaryFile()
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

    /// Every file in a folder by name, with its bytes.
    private func folderContents(_ folder: URL) throws -> [String: Data] {
        var files: [String: Data] = [:]
        for name in try FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false)) {
            files[name] = try Data(contentsOf: folder.appending(path: name))
        }
        return files
    }

    @Test func aFileWithoutTheTableGetsIt() throws {
        let url = temporaryFile()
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

    @Test func recordsSurviveReopening() throws {
        let url = temporaryFile()
        let a = Lift(name: "a", updatedAt: t)
        do {
            let database = try RecordDatabase(url: url)
            try database.save([a])
        }
        #expect(try RecordDatabase(url: url).all(Lift.self) == [a])
    }
}
