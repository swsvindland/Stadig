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

        static func history(_ app: LiftApp) throws -> HistoryScreen {
            try decoded(app.historyJSON(limit: 60, nowMillis: now, zoneID: Today.oslo))
        }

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
            let revision = app.revision
            try Self.ask(app, "delete", "activity", Self.climb.id)
            let deleted = try Self.ask(app, "delete", "activity", Self.climb.id, at: Self.now + 1000)
            #expect(deleted.done && app.revision == revision + 1)
            try Self.ask(app, "undo", "activity", Self.climb.id, at: Self.now + 2000)
            let back = try Self.ask(app, "undo", "activity", Self.climb.id, at: Self.now + 3000)
            #expect(back.done && back.status.revision == revision + 2)
            let stored = try Self.stored(app)
            #expect(stored.map(\.log) == [Self.climb.log] && stored.first?.updatedAt == Self.date(Self.now + 2000))
        }

        /// The store is written and then can't be read. What was done is still said, or nobody would be offered its Undo; and what can't be
        /// read before anything is written is a failure, with nothing done.
        @Test func aDeleteThatLandedIsSaidToHave() throws {
            let app = try Self.climbed()
            _ = try app.statusJSON(nowMillis: Self.now, zoneID: Today.oslo)
            let revision = app.revision
            app.beforeRead = { .storage("read failed") }
            let deleted = try Self.ask(app, "delete", "activity", Self.climb.id)
            #expect(deleted.done && deleted.status.revision == revision + 1 && deleted.status.onboarded)
            #expect(throws: LiftCoreError.self) { try Self.ask(app, "undo", "activity", Self.climb.id) }
            #expect(try app.revision == revision + 1 && Self.stored(app).isEmpty)
            app.beforeRead = nil
            #expect(try Self.ask(app, "undo", "activity", Self.climb.id).done)
            #expect(try HistoryScreenTests.history(app).activities == 1)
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
            // With nothing deleted it's there, and nothing is written.
            let untouched = try Self.climbed()
            let before = untouched.revision
            #expect(try Self.ask(untouched, "undo", "activity", Self.climb.id).done && untouched.revision == before)
        }

        /// The Undo of one is offered until the answer to the next delete has come, so it can be pressed after that was written.
        @Test(arguments: [true, false]) func twoDeletesCanBothBeUndone(firstFirst: Bool) throws {
            let other = Self.another()
            let app = try Self.climbed([other])
            try Self.ask(app, "delete", "activity", Self.climb.id)
            try Self.ask(app, "delete", "activity", other.id)
            let ids = firstFirst ? [Self.climb.id, other.id] : [other.id, Self.climb.id]
            #expect(try Self.ask(app, "undo", "activity", ids[0]).done)
            #expect(try Self.stored(app).map(\.id) == [ids[0]])
            #expect(try Self.ask(app, "undo", "activity", ids[1]).done)
            #expect(try Set(Self.stored(app).map(\.log)) == [Self.climb.log, other.log])
        }

        /// Its Undo fails and is said with Try again, and another is deleted before that's pressed.
        @Test func aFailedUndoIsTriedAgainAfterAnotherDelete() throws {
            let other = Self.another()
            let app = try Self.climbed([other])
            try Self.ask(app, "delete", "activity", Self.climb.id)
            app.database.nextCommitFailure = Self.diskFull
            #expect(throws: LiftCoreError.self) { try Self.ask(app, "undo", "activity", Self.climb.id) }
            try Self.ask(app, "delete", "activity", other.id)
            #expect(try Self.ask(app, "undo", "activity", Self.climb.id).done)
            #expect(try Self.stored(app).map(\.log) == [Self.climb.log])
            #expect(try Self.ask(app, "undo", "activity", other.id).done)
        }

        /// The last eight are held, by when they were deleted: one deleted again is the newest again.
        @Test func theLastEightCanBeUndone() throws {
            let others = (0..<8).map { _ in Self.another() }
            let app = try Self.climbed(others)
            for one in [Self.climb] + others { #expect(try Self.ask(app, "delete", "activity", one.id).done) }
            #expect(try !Self.ask(app, "undo", "activity", Self.climb.id).done, "the ninth back")
            #expect(try Self.ask(app, "undo", "activity", others[0].id).done)
            #expect(try Self.ask(app, "delete", "activity", others[0].id).done)
            let last = Self.another()
            try app.save([last])
            #expect(try Self.ask(app, "delete", "activity", last.id).done)
            #expect(try !Self.ask(app, "undo", "activity", others[1].id).done, "now the oldest, and let go")
            for one in [last, others[0]] + others[2...] { #expect(try Self.ask(app, "undo", "activity", one.id).done) }
        }

        /// The revision moves all the same: whoever asked has it on a list, which is read again.
        @Test func whatIsntThereIsntDeleted() throws {
            let app = try Self.climbed()
            try Self.ask(app, "delete", "activity", Self.climb.id)
            let revision = app.revision
            for (step, kind) in [(1, "activity"), (2, "photo")] {
                let answer = try Self.ask(app, "delete", kind, kind == "photo" ? Self.climb.id : UUID())
                #expect(!answer.done && answer.status.revision == revision + step)
            }
            #expect(try Self.ask(app, "undo", "activity", Self.climb.id).done, "the last delete's Undo stands")
        }

        /// Gone from the store by another way than this, and still on the list that was read before that.
        @Test func oneThatsGoneAlreadyLeavesTheList() throws {
            let app = try Self.climbed()
            #expect(try Self.history(app).activities == 1)
            try app.database.delete(ActivityRecord.self, ids: [Self.climb.id], now: Self.date(Self.now))
            #expect(try !Self.ask(app, "delete", "activity", Self.climb.id).done)
            #expect(try Self.history(app).activities == 0)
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
            #expect(app.revision == revision && app.lastDeleted.held.isEmpty)
            #expect(try Self.stored(app) == [Self.climb])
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

        /// `record` as a backup brings it.
        static func bring(_ record: BackupRecord, to app: LiftApp) throws {
            let backup = BackupFile(app: .liftTrack, created: date(now), records: [record], shared: [:])
            try app.database.importBackup(try SystemJSON.encoder().encode(backup), app: .liftTrack)
        }

        /// Deleted on another device as well, and later by its clock. Undo is pressed here and now, which is the newest there is: it's back,
        /// and past that deletion too, so it stays when that comes again.
        @Test func undoWinsOverADeletionFromElsewhere() throws {
            let app = try Self.climbed()
            try Self.ask(app, "delete", "activity", Self.climb.id)
            let later = BackupRecord(
                kind: ActivityRecord.kind, uuid: Self.climb.id, updatedAt: Self.date(Self.now + 60_000), schemaVersion: ActivityRecord.schemaVersion,
                payload: Data(), deleted: true)
            try Self.bring(later, to: app)
            #expect(try Self.ask(app, "undo", "activity", Self.climb.id, at: Self.now + 5000).done)
            for _ in 1...2 {
                let back = try Self.stored(app)
                #expect(back.map(\.log) == [Self.climb.log] && back.first?.updatedAt == Self.date(Self.now + 60_001))
                try Self.bring(later, to: app)
            }
        }

        /// The climb as another device has changed it since it was deleted here.
        static func changedElsewhere(_ app: LiftApp) throws -> ActivityRecord {
            var newer = climb
            newer.log.minutes = 75
            newer.updatedAt = date(now + 60_000)
            try bring(
                BackupRecord(
                    kind: ActivityRecord.kind, uuid: newer.id, updatedAt: newer.updatedAt, schemaVersion: ActivityRecord.schemaVersion,
                    payload: try SystemJSON.encoder().encode(newer), deleted: false), to: app)
            return newer
        }

        /// It's back already, by a change made elsewhere: that copy is newer than the one that was deleted here, and stays.
        @Test func aCopyThatsBackAlreadyIsLeftAlone() throws {
            let app = try Self.climbed()
            try Self.ask(app, "delete", "activity", Self.climb.id)
            let newer = try Self.changedElsewhere(app)
            let revision = app.revision
            #expect(try Self.ask(app, "undo", "activity", Self.climb.id, at: Self.now + 120_000).done)
            #expect(try Self.stored(app) == [newer] && app.revision == revision)
        }

        /// Back by a change made elsewhere, and deleted here again: Undo gives back what was deleted last.
        @Test func oneDeletedAgainComesBackAsItWasThen() throws {
            let app = try Self.climbed()
            try Self.ask(app, "delete", "activity", Self.climb.id)
            let newer = try Self.changedElsewhere(app)
            #expect(try Self.ask(app, "delete", "activity", Self.climb.id, at: Self.now + 120_000).done)
            #expect(try Self.ask(app, "undo", "activity", Self.climb.id, at: Self.now + 125_000).done)
            #expect(try Self.stored(app).map(\.log) == [newer.log])
        }

        /// It's on no list here, and what's in it can't be read: nobody can have meant to delete it.
        @Test func oneFromANewerVersionIsntDeleted() throws {
            let app = try Today.setUp()
            let newer = BackupRecord(
                kind: ActivityRecord.kind, uuid: Self.climb.id, updatedAt: Self.anHourAgo, schemaVersion: ActivityRecord.schemaVersion + 1,
                payload: try SystemJSON.encoder().encode(Self.climb), deleted: false)
            try Self.bring(newer, to: app)
            #expect(try !Self.ask(app, "delete", "activity", Self.climb.id).done)
            #expect(try app.database.row(kind: ActivityRecord.kind, id: Self.climb.id)?.deleted == false)
        }

        /// Its payload is damaged, so it couldn't be put back. It stays as it is.
        @Test(arguments: ["not JSON", "[1]", ""]) func oneThatCouldntBePutBackIsntDeleted(payload: String) throws {
            let app = try Today.setUp()
            let damaged = BackupRecord(
                kind: ProgressPhoto.kind, uuid: Self.photo.id, updatedAt: Self.anHourAgo, schemaVersion: ProgressPhoto.schemaVersion,
                payload: Data(payload.utf8), deleted: false)
            try Self.bring(damaged, to: app)
            let revision = app.revision
            #expect(try !Self.ask(app, "delete", "photo", Self.photo.id).done && app.revision == revision + 1)
            let row = try #require(try app.database.row(kind: ProgressPhoto.kind, id: Self.photo.id))
            #expect(!row.deleted && row.payload == damaged.payload)
        }

        /// A field a newer build has given the record at the same version isn't read here. It's still there after a delete and its Undo.
        @Test func undoKeepsWhatThisVersionDoesntRead() throws {
            let app = try Self.climbed()
            func payload() throws -> [String: Any] {
                let backup = try BackupFile(data: try app.database.exportBackup(app: .liftTrack, created: Self.date(Self.now)))
                let row = try #require(backup.records.first { $0.uuid == Self.climb.id })
                return try #require(try JSONSerialization.jsonObject(with: row.payload) as? [String: Any])
            }
            // Compared as text: an object inside an object can be told equal to another on Apple's platforms only.
            func text(_ fields: [String: Any]) throws -> String {
                String(decoding: try JSONSerialization.data(withJSONObject: fields, options: .sortedKeys), as: UTF8.self)
            }
            var written = try payload()
            written["route"] = ["name": "The long one", "grade": 6.5] as [String: Any]
            written["updatedAt"] = Self.now - 1000
            try Self.bring(
                BackupRecord(
                    kind: ActivityRecord.kind, uuid: Self.climb.id, updatedAt: Self.date(Self.now - 1000),
                    schemaVersion: ActivityRecord.schemaVersion,
                    payload: try JSONSerialization.data(withJSONObject: written), deleted: false), to: app)
            #expect(try text(payload()) == text(written))
            #expect(try Self.ask(app, "delete", "activity", Self.climb.id).done)
            #expect(try Self.ask(app, "undo", "activity", Self.climb.id, at: Self.now + 5000).done)
            written["updatedAt"] = Self.now + 5000
            #expect(try text(payload()) == text(written))
        }

        /// What's worked out from the records is what it was, down to the day's scores as they're kept.
        @Test func theAnalysisIsWhatItWasAfterAnUndo() throws {
            struct Worked: Equatable {
                var progress: [ProgressScreen]
                var shape: ShapeScreen
                var plan: PlanScreen
                var kept: [Day: [StatKind: Double]]
            }
            func worked(_ app: LiftApp) throws -> Worked {
                typealias Progress = LiftCoreSuites.ProgressScreenTests
                let screens = try ["month", "year"].map { try Progress.progress(app, $0) }
                let shape = try Progress.shape(app, "year")
                let plan = try LiftCoreSuites.PlanScreenTests.plan(app)
                let days = try app.database.all(ScoreDayRecord.self)
                return Worked(progress: screens, shape: shape, plan: plan, kept: Dictionary(uniqueKeysWithValues: days.map { ($0.day, $0.scores) }))
            }
            let app = try LiftCoreSuites.PlanScreenTests.seeded()
            let rows = try HistoryScreenTests.history(app).months.flatMap(\.rows)
            let session = try #require(rows.first { $0.kind == "session" }.flatMap { UUID(uuidString: $0.id) })
            let before = try worked(app)
            try Self.ask(app, "delete", "session", session)
            let without = try worked(app)
            #expect(without.progress != before.progress && without.plan != before.plan && without.kept != before.kept)
            try Self.ask(app, "undo", "session", session)
            #expect(try worked(app) == before)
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
