import BridgeSupport
import Foundation
import LiftEngine
import SystemCore
import SystemRecords
import Testing

@testable import LiftCore
@testable import SQLiteStore

extension LiftCoreSuites {
    /// A record deleted from a list and put back, asked as Kotlin asks, and asked again as it does when an answer is lost. At noon on Wednesday
    /// 2026-12-16 in Oslo, unless a test says otherwise.
    @Suite("Deletes and their Undo")
    struct RecordAnswerTests: SheetSuite {
        typealias Exercises = LiftCoreSuites.ExerciseScreenTests
        typealias Session = LiftCoreSuites.LiveSessionTests

        static let diskFull = SystemStoreError.database(code: 13, message: "disk full")

        @discardableResult
        static func ask(_ app: LiftApp, _ action: String, _ kind: String, _ id: UUID, at millis: Int64 = now) throws -> RecordAnswer {
            let request = RecordRequest(action: action, kind: kind, id: id.uuidString)
            return try decoded(app.recordAnswerJSON(requestJSON: BridgeJSON.string(request), nowMillis: millis, zoneID: Today.oslo))
        }

        /// One of each kind, saved an hour ago.
        static let anHourAgo = date(now - 3_600_000)
        static let climb = ActivityRecord(
            log: ActivityLog(type: .climbing, start: date(now - 86_400_000), minutes: 60, intensity: 7, note: "New shoes"), updatedAt: anHourAgo)
        static let tape = MeasurementRecord(
            BodyMeasurements(day: Today.december(15), weightKg: 80.5, waistCm: 82, note: "Before breakfast"), updatedAt: anHourAgo)
        static let photo = ProgressPhoto(day: Today.december(15), pose: .front, jpeg: Data([0xFF, 0xD8, 0, 0xFF, 0xD9]), updatedAt: anHourAgo)

        static func session() throws -> SessionRecord {
            var session = try HistoryScreenTests.everything()
            session.updatedAt = anHourAgo
            return session
        }

        static func climbed(_ more: [ActivityRecord] = []) throws -> LiftApp { try Today.setUp { try $0.save([climb] + more) } }

        static func stored(_ app: LiftApp) throws -> [ActivityRecord] { try app.database.all(ActivityRecord.self) }

        static func another() -> ActivityRecord {
            ActivityRecord(log: ActivityLog(type: .running, start: date(now - 7_200_000), minutes: 30), updatedAt: anHourAgo)
        }

        // MARK: Each kind

        private static func isBack<Record: StoredRecord & Equatable>(_ record: Record, _ kind: String) throws {
            let app = try Today.setUp { try $0.save([record]) }
            #expect(try ask(app, "delete", kind, record.id).done)
            #expect(try app.database.get(Record.self, id: record.id) == nil)
            #expect(try app.database.deletedIDs(Record.self) == [record.id])

            #expect(try ask(app, "undo", kind, record.id, at: now + 5000).done)
            var back = try #require(try app.database.get(Record.self, id: record.id))
            #expect(back.updatedAt == date(now + 5000))
            back.updatedAt = record.updatedAt
            #expect(back == record)
            // Setup's own weight is another measurement.
            #expect(try app.database.all(Record.self).filter { $0.id == record.id }.count == 1)
        }

        @Test(arguments: ["session", "activity", "measurement", "photo"]) func deleteThenUndoBringsItBack(kind: String) throws {
            switch kind {
            case "session": try Self.isBack(try Self.session(), kind)
            case "activity": try Self.isBack(Self.climb, kind)
            case "measurement": try Self.isBack(Self.tape, kind)
            default: try Self.isBack(Self.photo, kind)
            }
        }

        @Test func whatIsDeletedIsGoneFromTheScreens() throws {
            let session = try Self.session()
            let app = try Self.climbed()
            try app.save([session])
            #expect(try HistoryScreenTests.history(app).months.flatMap(\.rows).count == 2)
            try Self.ask(app, "delete", "session", session.id)
            #expect(try HistoryScreenTests.history(app).months.flatMap(\.rows).map(\.kind) == ["activity"])
            #expect(try !HistoryScreenTests.detail(app, session.id).found)
            try Self.ask(app, "undo", "session", session.id)
            #expect(try HistoryScreenTests.history(app).months.flatMap(\.rows).count == 2)
            #expect(try HistoryScreenTests.detail(app, session.id).found)
        }

        // MARK: Asked again

        @Test func deletingTwiceKeepsTheUndo() throws {
            let app = try Self.climbed()
            try Self.ask(app, "delete", "activity", Self.climb.id)
            let revision = app.revision
            #expect(try Self.ask(app, "delete", "activity", Self.climb.id, at: Self.now + 1000).done)
            #expect(app.revision == revision, "nothing is written for it")
            #expect(try Self.ask(app, "undo", "activity", Self.climb.id, at: Self.now + 2000).done)
            #expect(try Self.stored(app).map(\.log) == [Self.climb.log])
        }

        @Test func undoTwiceKeepsOneRow() throws {
            let app = try Self.climbed()
            try Self.ask(app, "delete", "activity", Self.climb.id)
            try Self.ask(app, "undo", "activity", Self.climb.id, at: Self.now + 1000)
            let (revision, back) = (app.revision, try Self.stored(app))
            #expect(try Self.ask(app, "undo", "activity", Self.climb.id, at: Self.now + 2000).done)
            #expect(app.revision == revision)
            #expect(try Self.stored(app) == back && back.count == 1)
            // Deleted again after that, an Undo is that delete's.
            #expect(try Self.ask(app, "delete", "activity", Self.climb.id, at: Self.now + 3000).done)
            #expect(try Self.stored(app).isEmpty)
            #expect(try Self.ask(app, "undo", "activity", Self.climb.id, at: Self.now + 4000).done)
            #expect(try Self.stored(app).count == 1)
        }

        /// Delete, its answer lost, delete again, Undo, that answer lost too, and Undo again: it's back, once.
        @Test func aDeleteWhoseAnswerWasLostIsDoneAgain() throws {
            let app = try Self.climbed()
            _ = try app.statusJSON(nowMillis: Self.now, zoneID: Today.oslo)
            var lost = true
            app.beforeRead = { lost ? .storage("read failed") : nil }
            let revision = app.revision
            #expect(throws: LiftCoreError.self) { try Self.ask(app, "delete", "activity", Self.climb.id) }
            #expect(app.revision == revision + 1, "it landed")
            lost = false
            let deleted = try Self.ask(app, "delete", "activity", Self.climb.id, at: Self.now + 1000)
            #expect(deleted.done && app.revision == revision + 1)

            lost = true
            #expect(throws: LiftCoreError.self) { try Self.ask(app, "undo", "activity", Self.climb.id, at: Self.now + 2000) }
            #expect(app.revision == revision + 2)
            lost = false
            let back = try Self.ask(app, "undo", "activity", Self.climb.id, at: Self.now + 3000)
            #expect(back.done && back.status.revision == revision + 2)
            let stored = try Self.stored(app)
            #expect(stored.map(\.log) == [Self.climb.log] && stored.first?.updatedAt == Self.date(Self.now + 2000))
        }

        /// Back, and another deleted before the Undo is asked again: the first is still back. Deleted once more, with another after it, it isn't.
        @Test func anUndoAskedAgainAfterAnotherDelete() throws {
            let (second, third) = (Self.another(), Self.another())
            let app = try Self.climbed([second, third])
            try Self.ask(app, "delete", "activity", Self.climb.id)
            try Self.ask(app, "undo", "activity", Self.climb.id)
            try Self.ask(app, "delete", "activity", second.id)
            #expect(try Self.ask(app, "undo", "activity", Self.climb.id).done)
            #expect(try Set(Self.stored(app).map(\.id)) == [Self.climb.id, third.id])
            try Self.ask(app, "delete", "activity", Self.climb.id)
            try Self.ask(app, "delete", "activity", third.id)
            #expect(try !Self.ask(app, "undo", "activity", Self.climb.id).done)
            #expect(try Self.stored(app).isEmpty)
        }

        // MARK: Whose Undo it is

        @Test func undoOfAnotherIdDoesNothing() throws {
            let app = try Self.climbed()
            try Self.ask(app, "delete", "activity", Self.climb.id)
            let revision = app.revision
            #expect(try !Self.ask(app, "undo", "activity", UUID()).done)
            #expect(try !Self.ask(app, "undo", "session", Self.climb.id).done, "nor the same id's of another kind")
            #expect(try app.revision == revision && Self.stored(app).isEmpty)
            #expect(try Self.ask(app, "undo", "activity", Self.climb.id).done, "and its own still stands")
            // With nothing deleted there's nothing to undo.
            #expect(try !Self.ask(try Self.climbed(), "undo", "activity", Self.climb.id).done)
        }

        @Test func onlyTheLastDeleteCanBeUndone() throws {
            let other = Self.another()
            let app = try Self.climbed([other])
            try Self.ask(app, "delete", "activity", Self.climb.id)
            try Self.ask(app, "delete", "activity", other.id)
            #expect(try !Self.ask(app, "undo", "activity", Self.climb.id).done)
            #expect(try Self.stored(app).isEmpty)
            #expect(try Self.ask(app, "undo", "activity", other.id).done)
            #expect(try Self.stored(app).map(\.id) == [other.id])
        }

        @Test func whatIsntThereIsntDeleted() throws {
            let app = try Self.climbed()
            try Self.ask(app, "delete", "activity", Self.climb.id)
            let revision = app.revision
            #expect(try !Self.ask(app, "delete", "activity", UUID()).done)
            #expect(try !Self.ask(app, "delete", "photo", Self.climb.id).done)
            #expect(app.revision == revision)
            #expect(try Self.ask(app, "undo", "activity", Self.climb.id).done, "the last delete's Undo stands")
        }

        // MARK: Writing

        @Test func aDeleteMovesTheRevision() throws {
            let app = try Self.climbed()
            let revision = app.revision
            let deleted = try Self.ask(app, "delete", "activity", Self.climb.id)
            #expect(deleted.status.revision == revision + 1 && deleted.status.onboarded)
            #expect(try Self.ask(app, "undo", "activity", Self.climb.id).status.revision == revision + 2)
        }

        @Test func aFailedDeleteHoldsNothing() throws {
            let app = try Self.climbed()
            _ = try app.statusJSON(nowMillis: Self.now, zoneID: Today.oslo)
            let revision = app.revision
            app.database.nextCommitFailure = Self.diskFull
            #expect(throws: LiftCoreError.self) { try Self.ask(app, "delete", "activity", Self.climb.id) }
            #expect(app.revision == revision && app.lastDeleted.held == nil)
            #expect(try Self.stored(app) == [Self.climb])
            #expect(try !Self.ask(app, "undo", "activity", Self.climb.id).done)
            #expect(try Self.ask(app, "delete", "activity", Self.climb.id).done, "and it can be asked again")
        }

        @Test func aFailedDeleteLeavesTheOneBefore() throws {
            let other = Self.another()
            let app = try Self.climbed([other])
            try Self.ask(app, "delete", "activity", Self.climb.id)
            app.database.nextCommitFailure = Self.diskFull
            #expect(throws: LiftCoreError.self) { try Self.ask(app, "delete", "activity", other.id) }
            #expect(try Self.ask(app, "undo", "activity", Self.climb.id).done)
            #expect(try Set(Self.stored(app).map(\.id)) == [Self.climb.id, other.id])
        }

        @Test func aFailedUndoCanBeAskedAgain() throws {
            let app = try Self.climbed()
            try Self.ask(app, "delete", "activity", Self.climb.id)
            app.database.nextCommitFailure = Self.diskFull
            #expect(throws: LiftCoreError.self) { try Self.ask(app, "undo", "activity", Self.climb.id) }
            #expect(try Self.stored(app).isEmpty)
            #expect(try Self.ask(app, "undo", "activity", Self.climb.id).done)
            #expect(try Self.stored(app).map(\.log) == [Self.climb.log])
        }

        /// The clock is set back a day before the Undo, and before the delete too. The record wins over its deletion here, and wherever the two
        /// meet later: a backup made in between, or another device, at whose merge a deletion of the same millisecond would have it.
        @Test(arguments: [0, -86_400_000, -3_600_000]) func undoAfterTheClockWentBackStillWins(deletedAt: Int64) throws {
            let app = try Self.climbed()
            try Self.ask(app, "delete", "activity", Self.climb.id, at: Self.now + deletedAt)
            let backup = try app.database.exportBackup(app: .liftTrack, created: Self.date(Self.now))
            #expect(try Self.ask(app, "undo", "activity", Self.climb.id, at: Self.now - 86_400_000).done)
            #expect(try Self.stored(app).map(\.log) == [Self.climb.log])

            try app.database.importBackup(backup, app: .liftTrack)
            let back = try Self.stored(app)
            #expect(back.map(\.log) == [Self.climb.log], "the deletion, come back, doesn't win")
            let deletion = RecordVersion(
                kind: ActivityRecord.kind, uuid: Self.climb.id,
                updatedAt: RecordRules.changeStamp(now: Self.date(Self.now + deletedAt), after: Self.climb.updatedAt),
                schemaVersion: ActivityRecord.schemaVersion, payload: Data(), deleted: true)
            let live = RecordVersion(
                kind: ActivityRecord.kind, uuid: Self.climb.id, updatedAt: try #require(back.first).updatedAt,
                schemaVersion: ActivityRecord.schemaVersion, payload: Data(), deleted: false)
            #expect(!RecordRules.importReplaces(deletion, over: live) && RecordRules.importReplaces(live, over: deletion))
        }

        /// Deleted on another device as well, and later: that one stands, and there's nothing left to undo here.
        @Test func aDeletionFromElsewhereStands() throws {
            let app = try Self.climbed()
            try Self.ask(app, "delete", "activity", Self.climb.id)
            let later = BackupRecord(
                kind: ActivityRecord.kind, uuid: Self.climb.id, updatedAt: Self.date(Self.now + 60_000), schemaVersion: ActivityRecord.schemaVersion,
                payload: Data(), deleted: true)
            let backup = BackupFile(app: .liftTrack, created: Self.date(Self.now), records: [later], shared: [:])
            try app.database.importBackup(try SystemJSON.encoder().encode(backup), app: .liftTrack)
            #expect(try !Self.ask(app, "undo", "activity", Self.climb.id, at: Self.now + 5000).done)
            #expect(try Self.stored(app).isEmpty)
            #expect(try !Self.ask(app, "undo", "activity", Self.climb.id, at: Self.now + 120_000).done)
        }

        // MARK: A session's summary

        /// Left open for hours and closed, its summary not opened yet: deleted, it doesn't open, and a finish asked for again has none.
        @Test func aDeletedSessionsSummaryDoesntOpen() throws {
            let folder = try Today.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let left = try Session.logged(in: folder)
            let id = try #require(UUID(uuidString: left.id))
            let later = Session.at(8 * 3600)
            let app = try Session.openApp(folder)
            #expect(try LiftAppTests.status(app.statusJSON(nowMillis: later, zoneID: Today.oslo)).summary == left.id)
            #expect(try Self.ask(app, "delete", "activity", id, at: later).status.summary == left.id, "nothing was deleted")
            let deleted = try Self.ask(app, "delete", "session", id, at: later)
            #expect(deleted.done && deleted.status.summary == nil)
            #expect(try Session.finish(app, left.id, at: later).summaryID == nil)
            #expect(try app.database.all(SessionRecord.self).isEmpty)

            #expect(try Self.ask(app, "undo", "session", id, at: later).status.summary == nil, "nor does it open as it comes back")
            #expect(try SummaryScreenTests.summary(app, left.id, at: later).id == left.id)
        }

        /// One this handle finished itself, whose finish is asked for again after the delete.
        @Test func aFinishAskedAgainAfterTheDeleteHasNoSummary() throws {
            let folder = try Today.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, live, _) = try Session.logged(in: folder)
            let id = try #require(UUID(uuidString: live))
            let after = Session.at(600)
            #expect(try Session.finish(app, live, at: after).summaryID == live)
            try Self.ask(app, "delete", "session", id, at: after)
            #expect(try Session.finish(app, live, at: after).summaryID == nil)
            #expect(try app.database.all(SessionRecord.self).isEmpty)
            try Self.ask(app, "undo", "session", id, at: after)
            #expect(try Session.finish(app, live, at: after).summaryID == live)
            #expect(try app.database.all(SessionRecord.self).count == 1)
        }

        // MARK: Requests

        @Test func aRequestThatSaysTooLittleIsRefused() throws {
            let app = try Self.climbed()
            let send = { (action: String, kind: String, id: String) in
                _ = try app.recordAnswerJSON(
                    requestJSON: BridgeJSON.string(RecordRequest(action: action, kind: kind, id: id)), nowMillis: Self.now, zoneID: Today.oslo)
            }
            let id = Self.climb.id.uuidString
            try Self.expectInvalid(
                app,
                [
                    ("no such action", { try send("erase", "activity", id) }), ("no such kind", { try send("delete", "profile", id) }),
                    ("not an id", { try send("delete", "activity", "the last one") }),
                ])
        }
    }
}
