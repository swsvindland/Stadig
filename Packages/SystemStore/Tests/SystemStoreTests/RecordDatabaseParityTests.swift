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

    /// A backup holding a lift an older app stored (`old`), and one from an app newer than this (`newer`).
    private func olderAndNewer(_ old: UUID, _ newer: UUID) throws -> Data {
        let backup = BackupFile(
            app: .liftTrack, created: base,
            records: [
                BackupRecord(
                    kind: "lift", uuid: old, updatedAt: at(40), schemaVersion: 1,
                    payload: try v1Payload(id: old, title: "old d", reps: 3, updatedAt: at(40)), deleted: false),
                BackupRecord(kind: "lift", uuid: newer, updatedAt: at(50), schemaVersion: 3, payload: Data(#"{"x":1}"#.utf8), deleted: false),
            ])
        return try SystemJSON.encoder().encode(backup)
    }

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

        let data = try olderAndNewer(d, e)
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

    /// A backup of one lift with a stamp the app can't write, as text.
    private func backup(_ name: String, _ id: UUID, stamp: String) -> Data {
        Data(
            (#"{"format":"system-backup","formatVersion":1,"app":"liftTrack","created":0,"records":[{"kind":"lift","uuid":"\#(id)","#
                + #""updatedAt":\#(stamp),"schemaVersion":2,"deleted":false,"#
                + #""payload":{"id":"\#(id)","name":"\#(name)","notes":"","reps":5,"updatedAt":\#(stamp)}}]}"#).utf8)
    }

    /// Both stores after the same backups, in turn: what's kept, as the next backup has it.
    private func kept(_ backups: [Data], then change: (RecordStore, RecordDatabase) throws -> Void = { _, _ in }) throws -> [BackupRecord] {
        let store = memoryStore()
        let database = try RecordDatabase.inMemory()
        for data in backups {
            #expect(try store.importBackup(data, app: .liftTrack, shared: nil) == database.importBackup(data, app: .liftTrack))
        }
        try change(store, database)
        #expect(try database.all(Lift.self) == store.all(Lift.self) && database.all(Lift.self) == store.uncachedAll(Lift.self))
        let fromStore = try records(store.exportBackup(app: .liftTrack, shared: nil))
        let fromDatabase = try records(database.exportBackup(app: .liftTrack, created: base))
        #expect(fromStore.map { RecordVersion($0) } == fromDatabase.map { RecordVersion($0) })
        return fromStore
    }

    /// A stamp that can't be written counts as the oldest there is, in both: it's restored, loses to any real copy, and never
    /// holds up a save or a delete.
    @Test(arguments: ["1e300", "-1e300"]) func damagedStampsSettleTheSame(stamp: String) throws {
        let id = UUID()
        let damaged = backup("Damaged", id, stamp: stamp)
        let real = backup("Real", id, stamp: "1000")
        func name(_ record: BackupRecord?) throws -> String { try SystemJSON.decoder().decode(Lift.self, from: #require(record).payload).name }

        #expect(try name(kept([damaged]).first) == "Damaged")
        #expect(try name(kept([damaged, real]).first) == "Real")
        #expect(try name(kept([real, damaged]).first) == "Real")

        let other = backup("Other", id, stamp: stamp == "1e300" ? "-1e300" : "1e300")
        let either = try kept([damaged, other])
        let turned = try kept([other, damaged])
        #expect(either.map { RecordVersion($0) } == turned.map { RecordVersion($0) })
        #expect(either.map(\.updatedAt) == [Date(timeIntervalSince1970: 0)])

        var changed = Lift(id: id, name: "Changed", updatedAt: at(0))
        let saved = try kept([damaged]) { store, database in
            store.save([changed])
            try database.save([changed], allOrNone: true)
        }
        #expect(try name(saved.first) == "Changed")
        // Read, renamed and saved without a new stamp, as nothing should.
        let again = try kept([damaged]) { store, database in
            changed = try #require(store.get(Lift.self, id: id))
            changed.name = "Kept"
            store.save([changed])
            try database.save([changed], allOrNone: true)
        }
        #expect(try name(again.first) == "Kept" && again.first?.updatedAt == Date(timeIntervalSince1970: 0))
        let gone = try kept([damaged]) { store, database in
            store.delete(Lift.self, ids: [id])
            // `RecordStore` stamps it with the clock's time, which is given here, so both have the one.
            let stamp = try #require(store.rows(kind: Lift.kind).first).updatedAt
            try database.delete(Lift.self, ids: [id], now: stamp)
        }
        #expect(gone.map(\.deleted) == [true] && gone.map(\.updatedAt) != [Date(timeIntervalSince1970: 0)])
    }

    @Test func insertsReadTheSame() throws {
        let store = memoryStore()
        let database = try RecordDatabase.inMemory()

        // Ids nothing else has: the same records from both, to the millisecond.
        let fresh = [Weight(kilos: 80, updatedAt: at(10).addingTimeInterval(0.000_4)), Weight(kilos: 81, updatedAt: at(20))]
        let made = try database.insert(fresh)
        #expect(made.stored == store.insert(fresh))
        #expect(made.stored.map(\.updatedAt) == [at(10), at(20)] && made.skipped.isEmpty)
        #expect(try database.all(Weight.self) == store.all(Weight.self))

        // A taken id: RecordStore answers with the record and keeps a second row, RecordDatabase says it
        // isn't newer and keeps the one. The newest speaks for it in both, once RecordStore reads its rows:
        // `insert` takes an id for new, so until then the cached list shows the record it was just given.
        let late = Weight(id: fresh[1].id, kilos: 82, updatedAt: at(15))
        #expect(store.insert([late]) == [late])
        let over = try database.insert([late])
        #expect(over.stored.isEmpty && over.skipped == [late.id: .notNewer])
        #expect(store.rows(kind: Weight.kind).count == 3)
        #expect(try records(database.exportBackup(app: .liftTrack, created: base)).count == 2)
        #expect(try database.all(Weight.self) == store.uncachedAll(Weight.self))
        #expect(try database.get(Weight.self, id: late.id)?.kilos == 81)

        // One that can't be encoded: both store the rest.
        let unwritable = Weight(kilos: .nan, updatedAt: at(30))
        let rest = Weight(kilos: 83, updatedAt: at(31))
        let mixed = try database.insert([unwritable, rest])
        #expect(store.insert([unwritable, rest]) == [rest])
        #expect(mixed.stored == [rest] && mixed.skipped == [unwritable.id: .notEncoded])
        #expect(try database.all(Weight.self) == store.uncachedAll(Weight.self))
    }

    @Test func backupsCrossBothWays() throws {
        let store = memoryStore()
        let a = Lift(name: "a", updatedAt: at(10))
        let b = Lift(name: "b", updatedAt: at(20))
        store.save([a, b])
        store.delete(Lift.self, ids: [b.id])
        let c = Lift(name: "c", updatedAt: at(30))
        #expect(store.insert([c]) == [c])
        let d = UUID()
        let e = UUID()
        try store.importBackup(olderAndNewer(d, e), app: .liftTrack, shared: nil)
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
        #expect(try records(fromStore).count == 5)
        #expect(try same(fromStore, fromDatabase))
        #expect(try same(fromDatabase, fromAgain))
        #expect(intoDatabase == intoStore)
        #expect(intoDatabase.records == 4)
        // The old one migrated, and the newer app's carried across without being shown.
        let migrated = Lift(id: d, name: "old d", reps: 3, notes: "", updatedAt: at(40))
        #expect(try database.all(Lift.self) == [migrated, c, a])
        #expect(again.all(Lift.self) == [migrated, c, a])
        #expect(try database.get(Lift.self, id: e) == nil && again.get(Lift.self, id: e) == nil)

        // One made on Android after the restore, going back to the iPhone.
        let f = Lift(name: "f", updatedAt: at(60))
        #expect(try database.insert([f]).stored == [f])
        let summary = try again.importBackup(database.exportBackup(app: .liftTrack, created: base), app: .liftTrack, shared: nil)
        #expect(summary.records == 1)
        #expect(again.all(Lift.self) == [f, migrated, c, a])
        #expect(try same(database.exportBackup(app: .liftTrack, created: base), again.exportBackup(app: .liftTrack, shared: nil)))
    }
}
