import Foundation
import LiftEngine
import Testing

@testable import LiftCore

extension LiftCoreSuites {
    /// What the phone couldn't save, sent again in the order it was done (`SessionUnsaved` in Kotlin). Each was done at its tap, and the
    /// session has got only as far as that: whatever goes in ahead of it, a Finish or a set behind it keeps its own time.
    @Suite("What's sent again was done when it was tapped")
    struct SentAgainTests {
        typealias Session = LiveSessionTests
        typealias Tools = LiveSessionToolsTests

        /// Kotlin's Try again, half an hour or so after the rest.
        static let again = Session.at(2800)

        static func date(_ seconds: Int) -> Date { Date(timeIntervalSince1970: Double(Session.at(seconds)) / 1000) }

        /// Sends `request` as it's tapped, with the phone's storage full.
        static func refuse(_ app: LiftApp, in folder: URL, _ request: SessionRequest) throws {
            let tapped = try #require(request.tappedMillis)
            try Session.withNoWrites(in: folder) {
                #expect(Session.isStorageProblem { try Session.send(app, request, at: tapped) })
            }
        }

        /// When the session ended, by its record: with Finish tapped at `tapped`, and sent behind all the rest.
        static func ended(_ app: LiftApp, tapped: Int, at millis: Int64 = again) throws -> Date {
            let id = try #require(app.live?.id.uuidString)
            #expect(try Session.finish(app, id, at: millis, tapped: Session.at(tapped)).summaryID == id)
            return try #require(try Session.records(app).first { $0.id.uuidString == id }).end
        }

        @Test func aFinishBehindACardioPiece() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer {
                try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path)
                try? FileManager.default.removeItem(at: folder)
            }
            let (app, start) = try Tools.atCardio(in: folder, last: CardioNumbers(intensity: 8, amount: 90))
            let set = try Session.logger(start).setID
            try Session.send(app, Session.request("conditioningStart", set: set), at: Session.at(100))
            try Session.send(app, Session.request("conditioningDone", set: set), at: Session.at(960))
            let rate = Session.request("cardioRate", set: set, rating: "orange", tapped: Session.at(1000))
            try Self.refuse(app, in: folder, rate)
            try Session.send(app, rate, at: Self.again)
            #expect(try Tools.cardioItem(app).conditioning?.rating == .orange && Tools.session(app).updatedAt == Self.date(1000))
            #expect(try Self.ended(app, tapped: 1010) == Self.date(1010))
        }

        @Test func aFinishBehindACorrectedCardioPiece() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer {
                try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path)
                try? FileManager.default.removeItem(at: folder)
            }
            let (app, _) = try CardioCorrectionTests.done(in: folder)
            let edit = try #require(try CardioCorrectionTests.send(app, "editOpen", at: 980).edit)
            try CardioCorrectionTests.send(app, "editRating", rating: "green", at: 985)
            let save = Session.request("editSave", set: edit.setID, item: edit.itemID, tapped: Session.at(1000))
            try Self.refuse(app, in: folder, save)
            #expect(try Session.send(app, save, at: Self.again).edit == nil)
            #expect(try Tools.cardioItem(app).conditioning?.rating == .green)
            #expect(try Self.ended(app, tapped: 1010) == Self.date(1010))
        }

        /// Without its timer nothing but the rating says when the sauna was over.
        @Test func aFinishBehindASaunaWithoutItsTimer() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer {
                try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path)
                try? FileManager.default.removeItem(at: folder)
            }
            let app = try TodayScreenTests.seeded(in: folder, answers: Tools.withSauna)
            try Tools.debug(app, at: "heat")
            let set = try Session.logger(try Session.send(app, Session.request("show"), at: Session.at(1))).setID
            let rate = Session.request("heatRate", set: set, rating: "orange", tapped: Session.at(1000))
            try Self.refuse(app, in: folder, rate)
            try Session.send(app, rate, at: Self.again)
            let log = try #require(try Tools.session(app).items.first { $0.plan.role == .recovery }?.heat)
            #expect(log.minutes == 10 && log.date == Self.date(1000))
            #expect(try Self.ended(app, tapped: 1010) == Self.date(1010))
        }

        @Test func aFinishBehindAMobilityTest() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer {
                try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path)
                try? FileManager.default.removeItem(at: folder)
            }
            let (app, _) = try SessionMobilityTestTests.atTheTest(in: folder)
            try SessionMobilityTestTests.send(app, "testRate", place: 2)
            let item = try SessionMobilityTestTests.item(app)
            let save = Session.request("testSave", set: item.sets[0].id.uuidString, item: item.id.uuidString, tapped: Session.at(20))
            try Self.refuse(app, in: folder, save)
            try Session.send(app, save, at: Self.again)
            let saved = try SessionMobilityTestTests.item(app)
            #expect(saved.mobility?.value == 2 && saved.sets[0].logged?.date == Self.date(20))
            #expect(try Self.ended(app, tapped: 30) == Self.date(30))
        }

        /// The rest is timed from its set, so it would run on for as long as the correction had waited.
        @Test func aSetBehindACorrection() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer {
                try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path)
                try? FileManager.default.removeItem(at: folder)
            }
            let (app, start) = try Session.started(in: folder)
            let first = try Session.logger(start)
            try Session.send(app, Session.request("log", set: first.setID), at: Session.at(10))
            let next = try Session.logger(try Session.send(app, Session.request("restSkip"), at: Session.at(12)))
            #expect(try Session.send(app, Session.request("editOpen", set: first.setID, item: first.itemID), at: Session.at(13)).edit != nil)
            try Session.send(app, Session.request("reps", set: first.setID, item: first.itemID, step: 1, draft: "edit"), at: Session.at(14))
            let save = Session.request("editSave", set: first.setID, item: first.itemID, tapped: Session.at(15))
            let log = Session.request("log", set: next.setID, tapped: Session.at(25))
            for request in [save, log] { try Self.refuse(app, in: folder, request) }
            // Soon enough for a warm-up's rest to be running still.
            #expect(try Session.send(app, save, at: Session.at(60)).edit == nil)
            #expect(try Session.send(app, log, at: Session.at(60)).live?.dock.rest?.startedMillis == Session.at(25))
            #expect(Session.loggedSets(app).last?.date == Self.date(25))
        }
    }
}
