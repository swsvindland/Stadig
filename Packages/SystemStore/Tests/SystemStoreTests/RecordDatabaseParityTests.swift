import Foundation
import SQLiteStore
import SystemCore
import Testing

@testable import SystemStore

/// RecordDatabase (SQLite, for Android) against RecordStore (SwiftData): the same writes read the same,
/// and a backup from either restores in the other.
@MainActor
@Suite("RecordDatabase parity")
struct RecordDatabaseParityTests {
    /// 2096, so both stores stamp a tombstone at "the last edit + 1 ms", whatever the real clock says.
    private let base = Date(wholeMilliseconds: 4_000_000_000_000)

    private func at(_ offset: Int64) -> Date { Date(wholeMilliseconds: base.wholeMilliseconds + offset) }

    private func records(_ data: Data) throws -> [BackupRecord] { try BackupFile(data: data).records }

    @Test func sameWritesReadTheSame() throws {
        let store = memoryStore()
        let database = try RecordDatabase.inMemory()
        let a = Lift(name: "a", updatedAt: at(10))
        let b = Lift(name: "b", updatedAt: at(20))
        let c = Lift(name: "c", updatedAt: at(30))
        let d = UUID()
        let e = UUID()

        store.save([a, b])
        try database.save([a, b])

        var olderA = a
        olderA.name = "older a"
        olderA.updatedAt = at(5)
        store.save([olderA])
        try database.save([olderA])

        // Deleted "now" (2026) is before 2096's edit, so the tombstone is stamped one millisecond past it.
        store.delete(Lift.self, ids: [b.id])
        try database.delete(Lift.self, ids: [b.id], now: Date())

        var againB = b
        againB.name = "b again"
        againB.updatedAt = at(21)
        store.save([againB])
        try database.save([againB])

        store.save([c])
        try database.save([c])
        store.delete(Lift.self, ids: [c.id])
        try database.delete(Lift.self, ids: [c.id], now: Date())

        let backup = BackupFile(
            app: .liftTrack, created: base,
            records: [
                BackupRecord(
                    kind: "lift", uuid: d, updatedAt: at(40), schemaVersion: 1,
                    payload: try v1Payload(id: d, title: "old d", reps: 3, updatedAt: at(40)), deleted: false),
                BackupRecord(kind: "lift", uuid: e, updatedAt: at(50), schemaVersion: 3, payload: Data(#"{"x":1}"#.utf8), deleted: false),
            ])
        let data = try SystemJSON.encoder().encode(backup)
        let storeSummary = try store.importBackup(data, app: .liftTrack, shared: nil)
        let databaseSummary = try database.importBackup(data, app: .liftTrack)

        #expect(try database.all(Lift.self) == store.all(Lift.self))
        #expect(try database.deletedIDs(Lift.self) == store.deletedIDs(Lift.self))
        #expect(storeSummary == databaseSummary)
        for id in [a.id, b.id, c.id, d, e] {
            #expect(try database.get(Lift.self, id: id) == store.get(Lift.self, id: id))
        }
        let fromStore = try records(store.exportBackup(app: .liftTrack, shared: nil))
        let fromDatabase = try records(database.exportBackup(app: .liftTrack, created: base))
        #expect(fromDatabase.count == 5)
        #expect(fromStore.map(\.uuid) == fromDatabase.map(\.uuid))
        for (x, y) in zip(fromStore, fromDatabase) {
            #expect(x.kind == y.kind && x.uuid == y.uuid && x.updatedAt == y.updatedAt)
            #expect(x.schemaVersion == y.schemaVersion && x.payload == y.payload && x.deleted == y.deleted)
        }
    }

    @Test func backupsCrossBothWays() throws {
        let store = memoryStore()
        let a = Lift(name: "a", updatedAt: at(10))
        let b = Lift(name: "b", updatedAt: at(20))
        store.save([a, b])
        store.delete(Lift.self, ids: [b.id])
        let fromStore = try store.exportBackup(app: .liftTrack, shared: nil)

        let database = try RecordDatabase.inMemory()
        let intoDatabase = try database.importBackup(fromStore, app: .liftTrack)
        let fromDatabase = try database.exportBackup(app: .liftTrack, created: base)

        let again = memoryStore()
        let intoStore = try again.importBackup(fromDatabase, app: .liftTrack, shared: nil)
        let fromAgain = try again.exportBackup(app: .liftTrack, shared: nil)

        func same(_ x: Data, _ y: Data) throws -> Bool {
            let left = try records(x)
            let right = try records(y)
            return left.count == right.count
                && zip(left, right).allSatisfy {
                    $0.kind == $1.kind && $0.uuid == $1.uuid && $0.updatedAt == $1.updatedAt && $0.schemaVersion == $1.schemaVersion
                        && $0.payload == $1.payload && $0.deleted == $1.deleted
                }
        }
        #expect(try records(fromStore).count == 2)
        #expect(try same(fromStore, fromDatabase))
        #expect(try same(fromDatabase, fromAgain))
        #expect(intoDatabase == intoStore)
        #expect(intoDatabase.records == 1)
        #expect(try database.all(Lift.self) == [a])
        #expect(again.all(Lift.self) == [a])
    }
}
