import Foundation
import SystemCore
import Testing

@testable import SQLiteStore
@testable import SystemRecords

/// RecordDatabase's rules, on an in-memory database and on files.
@Suite("RecordDatabase")
struct RecordDatabaseTests {
    private func lift(_ name: String, at date: Date, id: UUID = UUID()) -> Lift { Lift(id: id, name: name, updatedAt: date) }

    private func backup(_ database: RecordDatabase) throws -> BackupFile {
        try BackupFile(data: database.exportBackup(app: .liftTrack, created: t))
    }

    @Test func savesAndReadsNewestFirst() throws {
        let database = try RecordDatabase.inMemory()
        let old = lift("old", at: t)
        let new = lift("new", at: ms(t, 5))
        try database.save([old, new])
        #expect(try database.all(Lift.self) == [new, old])
        #expect(try database.get(Lift.self, id: old.id) == old)
        #expect(try database.get(Lift.self, id: UUID()) == nil)
    }

    @Test func anOlderSaveIsIgnored() throws {
        let database = try RecordDatabase.inMemory()
        let current = lift("current", at: ms(t, 10))
        try database.save([current])
        var older = current
        older.name = "older"
        older.updatedAt = ms(t, 9)
        try database.save([older])
        #expect(try database.all(Lift.self) == [current])
        var same = current
        same.name = "same millisecond"
        try database.save([same])
        #expect(try database.get(Lift.self, id: current.id)?.name == "same millisecond")
    }

    @Test func aDeleteIsATombstone() throws {
        let database = try RecordDatabase.inMemory()
        let kept = lift("kept", at: t)
        let gone = lift("gone", at: t)
        try database.save([kept, gone])
        try database.delete(Lift.self, ids: [gone.id, UUID()], now: ms(t, 100))
        #expect(try database.all(Lift.self) == [kept])
        #expect(try database.deletedIDs(Lift.self) == [gone.id])
        #expect(try database.get(Lift.self, id: gone.id) == nil)
        let tombstone = try #require(try backup(database).records.first { $0.uuid == gone.id })
        #expect(tombstone.deleted)
        #expect(tombstone.payload.isEmpty)
        #expect(tombstone.updatedAt == ms(t, 100))
        // Deleting again changes nothing, and a deletion never lands before the last edit.
        try database.delete(Lift.self, ids: [gone.id], now: ms(t, 500))
        #expect(try backup(database).records.first { $0.uuid == gone.id }?.updatedAt == ms(t, 100))
        let late = lift("late", at: ms(t, 1000))
        try database.save([late])
        try database.delete(Lift.self, ids: [late.id], now: t)
        #expect(try backup(database).records.first { $0.uuid == late.id }?.updatedAt == ms(t, 1001))
    }

    /// Put back as it was stored: the record, its schema version and what this app doesn't read of it, past the deletion that stands.
    @Test func aDeletedRecordIsPutBackAsItWasStored() throws {
        let database = try RecordDatabase.inMemory()
        let id = UUID()
        // Written at version 1, by an app that also kept a tempo.
        let payload = Data(#"{"id":"\#(id.uuidString)","reps":3,"tempo":{"down":2.5,"up":1},"title":"Row","updatedAt":\#(t.wholeMilliseconds)}"#.utf8)
        let old = BackupRecord(kind: Lift.kind, uuid: id, updatedAt: t, schemaVersion: 1, payload: payload, deleted: false)
        try database.importBackup(SystemJSON.encoder().encode(BackupFile(app: .liftTrack, created: t, records: [old], shared: [:])), app: .liftTrack)
        let row = try #require(try database.row(kind: Lift.kind, id: id))
        try database.delete(Lift.self, ids: [id], now: ms(t, 100))
        #expect(try database.row(kind: Lift.kind, id: id)?.deleted == true)

        // The clock says it's before the delete.
        #expect(try database.putBack(row, now: ms(t, 50)))
        #expect(try database.get(Lift.self, id: id) == Lift(id: id, name: "Row", reps: 3, updatedAt: ms(t, 101)))
        let back = try #require(try backup(database).records.first)
        #expect(back.schemaVersion == 1 && !back.deleted && back.updatedAt == ms(t, 101))
        let stamped = String(decoding: payload, as: UTF8.self).replacing("\(t.wholeMilliseconds)", with: "\(ms(t, 101).wholeMilliseconds)")
        #expect(String(decoding: back.payload, as: UTF8.self) == stamped)
        // There already: whatever it is by now stays.
        #expect(try !database.putBack(row, now: ms(t, 900)))
        #expect(try backup(database).records.first?.updatedAt == ms(t, 101))
    }

    @Test func aRowThatIsntARecordIsntPutBack() throws {
        let database = try RecordDatabase.inMemory()
        for payload in ["", "[1]", "no"] {
            let row = RecordVersion(kind: Lift.kind, uuid: UUID(), updatedAt: t, schemaVersion: 2, payload: Data(payload.utf8), deleted: false)
            #expect(throws: SystemStoreError.self) { try database.putBack(row, now: t) }
            #expect(try database.row(kind: row.kind, id: row.uuid) == nil)
        }
    }

    @Test func idsLeaveOutTheDeleted() throws {
        let database = try RecordDatabase.inMemory()
        #expect(try database.ids(Lift.self).isEmpty)
        let records = (0..<5).map { lift("\($0)", at: ms(t, Int64($0))) }
        try database.save(records)
        try database.save([ScoreDayRecord(day: Day(year: 2026, month: 11, day: 2), scores: [.strength: 62], updatedAt: t)])
        try database.delete(Lift.self, ids: [records[1].id, records[3].id], now: ms(t, 100))
        let ids = try database.ids(Lift.self)
        #expect(ids.count == 3 && Set(ids) == Set([records[0], records[2], records[4]].map(\.id)), "this type's, and none deleted")
        // The same order whatever was saved last.
        var edited = records[0]
        edited.name = "edited"
        edited.updatedAt = ms(t, 200)
        try database.save([edited])
        #expect(try database.ids(Lift.self) == ids)
        #expect(try database.ids(ScoreDayRecord.self).count == 1)
    }

    @Test func theStampOfADeletedRecordIsTheDeletions() throws {
        let database = try RecordDatabase.inMemory()
        let record = lift("squat", at: t)
        try database.save([record])
        #expect(try database.stamp(of: Lift.self, id: record.id) == t)
        try database.delete(Lift.self, ids: [record.id], now: ms(t, 7_200_000))
        #expect(try database.get(Lift.self, id: record.id) == nil)
        #expect(try database.stamp(of: Lift.self, id: record.id) == ms(t, 7_200_000))
        // Which is what a save has to be later than to bring it back.
        #expect(try database.save([lift("squat", at: ms(t, 1), id: record.id)]) == [record.id: .notNewer])
        #expect(try database.stamp(of: Lift.self, id: record.id) == ms(t, 7_200_000))
        try database.save([lift("squat", at: ms(t, 7_200_001), id: record.id)])
        #expect(try database.stamp(of: Lift.self, id: record.id) == ms(t, 7_200_001))
    }

    @Test func aRecordNobodyWroteHasNone() throws {
        let database = try RecordDatabase.inMemory()
        let record = lift("squat", at: t)
        try database.save([record])
        #expect(try database.stamp(of: Lift.self, id: UUID()) == nil)
        #expect(try database.stamp(of: WriteOnly.self, id: record.id) == nil, "nor has another kind's by its id")
    }

    @Test func aSaveInADeletionsMillisecondWins() throws {
        let database = try RecordDatabase.inMemory()
        let record = lift("first", at: t)
        try database.save([record])
        try database.delete(Lift.self, ids: [record.id], now: t)
        // The deletion is stamped a millisecond past the edit; a save in that millisecond is later.
        var again = record
        again.name = "again"
        again.updatedAt = ms(t, 1)
        try database.save([again])
        #expect(try database.all(Lift.self) == [again])
        #expect(try database.deletedIDs(Lift.self).isEmpty)
    }

    @Test func insertReturnsWhatWasStored() throws {
        let database = try RecordDatabase.inMemory()
        let exact = Date(timeIntervalSince1970: 1_781_000_000.123_456)
        let made = try database.insert([lift("a", at: exact)])
        #expect(made.stored.count == 1 && made.skipped.isEmpty)
        #expect(made.stored[0].updatedAt == Date(wholeMilliseconds: 1_781_000_000_123))
        #expect(try database.all(Lift.self) == made.stored)
        let nothing = try database.insert([Lift]())
        #expect(nothing.stored.isEmpty && nothing.skipped.isEmpty)
    }

    /// A row as a newer version of the app would have left it.
    private func addNewer(_ kind: String, id: UUID, at date: Date, schema: Int = 2, to database: RecordDatabase) throws {
        let row = BackupRecord(kind: kind, uuid: id, updatedAt: date, schemaVersion: schema, payload: Data(#"{"stones":12}"#.utf8), deleted: false)
        try database.importBackup(SystemJSON.encoder().encode(BackupFile(app: .liftTrack, created: t, records: [row])), app: .liftTrack)
    }

    @Test func everyRecordIsStoredOrSkipped() throws {
        let database = try RecordDatabase.inMemory()
        let taken = Weight(kilos: 80, updatedAt: ms(t, 10))
        let newer = UUID()
        try database.save([taken])
        try addNewer(Weight.kind, id: newer, at: ms(t, 10), to: database)
        let before = try backup(database).records

        let fresh = Weight(kilos: 81, updatedAt: ms(t, 5))
        let unwritable = Weight(kilos: .nan, updatedAt: ms(t, 5))
        let made = try database.insert([
            fresh, Weight(id: taken.id, kilos: 82, updatedAt: ms(t, 9)), Weight(id: newer, kilos: 83, updatedAt: ms(t, 9)), unwritable,
        ])
        #expect(made.stored == [fresh])
        #expect(made.skipped == [taken.id: .notNewer, newer: .newerSchemaStored, unwritable.id: .notEncoded])
        #expect(try database.all(Weight.self) == [taken, fresh])
        #expect(
            try backup(database).records.filter { $0.uuid != fresh.id }.map(\.payload) == before.map(\.payload), "what was skipped changed nothing")
    }

    @Test func anInsertOverALaterDeletionIsNotNewer() throws {
        let database = try RecordDatabase.inMemory()
        let gone = lift("gone", at: t)
        try database.save([gone])
        try database.delete(Lift.self, ids: [gone.id], now: ms(t, 100))
        let made = try database.insert([lift("back", at: ms(t, 99), id: gone.id)])
        #expect(made.stored.isEmpty)
        #expect(made.skipped == [gone.id: .notNewer])
        #expect(try database.deletedIDs(Lift.self) == [gone.id])
    }

    /// One answer for each id, for the last copy given, as a save's is.
    @Test func anInsertAnswersOnceForAnIDGivenTwice() throws {
        let database = try RecordDatabase.inMemory()
        let other = Weight(kilos: 70, updatedAt: t)
        func copies(_ id: UUID) -> (older: Weight, newer: Weight) {
            (Weight(id: id, kilos: 80, updatedAt: ms(t, 1)), Weight(id: id, kilos: 81, updatedAt: ms(t, 2)))
        }

        let rising = copies(UUID())
        let last = try database.insert([rising.older, other, rising.newer])
        #expect(last.stored == [other, rising.newer] && last.skipped.isEmpty)
        #expect(try database.get(Weight.self, id: rising.newer.id) == rising.newer)

        let falling = copies(UUID())
        let first = try database.insert([falling.newer, falling.older])
        #expect(first.stored.isEmpty && first.skipped == [falling.newer.id: .notNewer])
        #expect(try database.get(Weight.self, id: falling.newer.id) == falling.newer, "the newer is kept all the same")
        let saved = copies(UUID())
        #expect(try database.save([saved.newer, saved.older]) == [saved.newer.id: .notNewer])

        // One that can't be written, then one that can.
        let mended = Weight(kilos: 82, updatedAt: ms(t, 3))
        var broken = mended
        broken.kilos = .nan
        let third = try database.insert([broken, mended])
        #expect(third.stored == [mended] && third.skipped.isEmpty)

        // And one that can, then one that can't: the answer is the last one's, and the first is kept.
        let sound = Weight(kilos: 83, updatedAt: ms(t, 4))
        var spoiled = sound
        spoiled.kilos = .nan
        spoiled.updatedAt = ms(t, 5)
        let fourth = try database.insert([sound, spoiled])
        #expect(fourth.stored.isEmpty && fourth.skipped == [sound.id: .notEncoded])
        #expect(try database.get(Weight.self, id: sound.id) == sound, "written, whatever the answer says")
    }

    /// An older record over a newer app's copy is refused for both reasons: the newer app's is the one given.
    @Test func aSaveAndAnInsertGiveTheSameReason() throws {
        let database = try RecordDatabase.inMemory()
        let id = UUID()
        try addNewer(Weight.kind, id: id, at: ms(t, 10), to: database)
        let older = Weight(id: id, kilos: 80, updatedAt: t)
        #expect(try database.save([older]) == [id: .newerSchemaStored])
        #expect(try database.insert([older]).skipped == [id: .newerSchemaStored])

        // Deleted since, that copy is only a later deletion.
        try database.delete(Weight.self, ids: [id], now: ms(t, 20))
        #expect(try database.save([older]) == [id: .notNewer])
        #expect(try database.insert([older]).skipped == [id: .notNewer])
    }

    /// Its row was written, so it counts as stored whether or not it can be read back.
    @Test func aRecordThatWontReadBackIsStillStored() throws {
        let database = try RecordDatabase.inMemory()
        let record = WriteOnly(updatedAt: t)
        let made = try database.insert([record])
        #expect(made.stored.map(\.id) == [record.id])
        #expect(made.skipped.isEmpty)
        #expect(try backup(database).records.map(\.uuid) == [record.id])
    }

    /// The error quotes what it couldn't read, which is what the log is for, except of a kind that is private.
    @Test func aPrivateRecordIsLoggedByItsIDAlone() {
        let id = UUID()
        let error = DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Not a weight: 82.5"))
        let words = RecordDatabase.words(Weight.self, id, error)
        #expect(words.hasPrefix("weight \(id): ") && words.contains("82.5"))
        #expect(RecordDatabase.words(SecretWeight.self, id, error) == "secretWeight \(id)")
    }

    @Test func aSaveSaysWhatItIgnored() throws {
        let database = try RecordDatabase.inMemory()
        let taken = Weight(kilos: 80, updatedAt: ms(t, 10))
        let newer = UUID()
        #expect(try database.save([taken]) == [taken.id: .written])
        try addNewer(Weight.kind, id: newer, at: t, to: database)

        let fresh = Weight(kilos: 81, updatedAt: t)
        let unwritable = Weight(kilos: .nan, updatedAt: t)
        let outcomes = try database.save([
            fresh, Weight(id: taken.id, kilos: 82, updatedAt: ms(t, 9)), Weight(id: newer, kilos: 83, updatedAt: ms(t, 50)), unwritable,
        ])
        #expect(outcomes == [fresh.id: .written, taken.id: .notNewer, newer: .newerSchemaStored, unwritable.id: .notEncoded])
        #expect(try database.all(Weight.self) == [taken, fresh])
        #expect(try database.save([Weight]()).isEmpty)
    }

    @Test func allOrNoneWritesNothingWhenOneIsRefused() throws {
        let database = try RecordDatabase.inMemory()
        let taken = Weight(kilos: 80, updatedAt: ms(t, 10))
        let newer = UUID()
        try database.save([taken])
        try addNewer(Weight.kind, id: newer, at: t, to: database)
        let before = try database.exportBackup(app: .liftTrack, created: t)
        let refused: [(Weight, String)] = [
            (Weight(id: taken.id, kilos: 82, updatedAt: ms(t, 9)), "notNewer"),
            (Weight(id: newer, kilos: 83, updatedAt: ms(t, 50)), "newerSchemaStored"), (Weight(kilos: .nan, updatedAt: t), "notEncoded"),
        ]
        for (record, reason) in refused {
            #expect(throws: SystemStoreError.notWritten(kind: Weight.kind, reason: reason)) {
                try database.save([Weight(kilos: 81, updatedAt: t), record], allOrNone: true)
            }
            #expect(try database.exportBackup(app: .liftTrack, created: t) == before, "\(reason): not the one beside it either")
        }
        let changed = Weight(id: taken.id, kilos: 82, updatedAt: ms(t, 11))
        #expect(try database.save([changed], allOrNone: true) == [taken.id: .written])
    }

    /// `Int32` stands in for the `Int` of a 32-bit phone, where such a version used to trap.
    @Test func aVersionTooBigReadsAsNewer() throws {
        #expect(RecordDatabase.schemaVersion(3, as: Int.self) == 3)
        #expect(RecordDatabase.schemaVersion(.max, as: Int.self) == .max)
        #expect(RecordDatabase.schemaVersion(.max, as: Int32.self) == .max)

        let database = try RecordDatabase.inMemory()
        let id = UUID()
        try addNewer(Weight.kind, id: id, at: t, schema: .max, to: database)
        #expect(try database.all(Weight.self).isEmpty)
        #expect(try database.save([Weight(id: id, kilos: 80, updatedAt: ms(t, 10))]) == [id: .newerSchemaStored])
    }

    @Test func aFailedCommitThrowsAndWritesNothing() throws {
        let database = try RecordDatabase.inMemory()
        let before = lift("before", at: t)
        try database.save([before])
        database.nextCommitFailure = .database(code: 13, message: "full")
        #expect(throws: SystemStoreError.database(code: 13, message: "full")) {
            try database.save([lift("a", at: ms(t, 1)), lift("b", at: ms(t, 2)), lift("c", at: ms(t, 3))])
        }
        #expect(try database.all(Lift.self) == [before])
        database.nextCommitFailure = .database(code: 13, message: "full")
        #expect(throws: SystemStoreError.database(code: 13, message: "full")) {
            try database.insert([lift("a", at: ms(t, 1)), lift("b", at: ms(t, 2))])
        }
        #expect(try database.all(Lift.self) == [before])
        let after = lift("after", at: ms(t, 4))
        try database.save([after])
        #expect(try database.all(Lift.self) == [after, before])
    }

    @Test func reopensAfterARolledBackSave() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString)/records.sqlite")
        var database: RecordDatabase? = try RecordDatabase(url: url)
        let kept = lift("kept", at: t)
        try database?.save([kept])
        database?.nextCommitFailure = .database(code: 13, message: "full")
        #expect(throws: SystemStoreError.self) { try database?.save([lift("lost", at: ms(t, 1))]) }
        database = nil
        let reopened = try RecordDatabase(url: url)
        #expect(try reopened.all(Lift.self) == [kept])
        let next = lift("next", at: ms(t, 2))
        try reopened.save([next])
        #expect(try reopened.all(Lift.self) == [next, kept])
    }

    @Test func eraseAllEmptiesEveryKind() throws {
        let database = try RecordDatabase.inMemory()
        try database.save([lift("a", at: t)])
        let other = BackupFile(
            app: .liftTrack, created: t,
            records: [BackupRecord(kind: "settings", uuid: UUID(), updatedAt: t, schemaVersion: 1, payload: Data("{}".utf8), deleted: false)])
        try database.importBackup(SystemJSON.encoder().encode(other), app: .liftTrack)
        try database.delete(Lift.self, ids: try database.all(Lift.self).map(\.id), now: t)
        try database.eraseAll()
        #expect(try backup(database).records.isEmpty)
        #expect(try database.all(Lift.self).isEmpty)
        #expect(try database.deletedIDs(Lift.self).isEmpty)
    }

    @Test func aBackupFromAnotherAppIsRefused() throws {
        let database = try RecordDatabase.inMemory()
        let macro = try SystemJSON.encoder().encode(BackupFile(app: .macroTrack, created: t, records: []))
        #expect(throws: SystemStoreError.backupFromOtherApp(.macroTrack)) { try database.importBackup(macro, app: .liftTrack) }
        #expect(throws: SystemStoreError.notABackup) { try database.importBackup(Data("nope".utf8), app: .liftTrack) }
    }

    @Test func aBackupRoundTripsAndEmptyPayloadsSurvive() throws {
        let database = try RecordDatabase.inMemory()
        let a = lift("a", at: t)
        let b = lift("b", at: ms(t, 1))
        try database.save([a, b])
        try database.delete(Lift.self, ids: [b.id], now: ms(t, 50))
        let data = try database.exportBackup(app: .liftTrack, created: t)
        let copy = try RecordDatabase.inMemory()
        let summary = try copy.importBackup(data, app: .liftTrack)
        #expect(summary == BackupSummary(records: 1, kinds: ["lift": 1], sharedFiles: 0))
        #expect(try backup(copy).records.map(\.uuid) == backup(database).records.map(\.uuid))
        #expect(try copy.all(Lift.self) == [a])
        #expect(try copy.deletedIDs(Lift.self) == [b.id])
    }
}
