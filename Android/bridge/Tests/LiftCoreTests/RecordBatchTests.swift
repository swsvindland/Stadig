import BridgeSupport
import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore
import SystemRecords
import Testing

@testable import LiftCore
@testable import SQLiteStore

extension LiftCoreSuites {
    /// Several sessions and activities deleted at once from History's table, and their one Undo. At noon on Wednesday 2026-12-16 in Oslo.
    @Suite("Several deleted at once")
    struct RecordBatchTests: SheetSuite {
        typealias Single = LiftCoreSuites.RecordAnswerTests
        typealias Session = LiftCoreSuites.LiveSessionTests

        @discardableResult
        static func ask(
            _ app: LiftApp, _ action: String, _ items: [RecordItem], _ batch: UUID = batch, at millis: Int64 = now
        ) throws -> RecordAnswer {
            let request = RecordBatchRequest(action: action, items: items, batchID: batch.uuidString)
            return try decoded(app.recordsJSON(requestJSON: BridgeJSON.string(request), nowMillis: millis, zoneID: Today.oslo))
        }

        static let batch = UUID()

        static func item(_ record: ActivityRecord) -> RecordItem { RecordItem(kind: "activity", id: record.id.uuidString) }
        static func item(_ record: SessionRecord) -> RecordItem { RecordItem(kind: "session", id: record.id.uuidString) }

        /// A session and two activities, one of which the tests leave alone.
        struct Three {
            var app: LiftApp
            var session: SessionRecord
            var climb = Single.climb
            var run = Single.another()

            var both: [RecordItem] { [item(session), item(climb)] }

            init() throws {
                let (session, records) = (try Single.session(), [climb, run])
                self.session = session
                app = try Today.setUp { app in
                    try app.save([session])
                    try app.save(records)
                }
            }

            /// What's there: the sessions' and the activities' ids.
            func there() throws -> Set<UUID> {
                Set(try app.database.all(SessionRecord.self).map(\.id) + app.database.all(ActivityRecord.self).map(\.id))
            }
        }

        // MARK: All or none

        @Test func theyGoAtOnceAndAreReadAgainOnce() throws {
            let three = try Three()
            _ = try three.app.statusJSON(nowMillis: Self.now, zoneID: Today.oslo)
            let revision = three.app.revision
            let answer = try Self.ask(three.app, "delete", three.both)
            #expect(answer.done && answer.status.revision == revision + 1)
            #expect(try three.there() == [three.run.id])
            let table = try HistoryTableScreenTests.table(three.app)
            #expect(table.rows.map(\.row.id) == [three.run.id.uuidString] && table.sessions == 0 && table.activities == 1)
        }

        @Test func allOrNone() throws {
            let three = try Three()
            _ = try three.app.statusJSON(nowMillis: Self.now, zoneID: Today.oslo)
            let revision = three.app.revision
            three.app.database.nextCommitFailure = Single.diskFull
            #expect(throws: LiftCoreError.self) { try Self.ask(three.app, "delete", three.both) }
            #expect(try three.there().count == 3 && three.app.revision == revision && three.app.lastDeleted.held.isEmpty)
            #expect(try Self.ask(three.app, "delete", three.both).done, "and it can be asked again")

            three.app.database.nextCommitFailure = Single.diskFull
            #expect(throws: LiftCoreError.self) { try Self.ask(three.app, "undo", three.both) }
            #expect(try three.there() == [three.run.id])
            #expect(try Self.ask(three.app, "undo", three.both).done && three.there().count == 3)
        }

        @Test func oneAlreadyGoneIsFine() throws {
            let three = try Three()
            try three.app.database.delete(ActivityRecord.self, ids: [three.climb.id], now: Self.date(Self.now))
            #expect(try Self.ask(three.app, "delete", three.both + [RecordItem(kind: "activity", id: UUID().uuidString)]).done)
            #expect(try three.there() == [three.run.id])
            // What this one didn't delete, its Undo doesn't bring back.
            #expect(try Self.ask(three.app, "undo", three.both).done)
            #expect(try three.there() == [three.run.id, three.session.id])
        }

        @Test func noneOfThemThereIsntADelete() throws {
            let three = try Three()
            let revision = three.app.revision
            let answer = try Self.ask(three.app, "delete", [RecordItem(kind: "session", id: UUID().uuidString)])
            #expect(!answer.done && answer.status.revision > revision && three.app.lastDeleted.held.isEmpty, "and the table is read again")
        }

        /// A newer version of the app has saved one of them, or its payload is damaged: it isn't this one's to delete, and the rest stay with it.
        @Test(arguments: [true, false]) func oneFromANewerAppStopsIt(newer: Bool) throws {
            let three = try Three()
            let record = BackupRecord(
                kind: ActivityRecord.kind, uuid: three.climb.id, updatedAt: Self.date(Self.now - 1000),
                schemaVersion: ActivityRecord.schemaVersion + (newer ? 1 : 0),
                payload: newer ? try SystemJSON.encoder().encode(three.climb) : Data("[1]".utf8), deleted: false)
            try Single.bring(record, to: three.app)
            for items in [three.both, three.both.reversed()] {
                #expect(try !Self.ask(three.app, "delete", items).done)
                #expect(try three.app.database.row(kind: SessionRecord.kind, id: three.session.id)?.deleted == false)
                #expect(three.app.lastDeleted.held.isEmpty)
            }
        }

        // MARK: Undo

        @Test func undoPutsAllBack() throws {
            let three = try Three()
            let before = try HistoryTableScreenTests.table(three.app)
            try Self.ask(three.app, "delete", three.both)
            let revision = three.app.revision
            let answer = try Self.ask(three.app, "undo", three.both, at: Self.now + 5000)
            #expect(answer.done && answer.status.revision == revision + 1)
            #expect(try HistoryTableScreenTests.table(three.app) == before)
            let back = try #require(try three.app.database.get(SessionRecord.self, id: three.session.id))
            #expect(back.updatedAt == Self.date(Self.now + 5000))
            #expect(three.app.lastDeleted.held.isEmpty)
        }

        @Test func aLostAnswer() throws {
            let three = try Three()
            for _ in 0..<2 { #expect(try Self.ask(three.app, "delete", three.both).done) }
            #expect(three.app.lastDeleted.held.count == 1)
            for _ in 0..<2 {
                #expect(try Self.ask(three.app, "undo", three.both).done)
                #expect(try three.there().count == 3)
            }
        }

        /// Between the two times it's asked, one came back from another device: it goes too, and the Undo has them all.
        @Test func askedAgainItTakesWhatCameBack() throws {
            let three = try Three()
            try Self.ask(three.app, "delete", three.both)
            var climb = three.climb
            climb.updatedAt = Self.date(Self.now + 1000)
            try three.app.database.save([climb])
            #expect(try Self.ask(three.app, "delete", three.both, at: Self.now + 2000).done)
            #expect(try three.there() == [three.run.id])
            #expect(try Self.ask(three.app, "undo", three.both, at: Self.now + 3000).done)
            #expect(try three.there().count == 3)
        }

        /// However many it was, it's one of the eight: seven more leave it, and an eighth lets go of it.
        @Test(arguments: [7, 8]) func anUndoAfterEightMoreIsGone(more: Int) throws {
            let others = (0..<more).map { _ in Single.another() }
            let three = try Three()
            try three.app.save(others)
            try Self.ask(three.app, "delete", three.both)
            for one in others { try Single.ask(three.app, "delete", "activity", one.id) }
            #expect(three.app.lastDeleted.held.count == 8)
            #expect(try Self.ask(three.app, "undo", three.both).done == (more == 7))
            #expect(try three.there() == (more == 7 ? [three.run.id, three.session.id, three.climb.id] : [three.run.id]))
        }

        /// One of the batch comes back, is changed and deleted alone: it's that delete's, and the batch's Undo leaves it.
        @Test func oneDeletedAloneSinceIsntTheBatchs() throws {
            let three = try Three()
            try Self.ask(three.app, "delete", three.both)
            var climb = three.climb
            climb.log.minutes = 95
            climb.updatedAt = Self.date(Self.now + 1000)
            try three.app.database.save([climb])
            #expect(try Single.ask(three.app, "delete", "activity", climb.id, at: Self.now + 2000).done)
            #expect(try Self.ask(three.app, "undo", three.both, at: Self.now + 3000).done)
            #expect(try three.there() == [three.session.id, three.run.id])
            #expect(try Single.ask(three.app, "undo", "activity", climb.id, at: Self.now + 4000).done)
            #expect(try three.app.database.get(ActivityRecord.self, id: climb.id)?.log.minutes == 95)
        }

        @Test func twoBatchesHaveAnUndoEach() throws {
            let three = try Three()
            let second = UUID()
            try Self.ask(three.app, "delete", [Self.item(three.session)])
            try Self.ask(three.app, "delete", [Self.item(three.climb), Self.item(three.run)], second)
            #expect(try three.there().isEmpty)
            #expect(try Self.ask(three.app, "undo", [Self.item(three.session)]).done && three.there() == [three.session.id])
            #expect(try Self.ask(three.app, "undo", [Self.item(three.climb), Self.item(three.run)], second).done && three.there().count == 3)
        }

        @Test func afterTheAppWasClosedTheUndoIsGone() throws {
            let three = try Three()
            try Self.ask(three.app, "delete", three.both)
            three.app.lastDeleted = LiftApp.LastDeleted()
            #expect(try !Self.ask(three.app, "undo", three.both).done && three.there() == [three.run.id])
        }

        // MARK: The session's summary

        @Test func theWaitingSummaryOfADeletedSessionGoes() throws {
            let folder = try Today.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, live, _) = try Session.logged(in: folder)
            let after = Session.at(600)
            #expect(try Session.finish(app, live, at: after).summaryID == live)
            app.pendingSummary = live
            let deleted = try Self.ask(app, "delete", [RecordItem(kind: "session", id: live)], at: after)
            #expect(deleted.done && deleted.status.summary == nil)
            #expect(try Session.finish(app, live, at: after).summaryID == nil)
        }

        // MARK: Two hundred

        /// Two hundred at once out of two thousand. How long it took is printed, not judged: a debug build is several times slower.
        @Test func twoHundredTakesOneWrite() throws {
            let many = (0..<2000).map { n in
                ActivityRecord(
                    log: ActivityLog(type: .running, start: Self.date(Self.now - Int64(n + 1) * 7_200_000), minutes: 30), updatedAt: Single.anHourAgo)
            }
            let app = try Today.setUp { try $0.save(many) }
            _ = try app.statusJSON(nowMillis: Self.now, zoneID: Today.oslo)
            let (revision, items) = (app.revision, many.prefix(200).map(Self.item))
            let clock = ContinuousClock()
            var answers: [RecordAnswer] = []
            let gone = try clock.measure { answers.append(try Self.ask(app, "delete", items)) }
            #expect(app.revision == revision + 1)
            #expect(try app.database.ids(ActivityRecord.self).count == 1800)
            let back = try clock.measure { answers.append(try Self.ask(app, "undo", items)) }
            #expect(try app.database.ids(ActivityRecord.self).count == 2000)
            #expect(answers.map(\.done) == [true, true])
            print("Two hundred of two thousand deleted in \(gone), and put back in \(back)")
        }

        // MARK: Requests

        @Test func aRequestThatSaysTooLittleIsRefused() throws {
            let three = try Three()
            let send = { (request: RecordBatchRequest) in
                _ = try three.app.recordsJSON(requestJSON: BridgeJSON.string(request), nowMillis: Self.now, zoneID: Today.oslo)
            }
            let (good, id) = (three.both, Self.batch.uuidString)
            try Self.expectInvalid(
                three.app,
                [
                    ("an action", { try send(RecordBatchRequest(action: "erase", items: good, batchID: id)) }),
                    ("no items", { try send(RecordBatchRequest(action: "delete", items: [], batchID: id)) }),
                    (
                        "too many",
                        {
                            try send(
                                RecordBatchRequest(action: "delete", items: Array(repeating: good[0], count: 5001), batchID: id))
                        }
                    ),
                    ("a batch", { try send(RecordBatchRequest(action: "delete", items: good, batchID: "1")) }),
                    (
                        "a photo",
                        { try send(RecordBatchRequest(action: "delete", items: [RecordItem(kind: "photo", id: id)], batchID: id)) }
                    ),
                    ("an id", { try send(RecordBatchRequest(action: "delete", items: [RecordItem(kind: "session", id: "x")], batchID: id)) }),
                ])
            #expect(try three.there().count == 3)
        }
    }
}
