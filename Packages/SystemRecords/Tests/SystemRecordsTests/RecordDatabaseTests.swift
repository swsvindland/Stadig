import Foundation
import SystemCore
import Testing

@testable import SQLiteStore
@testable import SystemRecords

/// RecordDatabase's rules, on an in-memory database and on files.
@Suite("RecordDatabase")
struct RecordDatabaseTests {
    /// What every call says once the connection is closed for good.
    private let closed = SystemStoreError.database(code: 21, message: "the database is closed")

    private func lift(_ name: String, at date: Date, id: UUID = UUID()) -> Lift { Lift(id: id, name: name, updatedAt: date) }

    /// SQLite's own word for a file that isn't there.
    private let gone = SystemStoreError.database(code: 14, message: "unable to open database file")

    /// A save that fails, and then the rollback of it.
    private func failToRollBack(_ database: RecordDatabase, with batch: [Lift] = [Lift(name: "lost", updatedAt: ms(t, 1))]) {
        database.nextCommitFailure = .database(code: 13, message: "full")
        database.nextRollbackFailure = .database(code: 10, message: "disk I/O error")
        #expect(throws: SystemStoreError.database(code: 13, message: "full"), "the first error, not the rollback's") { try database.save(batch) }
    }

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

    /// Records of two kinds, deleted together and put back together, each stamped as one alone is.
    @Test func severalKindsGoAndComeBackTogether() throws {
        let database = try RecordDatabase.inMemory()
        let (one, two, left) = (lift("one", at: t), lift("two", at: ms(t, 1000)), lift("left", at: t))
        let day = ScoreDayRecord(day: Day(year: 2026, month: 11, day: 2), scores: [.strength: 62], updatedAt: t)
        try database.save([one, two, left])
        try database.save([day])
        let rows =
            try [one.id, two.id].map { try #require(try database.row(kind: Lift.kind, id: $0)) }
            + [try #require(try database.row(kind: ScoreDayRecord.kind, id: day.id))]
        let batch: [(type: any StoredRecord.Type, ids: Set<UUID>)] = [(Lift.self, [one.id, two.id, UUID()]), (ScoreDayRecord.self, [day.id])]

        // The day's scores, the last of them, can't be written.
        let stop = "CREATE TRIGGER stop BEFORE UPDATE ON record WHEN NEW.kind = '\(ScoreDayRecord.kind)' BEGIN SELECT RAISE(ABORT, 'no'); END"
        try database.connection.exec(stop)
        #expect(throws: SystemStoreError.self) { try database.delete(batch, now: ms(t, 100)) }
        #expect(try database.ids(Lift.self).count == 3 && database.ids(ScoreDayRecord.self).count == 1, "none of them")
        try database.connection.exec("DROP TRIGGER stop")
        try database.delete(batch, now: ms(t, 100))
        #expect(try database.ids(Lift.self) == [left.id] && database.ids(ScoreDayRecord.self).isEmpty)
        #expect(try rows.map { try database.row(kind: $0.kind, id: $0.uuid)?.updatedAt } == [ms(t, 100), ms(t, 1001), ms(t, 100)])

        try database.connection.exec(stop)
        #expect(throws: SystemStoreError.self) { try database.putBack(rows, now: ms(t, 200)) }
        #expect(try database.ids(Lift.self) == [left.id], "none of them")
        try database.connection.exec("DROP TRIGGER stop")
        #expect(try database.putBack(rows, now: ms(t, 200)))
        #expect(try database.ids(Lift.self).count == 3 && database.ids(ScoreDayRecord.self) == [day.id])
        #expect(try !database.putBack(rows, now: ms(t, 300)), "there already")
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
        try withTemporaryFile { url in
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
    }

    /// A disk that fills up, as SQLite sees it: the file may have no more pages than it has. SQLite rolls the whole
    /// transaction back itself then, and there's nothing left for a `ROLLBACK` to do but fail.
    @Test func aRollbackSQLiteDidItselfIsNoError() throws {
        func check(_ database: RecordDatabase) throws {
            let kept = lift("kept", at: t)
            try database.save([kept])
            let pages = try #require(try database.connection.queryInt("PRAGMA page_count"))
            try database.connection.exec("PRAGMA max_page_count = \(pages)")
            // Would stand in for a ROLLBACK that failed. Nothing asks for one, so it's still waiting afterwards.
            let unasked = SystemStoreError.database(code: 1, message: "cannot rollback - no transaction is active")
            database.nextRollbackFailure = unasked
            #expect(throws: SystemStoreError.database(code: 13, message: "database or disk is full")) {
                try database.save([lift("small", at: ms(t, 1)), lift(String(repeating: "x", count: 100_000), at: ms(t, 2))])
            }
            #expect(database.nextRollbackFailure == unasked)
            database.nextRollbackFailure = nil
            #expect(try database.all(Lift.self) == [kept], "none of the batch, the small one included")
            #expect(try database.connection.queryInt("PRAGMA max_page_count") == pages, "the same connection, not one opened again")
            try database.connection.exec("PRAGMA max_page_count = 1000000")
            let after = lift("after", at: ms(t, 3))
            try database.save([after])
            #expect(try database.all(Lift.self) == [after, kept])
        }
        try check(.inMemory())
        try withTemporaryFile { try check(RecordDatabase(url: $0)) }
    }

    @Test func aFailedRollbackOpensTheFileAgain() throws {
        try withTemporaryFile { url in
            let database = try RecordDatabase(url: url)
            let kept = lift("kept", at: t)
            try database.save([kept])
            failToRollBack(database, with: [lift("lost", at: ms(t, 1)), Lift(id: kept.id, name: "lost too", updatedAt: ms(t, 1))])
            #expect(try database.all(Lift.self) == [kept])
            let after = lift("after", at: ms(t, 2))
            try database.save([after])
            #expect(try database.all(Lift.self) == [after, kept])
            #expect(try RecordDatabase(url: url).all(Lift.self) == [after, kept], "in the file, for whoever opens it next")
        }
    }

    /// Opening a file that isn't there makes one. Not here: a new, empty file in place of the person's would look as if
    /// they'd never logged anything.
    @Test func aFileGoneWhenItsOpenedAgainIsNotMadeAnew() throws {
        try withTemporaryFile { real in
            let file = try MovableFile(real)
            let database = try RecordDatabase(url: file.url)
            let kept = lift("kept", at: t)
            try database.save([kept])
            try file.takeAway()
            failToRollBack(database)
            #expect(throws: gone) { try database.all(Lift.self) }
            #expect(throws: gone) { try database.save([lift("next", at: ms(t, 2))]) }
            #expect(try file.inItsPlace().isEmpty)
            #expect(try RecordDatabase(url: real).all(Lift.self) == [kept])
        }
    }

    /// So "Try again" can work without the app being started again.
    @Test func aFileThatIsBackIsOpenedAtTheNextCall() throws {
        try withTemporaryFile { real in
            let file = try MovableFile(real)
            let database = try RecordDatabase(url: file.url)
            let kept = lift("kept", at: t)
            try database.save([kept])
            try file.takeAway()
            failToRollBack(database)
            #expect(throws: gone) { try database.all(Lift.self) }
            try file.putBack()
            #expect(try database.all(Lift.self) == [kept], "without the batch that was lost")
            let after = lift("after", at: ms(t, 2))
            try database.save([after])
            #expect(try database.all(Lift.self) == [after, kept])
            #expect(try RecordDatabase(url: real).all(Lift.self) == [after, kept], "in the file, for whoever opens it next")
        }
    }

    /// Any call may be the first after a rollback that failed.
    @Test func everyCallOpensTheFileAgain() throws {
        let kept = lift("kept", at: t)
        let other = lift("other", at: ms(t, 2))
        let file: Data
        let otherRow: RecordVersion
        do {
            let database = try RecordDatabase.inMemory()
            try database.save([other])
            file = try database.exportBackup(app: .liftTrack, created: t)
            otherRow = try #require(try database.row(kind: Lift.kind, id: other.id))
        }
        let calls: [(name: String, call: (RecordDatabase) throws -> Bool)] = [
            ("all", { try $0.all(Lift.self) == [kept] }),
            ("deletedIDs", { try $0.deletedIDs(Lift.self).isEmpty }),
            ("ids", { try $0.ids(Lift.self) == [kept.id] }),
            ("get", { try $0.get(Lift.self, id: kept.id) == kept }),
            ("stamp", { try $0.stamp(of: Lift.self, id: kept.id) == t }),
            ("row", { try $0.row(kind: Lift.kind, id: kept.id)?.updatedAt == t }),
            ("exportBackup", { try backup($0).records.map(\.uuid) == [kept.id] }),
            ("exportBackup to a file", { try backupFile($0).receipt.records == 1 }),
            ("save", { try $0.save([other]) == [other.id: .written] }),
            ("insert", { try $0.insert([other]).stored == [other] }),
            (
                "delete",
                { database in
                    try database.delete(Lift.self, ids: [kept.id], now: ms(t, 2))
                    return try database.deletedIDs(Lift.self) == [kept.id]
                }
            ),
            ("putBack", { try $0.putBack(otherRow, now: ms(t, 3)) }),
            ("importBackup", { try $0.importBackup(file, app: .liftTrack).records == 1 }),
            (
                "eraseAll",
                { database in
                    try database.eraseAll()
                    return try database.all(Lift.self).isEmpty
                }
            ),
        ]
        for (name, call) in calls {
            try withTemporaryFile { url in
                let database = try RecordDatabase(url: url)
                try database.save([kept])
                failToRollBack(database)
                #expect(try call(database), "\(name)")
            }
        }
    }

    /// A file in its place that isn't the person's, or that has lost its table or its version, is as good as gone. Given a
    /// table, as an empty file is when the app starts, it too would look as if they'd never logged anything.
    @Test func aFileWithoutItsRecordsIsNotGivenATableWhenOpenedAgain() throws {
        func made(at url: URL, then sql: String) throws {
            do { _ = try RecordDatabase(url: url) }
            let connection = try SQLiteConnection(path: url.path(percentEncoded: false))
            defer { connection.close() }
            try connection.exec(sql)
        }
        let strangers: [(name: String, put: (URL) throws -> Void)] = [
            ("empty", { try Data().write(to: $0) }),
            ("without the table", { try made(at: $0, then: "DROP TABLE record") }),
            ("without the version", { try made(at: $0, then: "PRAGMA user_version = 0") }),
        ]
        for (name, put) in strangers {
            try withTemporaryFile { real in
                let file = try MovableFile(real)
                let database = try RecordDatabase(url: file.url)
                let kept = lift("kept", at: t)
                try database.save([kept])
                try file.takeAway()
                failToRollBack(database)
                try put(file.url)
                let before = try file.inItsPlace()
                let refused = SystemStoreError.database(code: 1, message: "the file has no record table, or no version")
                #expect(throws: refused, "\(name)") { try database.all(Lift.self) }
                #expect(throws: refused, "\(name)") { try database.save([lift("next", at: ms(t, 2))]) }
                #expect(try file.inItsPlace() == before, "\(name)")
                try file.putBack()
                #expect(try database.all(Lift.self) == [kept], "\(name)")
            }
        }
    }

    /// The same with commits still in the `-wal`, as a killed app leaves them: a connection that can write would fold them into
    /// the file as it closed, though it refused it.
    @Test func aFileWithoutItsRecordsKeepsItsWALWhenRefused() throws {
        for (name, sql) in [("without the table", "DROP TABLE record"), ("without the version", "PRAGMA user_version = 0")] {
            try withTemporaryFile { real in
                let file = try MovableFile(real)
                let database = try RecordDatabase(url: file.url)
                try database.save([lift("kept", at: t)])
                try file.takeAway()
                failToRollBack(database)
                let writer = try SQLiteConnection(path: real.path(percentEncoded: false))
                defer { writer.close() }
                try writer.exec(sql)
                let wal = try copyAsKilled(real, to: file.url)
                #expect(try !Data(contentsOf: wal).isEmpty, "\(name)")
                let before = try file.inItsPlace()
                let refused = SystemStoreError.database(code: 1, message: "the file has no record table, or no version")
                #expect(throws: refused, "\(name)") { try database.all(Lift.self) }
                #expect(throws: refused, "\(name)") { try database.save([lift("next", at: ms(t, 2))]) }
                #expect(try file.inItsPlace() == before, "\(name)")
            }
        }
    }

    /// As at the first opening: refused, and its `-wal` not checkpointed by the look that says so.
    @Test func aNewerFileInItsPlaceIsRefusedAndUntouched() throws {
        try withTemporaryFile { real in
            let file = try MovableFile(real)
            let database = try RecordDatabase(url: file.url)
            try database.save([lift("kept", at: t)])
            try file.takeAway()
            failToRollBack(database)
            let writer = try SQLiteConnection(path: real.path(percentEncoded: false))
            defer { writer.close() }
            try writer.exec("PRAGMA journal_mode = WAL")
            try writer.exec("PRAGMA user_version = 2")
            let wal = try copyAsKilled(real, to: file.url)
            #expect(try !Data(contentsOf: wal).isEmpty)
            let before = try file.inItsPlace()
            #expect(throws: SystemStoreError.newerDatabase(stored: 2, known: 1)) { try database.all(Lift.self) }
            #expect(throws: SystemStoreError.newerDatabase(stored: 2, known: 1)) { try database.save([lift("next", at: ms(t, 2))]) }
            #expect(try file.inItsPlace() == before)
        }
    }

    @Test func aFailedRollbackInMemoryRefusesTheNextCall() throws {
        let database = try RecordDatabase.inMemory()
        try database.save([lift("kept", at: t)])
        failToRollBack(database)
        #expect(throws: closed) { try database.all(Lift.self) }
        #expect(throws: closed) { try database.save([lift("next", at: ms(t, 2))]) }
        #expect(throws: closed) { try database.exportBackup(app: .liftTrack, created: t) }
    }

    @Test func openingAgainWritesNothing() throws {
        try withTemporaryFile { url in
            let kept = lift("kept", at: t)
            do { try RecordDatabase(url: url).save([kept]) }
            let path = url.path(percentEncoded: false)
            // A date of its own, so a write in the same moment as the first shows too.
            try FileManager.default.setAttributes([.modificationDate: t], ofItemAtPath: path)
            let before = try Data(contentsOf: url)
            do { #expect(try RecordDatabase(url: url).all(Lift.self) == [kept]) }
            #expect(try Data(contentsOf: url) == before)
            #expect(try FileManager.default.attributesOfItem(atPath: path)[.modificationDate] as? Date == t)
        }
    }

    /// Android ends an app by killing it, so this is how a file is mostly found: its newest commits still in the `-wal`.
    @Test func openingAfterAKillWritesNothing() throws {
        try withTemporaryFile { url in
            let running = try RecordDatabase(url: url)
            let kept = lift("kept", at: t)
            try running.save([kept])
            let killed = url.deletingLastPathComponent().appending(path: "killed/records.sqlite")
            let wal = try copyAsKilled(url, to: killed)
            let (fileBefore, walBefore) = (try Data(contentsOf: killed), try Data(contentsOf: wal))
            #expect(!walBefore.isEmpty)
            let database = try RecordDatabase(url: killed)
            #expect(try database.all(Lift.self) == [kept])
            // While it's open: closing it is what moves the `-wal` into the file.
            #expect(try Data(contentsOf: killed) == fileBefore)
            #expect(try Data(contentsOf: wal) == walBefore)
        }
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

    /// A statement kept for many rows starts anew for each: nothing of the last one's is bound any more, and one that fails doesn't
    /// stop the next. While it's prepared a transaction can end.
    @Test func aStatementRunsForOneRowAfterAnother() throws {
        let database = try RecordDatabase.inMemory()
        let connection = database.connection
        try connection.exec("CREATE TABLE one (a TEXT NOT NULL, b INTEGER); BEGIN")
        try connection.prepared("INSERT INTO one (a, b) VALUES (?1, ?2)") { insert throws(SystemStoreError) in
            try insert.query([.text("first"), .integer(1)]) { _ in }
            #expect(throws: SystemStoreError.self) { try insert.query([]) { _ in } }
            try insert.query([.text("second")]) { _ in }
            try connection.exec("COMMIT")
        }
        var rows: [String] = []
        try connection.prepared("SELECT a, b FROM one WHERE a = ?1") { select throws(SystemStoreError) in
            for name in ["second", "none", "first"] {
                try select.query([.text(name)]) { row in rows.append("\(row.text(0)) \(row.int(1))") }
            }
            // One that stops at its first row lets go of the others.
            #expect(throws: SystemStoreError.notABackup) {
                try select.query([.text("first")]) { _ throws(SystemStoreError) in throw .notABackup }
            }
            try connection.exec("DROP TABLE one")
        }
        #expect(rows == ["second 0", "first 1"])
    }

    // MARK: A backup straight to a file

    /// The file `exportBackup(app:created:to:)` writes, and its receipt.
    private func backupFile(_ database: RecordDatabase, created: Date = t) throws -> (data: Data, receipt: BackupReceipt) {
        try withTemporaryFolder { folder in
            let url = folder.appending(path: "lift.liftbackup")
            let receipt = try database.exportBackup(app: .liftTrack, created: created, to: url)
            return (try Data(contentsOf: url), receipt)
        }
    }

    /// A row put in as it is, whatever a save would have made of it.
    private func addRow(_ kind: String, id: String, at date: Date, payload: String, deleted: Bool = false, to database: RecordDatabase) throws {
        try database.connection.run(
            "INSERT INTO record (kind, uuid, updatedAt, schemaVersion, payload, tombstone) VALUES (?1, ?2, ?3, 1, ?4, ?5)",
            [.text(kind), .text(id), .integer(date.wholeMilliseconds), .blob(Data(payload.utf8)), .integer(deleted ? 1 : 0)])
    }

    /// Written a record at a time, it's still the very file `JSONEncoder` makes of the whole: this is what holds the layout to
    /// the encoder's, on the Mac and on a phone.
    @Test func aBackupFileIsTheEncodersBytes() throws {
        let contents: [(name: String, fill: (RecordDatabase) throws -> Void)] = [
            ("empty", { _ in }),
            ("one record", { try $0.save([lift("a", at: t)]) }),
            (
                "many, of several kinds, some saved in the same millisecond",
                { database in
                    try database.save((0..<120).map { lift("lift \($0)", at: ms(t, Int64($0 * 7 % 40))) })
                    try database.save((0..<30).map { Weight(kilos: Double($0) + 0.1, updatedAt: ms(t, Int64($0 % 5))) })
                }
            ),
            (
                "a deletion",
                { database in
                    let gone = lift("gone", at: t)
                    try database.save([gone, lift("kept", at: t)])
                    try database.delete(Lift.self, ids: [gone.id], now: ms(t, 9))
                }
            ),
            (
                "payloads that aren't an object or an array, which go in as base64",
                { database in
                    for (n, payload) in ["not json", "12", #""text""#, "", "\u{0}\u{1}"].enumerated() {
                        try addRow("odd", id: UUID().uuidString, at: ms(t, Int64(n)), payload: payload, to: database)
                    }
                }
            ),
            (
                "text that isn't plain, and text that looks like the file's own",
                { database in
                    try database.save([
                        Lift(name: #"Bjørn sa "Ø" 💪 a/b \ c"#, notes: "line\nline\r\n\ttab \u{2028} \u{7f}", updatedAt: t),
                        Lift(name: #""records" : ["#, notes: "],\n  \"shared\" : {", updatedAt: ms(t, 1)),
                    ])
                }
            ),
            (
                "empty arrays and objects, which the encoder leaves a blank line in",
                {
                    try addRow(
                        "nested", id: UUID().uuidString, at: t, payload: #"{"a":[],"b":{},"c":[[],{"d":[1,2.5,-0.1,1e30,null,true]}],"e":""}"#, to: $0
                    )
                }
            ),
            (
                "ids as another writer might have stored them, and one that is none",
                { database in
                    try addRow("lift", id: "0a0b0c0d-0000-0000-0000-00000000000a", at: t, payload: #"{"n":1}"#, to: database)
                    try addRow("lift", id: "no id", at: t, payload: "{}", to: database)
                }
            ),
        ]
        for (name, fill) in contents {
            let database = try RecordDatabase.inMemory()
            try fill(database)
            for created in [t, Date(timeIntervalSince1970: 1_792_429_200.1239)] {
                let whole = try database.exportBackup(app: .liftTrack, created: created)
                let (data, receipt) = try backupFile(database, created: created)
                #expect(data == whole, "\(name)")
                #expect(receipt.bytes == whole.count, "\(name)")
            }
        }
    }

    // MARK: The files the apps share, in a backup

    /// None of the files the apps know, which have to be readable to be restored (`aSharedFileThatCantBeReadStaysInTheBackup`).
    private static let path = "core/other.json"

    /// A shared file as an app writes one, at `date`.
    private func sharedFile(_ word: String, at date: Date) -> Data {
        Data(#"{"payload":{"word":"\#(word)"},"schemaVersion":1,"writtenAt":\#(date.wholeMilliseconds),"writtenBy":"macroTrack"}"#.utf8)
    }

    /// Two folders of shared files, gone afterwards.
    private func withFolders(_ body: (_ here: SharedFiles, _ there: SharedFiles) throws -> Void) throws {
        let (here, there) = (temporarySharedFiles(), temporarySharedFiles())
        defer { for files in [here, there] { try? FileManager.default.removeItem(at: files.directory) } }
        try body(here, there)
    }

    @Test func theSharedFilesAreInTheBackup() throws {
        try withFolders { here, there in
            let database = try RecordDatabase.inMemory()
            try database.save([lift("a", at: t)])
            let before = try BackupFile(data: database.exportBackup(app: .liftTrack, created: t, shared: here))
            #expect(before.shared.isEmpty, "a folder that isn't made")
            let files = [Self.path: sharedFile("mine", at: t), "apps/macro.json": sharedFile("theirs", at: t)]
            try here.merge(files)
            let backup = try database.exportBackup(app: .liftTrack, created: t, shared: here)
            #expect(try BackupFile(data: backup).shared == files)
            #expect(try BackupFile(data: database.exportBackup(app: .liftTrack, created: t)).shared.isEmpty)

            let phone = try RecordDatabase.inMemory()
            #expect(try phone.importBackup(backup, app: .liftTrack, shared: there) == BackupSummary(records: 1, kinds: ["lift": 1], sharedFiles: 2))
            #expect(there.allFiles() == files)
            #expect(try phone.importBackup(backup, app: .liftTrack, shared: there) == BackupSummary(), "and once more changes nothing")
            // Without a folder they're read past.
            #expect(try RecordDatabase.inMemory().importBackup(backup, app: .liftTrack).sharedFiles == 0)
        }
    }

    /// `aBackupFileIsTheEncodersBytes`, with shared files: some that look like the file's own parts, and one that isn't JSON.
    @Test func writtenToAFileItsTheSameBytes() throws {
        try withFolders { here, _ in
            try here.merge([
                "core/profile.json": sharedFile(#"records\" : ["#, at: t), "core/life-modes.json": Data(#"{"payload":[],"b":{}}"#.utf8),
                "apps/odd.json": Data("not json".utf8), "apps/lift/scores.json": Data(),
            ])
            for count in [0, 1, 30] {
                let database = try RecordDatabase.inMemory()
                try database.save((0..<count).map { lift("lift \($0)", at: ms(t, Int64($0))) })
                try withTemporaryFolder { folder in
                    let url = folder.appending(path: "lift.liftbackup")
                    let receipt = try database.exportBackup(app: .liftTrack, created: t, to: url, shared: here)
                    let whole = try database.exportBackup(app: .liftTrack, created: t, shared: here)
                    #expect(try Data(contentsOf: url) == whole, "\(count) records")
                    #expect(receipt.bytes == whole.count && receipt.records == count, "\(count) records")
                }
            }
        }
    }

    /// The app that restores it makes some of them again itself, and has none of those until then. A path no app writes is no backup's all the same.
    @Test func aSharedFileCanBeLeftInTheBackup() throws {
        try withFolders { here, there in
            let database = try RecordDatabase.inMemory()
            let files = [Self.path: sharedFile("mine", at: t), "apps/macro.json": sharedFile("theirs", at: t)]
            try here.merge(files)
            let backup = try database.exportBackup(app: .liftTrack, created: t, shared: here)
            let summary = try database.importBackup(backup, app: .liftTrack, shared: there, leavingOut: [Self.path])
            #expect(summary.sharedFiles == 1 && there.allFiles() == files.filter { $0.key != Self.path })
            var bad = try BackupFile(data: backup)
            bad.shared["../out.json"] = sharedFile("out", at: t)
            #expect(throws: SystemStoreError.invalidPath("../out.json")) {
                try database.importBackup(SystemJSON.encoder().encode(bad), app: .liftTrack, shared: there, leavingOut: ["../out.json"])
            }
        }
    }

    /// The later copy of each stays, the store's records going by their own dates.
    @Test func anOlderSharedFileInABackupStays() throws {
        try withFolders { here, there in
            let database = try RecordDatabase.inMemory()
            try here.merge([Self.path: sharedFile("older", at: t), "apps/macro.json": sharedFile("newer", at: ms(t, 2))])
            let backup = try database.exportBackup(app: .liftTrack, created: t, shared: here)
            let mine = [Self.path: sharedFile("mine", at: ms(t, 1)), "apps/macro.json": sharedFile("mine", at: ms(t, 1))]
            try there.merge(mine)
            #expect(try database.importBackup(backup, app: .liftTrack, shared: there).sharedFiles == 1)
            #expect(there.allFiles() == [Self.path: mine[Self.path], "apps/macro.json": sharedFile("newer", at: ms(t, 2))])
        }
    }

    /// Damaged, or from a newer app: it takes no good one's place, and isn't put where there was none. It's no failure, and the rest goes in.
    @Test func aSharedFileThatCantBeReadStaysInTheBackup() throws {
        let path = SharedKey.profile.path
        let later = ms(t, 60_000).wholeMilliseconds
        let profile = SharedProfile(heightCm: 180, createdBy: .liftTrack, createdAt: t, updatedAt: t)
        let good = try SystemJSON.encoder().encode(
            SharedEnvelope(schemaVersion: SharedProfile.schemaVersion, writtenBy: .liftTrack, writtenAt: t, payload: profile))
        let files = [
            ("not JSON", "nope"), ("no envelope", #"{"payload":{}}"#),
            ("a damaged payload", #"{"payload":{"word":"new"},"schemaVersion":1,"writtenAt":\#(later),"writtenBy":"macroTrack"}"#),
            ("a newer schema", #"{"payload":{"word":"new"},"schemaVersion":99,"writtenAt":\#(later),"writtenBy":"macroTrack"}"#),
        ]
        for (what, file) in files {
            for here in [good, nil] {
                try withFolders { _, there in
                    if let here { try there.merge([path: here]) }
                    let database = try RecordDatabase.inMemory()
                    var backup = try backup(database)
                    // One the apps don't know is anybody's.
                    let odd = ["apps/odd.json": Data("nope".utf8)]
                    backup.shared = odd.merging([path: Data(file.utf8)]) { $1 }
                    let summary = try database.importBackup(SystemJSON.encoder().encode(backup), app: .liftTrack, shared: there)
                    #expect(summary == BackupSummary(sharedFiles: 1), "\(what), one here: \(here != nil)")
                    #expect(there.allFiles() == odd.merging(here.map { [path: $0] } ?? [:]) { $1 }, "\(what), one here: \(here != nil)")
                }
            }
        }
    }

    @Test(arguments: ["../core/profile.json", "/core/profile.json", "core/../../x", "", "core"])
    func aBadPathRestoresNothing(_ path: String) throws {
        try withFolders { _, there in
            let other = try RecordDatabase.inMemory()
            try other.save([lift("a", at: t)])
            var file = try backup(other)
            file.shared = [Self.path: sharedFile("mine", at: t), path: sharedFile("theirs", at: t)]
            let database = try RecordDatabase.inMemory()
            #expect(throws: SystemStoreError.invalidPath(path)) {
                try database.importBackup(SystemJSON.encoder().encode(file), app: .liftTrack, shared: there)
            }
            #expect(try database.all(Lift.self).isEmpty && there.allFiles().isEmpty)
        }
    }

    @Test func filesThatFailLeaveTheRecordsIn() throws {
        try withFolders { here, there in
            let database = try RecordDatabase.inMemory()
            try database.save([lift("a", at: t)])
            try here.merge([
                "apps/macro.json": sharedFile("theirs", at: t), Self.path: sharedFile("mine", at: t), "core/then.json": sharedFile("next", at: t),
            ])
            let backup = try database.exportBackup(app: .liftTrack, created: t, shared: here)
            // A folder has the second one's name. The third goes in all the same.
            let taken = there.directory.appending(path: Self.path)
            try FileManager.default.createDirectory(at: taken, withIntermediateDirectories: true)

            let phone = try RecordDatabase.inMemory()
            let error = #expect(throws: SystemStoreError.self) { try phone.importBackup(backup, app: .liftTrack, shared: there) }
            guard case .sharedFilesNotRestored(let summary, let reason) = error else {
                Issue.record("It was \(String(describing: error))")
                return
            }
            #expect(summary == BackupSummary(records: 1, kinds: ["lift": 1], sharedFiles: 2))
            #expect(!reason.contains("other") && !reason.contains(there.directory.lastPathComponent))
            #expect(try phone.all(Lift.self).map(\.name) == ["a"])

            try FileManager.default.removeItem(at: taken)
            #expect(
                try phone.importBackup(backup, app: .liftTrack, shared: there) == BackupSummary(sharedFiles: 1), "the same file again finishes it")
            #expect(there.allFiles() == here.allFiles())
        }
    }

    @Test func theReceiptCountsLiveRecords() throws {
        let database = try RecordDatabase.inMemory()
        #expect(try backupFile(database).receipt.records == 0)
        let gone = lift("gone", at: t)
        try database.save([gone, lift("a", at: t), lift("b", at: t)])
        try database.save([Weight(kilos: 80, updatedAt: t)])
        try database.delete(Lift.self, ids: [gone.id], now: ms(t, 1))
        // What this app can't read is in the backup all the same, so it counts.
        try addNewer("plates", id: UUID(), at: t, schema: 9, to: database)
        let (data, receipt) = try backupFile(database)
        #expect(receipt == BackupReceipt(bytes: data.count, records: 4, kinds: ["lift": 2, "weight": 1, "plates": 1]))
        let restored = try RecordDatabase.inMemory().importBackup(data, app: .liftTrack)
        #expect(restored.kinds == receipt.kinds, "as many as a restore says it brought back")
    }

    /// Whatever stops it, the backup that was there is still there whole, with nothing beside it.
    @Test func aFailedWriteLeavesTheOldFile() throws {
        let full = SystemStoreError.database(code: 13, message: "full")
        let database = try RecordDatabase.inMemory()
        try database.save((0..<5).map { lift("lift \($0)", at: ms(t, Int64($0))) })
        func names(in folder: URL) throws -> [String] { try FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false)) }

        try withTemporaryFolder { folder in
            let url = folder.appending(path: "lift.liftbackup")
            let old = Data("the last backup".utf8)
            try old.write(to: url)

            for stop in 0..<5 {
                database.beforeBackupRecord = { written throws(SystemStoreError) in if written == stop { throw full } }
                #expect(throws: full) { try database.exportBackup(app: .liftTrack, created: t, to: url) }
                #expect(try Data(contentsOf: url) == old, "stopped before record \(stop)")
                #expect(try names(in: folder) == ["lift.liftbackup"], "stopped before record \(stop)")
            }

            // Longer than what was written to it: something else wrote there too.
            database.beforeBackupRecord = { written throws(SystemStoreError) in
                guard written == 4 else { return }
                do {
                    let partial = try #require(names(in: folder).first { $0.hasSuffix(".partial") })
                    let file = try FileHandle(forWritingTo: folder.appending(path: partial))
                    try file.truncate(atOffset: 1_000_000)
                    try file.close()
                } catch {
                    Issue.record(error)
                }
            }
            #expect(throws: SystemStoreError.self) { try database.exportBackup(app: .liftTrack, created: t, to: url) }
            #expect(try Data(contentsOf: url) == old)
            #expect(try names(in: folder) == ["lift.liftbackup"])
            database.beforeBackupRecord = nil

            // A folder in the file's place, which a file can't take.
            let taken = folder.appending(path: "taken")
            try FileManager.default.createDirectory(at: taken, withIntermediateDirectories: false)
            #expect(throws: SystemStoreError.self) { try database.exportBackup(app: .liftTrack, created: t, to: taken) }
            #expect(try names(in: folder).sorted() == ["lift.liftbackup", "taken"])

            // Folders it can't write in: one that isn't there, and one that's read-only.
            #expect(throws: SystemStoreError.database(code: 14, message: "Couldn't write the backup: No such file or directory")) {
                try database.exportBackup(app: .liftTrack, created: t, to: folder.appending(path: "none/lift.liftbackup"))
            }
            let path = folder.path(percentEncoded: false)
            try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: path)
            defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: path) }
            #expect(throws: SystemStoreError.self) { try database.exportBackup(app: .liftTrack, created: t, to: url) }
            #expect(try Data(contentsOf: url) == old)
        }
    }

    /// A phone without room says so the way SQLite does, so whoever shows the error needn't know which of the two ran out.
    @Test func aFullDiskHasSQLitesCode() {
        // ENOSPC and EIO, by number: they're the same on a phone and a Mac, and a test here has no C library by name on Android.
        let (full, broken): (Int32, Int32) = (28, 5)
        #expect(ReplacementFile.failure(code: 10, full) == .database(code: 13, message: "Couldn't write the backup: No space left on device"))
        #expect(ReplacementFile.failure(code: 10, broken) != ReplacementFile.failure(code: 13, broken))
    }

    /// A backup stopped by the app being killed leaves its unfinished file: the next one of that name takes it away, and nothing
    /// that only looks like one.
    @Test func whatAKilledBackupLeftIsTakenAway() throws {
        let database = try RecordDatabase.inMemory()
        try database.save([lift("a", at: t)])
        try withTemporaryFolder { folder in
            let url = folder.appending(path: "lift.liftbackup")
            let others = [
                "lift.liftbackup.copy.partial", "lift.liftbackup.\(UUID())", "lift.liftbackup.\(UUID()).partial.txt",
                "macro.liftbackup.\(UUID()).partial",
            ]
            for name in others + (0..<3).map({ _ in "lift.liftbackup.\(UUID()).partial" }) {
                try Data(repeating: 0x20, count: 100_000).write(to: folder.appending(path: name))
            }
            try database.exportBackup(app: .liftTrack, created: t, to: url)
            #expect(try Data(contentsOf: url) == database.exportBackup(app: .liftTrack, created: t))
            #expect(try Set(FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false))) == Set(others + ["lift.liftbackup"]))
        }
    }

    /// A second backup to the same place begins at any point of the first and ends before it or after. Each is whole when it says
    /// so, the last to end is the one that's there, and neither takes the other's unfinished file for one a killed app left.
    @Test func twoBackupsToOnePlaceAtOnceAreBothWhole() throws {
        let database = try RecordDatabase.inMemory()
        try database.save((0..<4).map { lift("lift \($0)", at: ms(t, Int64($0))) })
        let first = try database.exportBackup(app: .liftTrack, created: t)
        let second = Data(repeating: 0x20, count: first.count * 2)
        for moment in 0..<4 {
            for endsFirst in [false, true] {
                try withTemporaryFolder { folder in
                    let url = folder.appending(path: "lift.liftbackup")
                    var other: ReplacementFile?
                    database.beforeBackupRecord = { written throws(SystemStoreError) in
                        guard written == moment else { return }
                        other = try ReplacementFile(for: url)
                        try other?.write(second.prefix(100))
                        if endsFirst {
                            try other?.write(second.dropFirst(100))
                            try other?.finish()
                        }
                    }
                    let receipt = try database.exportBackup(app: .liftTrack, created: t, to: url)
                    #expect(receipt.bytes == first.count)
                    #expect(try Data(contentsOf: url) == first, "the second began with \(moment) written")
                    if !endsFirst {
                        try other?.write(second.dropFirst(100))
                        try other?.finish()
                        #expect(try Data(contentsOf: url) == second)
                    }
                    #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false)) == ["lift.liftbackup"])
                }
            }
        }
        database.beforeBackupRecord = nil
    }

    /// The records are listed first and read one by one after, so without one transaction around both, a save in between would
    /// be half in the backup: just after the list, or once some are written.
    @Test func aSaveInTheMiddleIsNotInTheBackup() throws {
        for moment in [0, 1, 3] {
            try withTemporaryFile { url in
                let database = try RecordDatabase(url: url)
                let lifts = (0..<4).map { lift("lift \($0)", at: ms(t, Int64($0))) }
                try database.save(lifts)
                let before = try database.exportBackup(app: .liftTrack, created: t)
                let other = try RecordDatabase(url: url)
                var edited = lifts[2]
                edited.name = "edited"
                edited.updatedAt = ms(t, 100)
                let added = lift("added", at: ms(t, 101))
                var saves = 0
                database.beforeBackupRecord = { written throws(SystemStoreError) in
                    guard written == moment else { return }
                    saves += 1
                    try other.save([edited, added])
                    try other.delete(Lift.self, ids: [lifts[3].id], now: ms(t, 102))
                }
                #expect(try backupFile(database).data == before, "saved with \(moment) written")
                #expect(saves == 1)
                // The read is over with the call: the next one sees what was saved meanwhile.
                #expect(try database.all(Lift.self) == [added, edited, lifts[1], lifts[0]])
                database.beforeBackupRecord = nil
                #expect(try backupFile(database).data == other.exportBackup(app: .liftTrack, created: t))
            }
        }
    }

    /// A read left open would hold every later save back, and show the records as they were when it began.
    @Test func aBackupsReadEndsWithTheCall() throws {
        let broken = SystemStoreError.database(code: 10, message: "disk I/O error")
        try withTemporaryFile { url in
            let database = try RecordDatabase(url: url)
            let kept = lift("kept", at: t)
            try database.save([kept])

            _ = try backupFile(database)
            #expect(!database.connection.isInTransaction, "after a backup")

            database.beforeBackupRecord = { _ throws(SystemStoreError) in throw broken }
            #expect(throws: broken) { try backupFile(database) }
            #expect(!database.connection.isInTransaction, "after one that failed")
            #expect(database.connection.isOpen)

            #expect(throws: SystemStoreError.self) {
                try database.exportBackup(app: .liftTrack, created: t, to: url.appending(path: "in/a/file"))
            }
            #expect(!database.connection.isInTransaction, "after one whose file couldn't be made")

            // One that can't be ended closes the connection, as a rollback that fails does, and the next call opens the file again.
            database.nextRollbackFailure = broken
            #expect(throws: broken, "what stopped the backup") { try backupFile(database) }
            #expect(!database.connection.isOpen)
            #expect(try database.all(Lift.self) == [kept])

            database.beforeBackupRecord = nil
            database.nextRollbackFailure = broken
            #expect(try backupFile(database).receipt.records == 1, "the backup itself is whole")
            #expect(!database.connection.isOpen)
            let next = lift("next", at: ms(t, 1))
            #expect(try database.save([next]) == [next.id: .written])
            #expect(try RecordDatabase(url: url).all(Lift.self) == [next, kept])
        }
    }
}
