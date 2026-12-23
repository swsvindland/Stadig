import Foundation
import LiftEngine
import SystemCore
import SystemRecords
import Testing

@testable import LiftCore

extension LiftCoreSuites {
    /// The session's mobility test through the bridge, over `LiveSessionToolsTests`' hour with a sauna: rated or timed, painful, saved
    /// once, taken back and taken again. The rules are LiftEngine's (`MobilityTestDraft`, `HoldClock`, `LiveSession.logMobility`);
    /// these are what crosses, and that a request late, doubled or about another set changes nothing.
    @Suite("The session's mobility test")
    struct SessionMobilityTestTests {
        typealias Session = LiveSessionTests
        typealias Tools = LiveSessionToolsTests

        /// The session at its test: the 90/90 switches (rated), or the deep squat hold.
        static func atTheTest(in folder: URL, hold: Bool = false, _ change: (LiftApp) throws -> Void = { _ in }) throws -> (
            app: LiftApp, screen: LiveSessionScreen
        ) {
            let app = try TodayScreenTests.seeded(in: folder, answers: Tools.withSauna, change)
            try Tools.debug(app, at: hold ? "mobility-hold" : "mobility-test")
            var screen = try Session.send(app, Session.request("show"), at: Session.at(0))
            if screen.live?.dock.kind == "mobility" { screen = try Session.send(app, Session.request("mobilityDo"), at: Session.at(0)) }
            return (app, screen)
        }

        static func test(_ screen: LiveSessionScreen) throws -> MobilityTestView { try #require(try Session.logger(screen).test) }

        /// The test's item in the session.
        static func item(_ app: LiftApp) throws -> LiveItem { try #require(try Tools.session(app).items.first { $0.mobilityTest != nil }) }

        /// A request about the test's set, `seconds` after the start.
        @discardableResult
        static func send(_ app: LiftApp, _ action: String, place: Int? = nil, painful: Bool? = nil, at millis: Int64 = Session.at(10)) throws
            -> LiveSessionScreen
        {
            let item = try item(app)
            let request = Session.request(
                action, set: item.sets[0].id.uuidString, item: item.id.uuidString, place: place, painful: painful)
            return try Session.send(app, request, at: millis)
        }

        @Test func aRatedTestIsSavedWithItsRating() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, start) = try Self.atTheTest(in: folder)
            let logger = try Session.logger(start)
            var test = try Self.test(start)
            #expect(logger.controls == "test" && logger.timerStartedMillis == nil && logger.testBest == nil)
            #expect(test.test == "hip9090" && test.label == start.live?.focus?.name && !test.timed)
            #expect(test.ratings == ["Can't", "With effort", "Mostly clean", "Clean"])
            #expect(test.rating == nil && !test.painful && !test.needsResult && !test.hasResult)
            // Its page says how it's done, in place of the sets.
            #expect(start.live?.focus?.instructions == MobilityTest.hip9090.instructions && start.live?.focus?.sets.isEmpty == true)

            // Nothing picked, nothing to save; a rating is only picked, not logged, and can be put back.
            let revision = start.status.revision
            let file = try Data(contentsOf: Session.liveFile(folder))
            try Self.send(app, "testSave")
            #expect(try Self.item(app).mobility == nil)
            test = try Self.test(try Self.send(app, "testRate", place: 3))
            #expect(test.rating == 3 && test.hasResult)
            test = try Self.test(try Self.send(app, "testRate"))
            #expect(test.rating == nil && !test.hasResult)
            var screen = try Self.send(app, "testRate", place: 2)
            #expect(try screen.status.revision == revision && Data(contentsOf: Session.liveFile(folder)) == file)

            screen = try Self.send(app, "testSave", at: Session.at(20))
            let result = try #require(try Self.item(app).mobility)
            #expect(result.test == .hip9090 && result.value == 2 && !result.painful && result.day == app.live?.plan.day)
            #expect(try Self.item(app).isDone && screen.live?.dock.logger?.setID != logger.setID)
            #expect(screen.status.revision == revision + 1)
            // Tapped twice, the second is about a set that's no longer in front.
            screen = try Self.send(app, "testSave", at: Session.at(21))
            #expect(try Self.item(app).mobility == result && screen.status.revision == revision + 1)
        }

        @Test func aRatingThatIsntOneIsRefused() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, _) = try Self.atTheTest(in: folder)
            for place in [-1, 4] {
                #expect(throws: LiftCoreError.invalidRequest("\(place) isn't a place in the test's ratings")) {
                    try Self.send(app, "testRate", place: place)
                }
            }
            #expect(throws: LiftCoreError.invalidRequest("Whether it hurt is yes or no")) { try Self.send(app, "testHurt") }
            // A clock is a hold's, and a rated test has none to start.
            #expect(try Self.test(try Self.send(app, "testStart")).holdStartedMillis == nil)
        }

        @Test func aHoldRunsFromItsStartAndCountsToAMinute() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, start) = try Self.atTheTest(in: folder, hold: true)
            var test = try Self.test(start)
            #expect(test.test == "deepSquatHold" && test.timed && test.ratings.isEmpty)
            #expect(test.holdStartedMillis == nil && test.holdEndsAtMillis == nil && test.heldSeconds == nil && !test.hasResult)
            // A rating is a rated test's.
            #expect(try Self.test(try Self.send(app, "testRate", place: 1)).rating == nil)

            let started = Session.at(10)
            test = try Self.test(try Self.send(app, "testStart", at: started))
            #expect(test.holdStartedMillis == started && test.holdEndsAtMillis == started + 60_000 && test.heldSeconds == nil)
            // Started once: the second tap of a double one doesn't set it back.
            test = try Self.test(try Self.send(app, "testStart", at: started + 300))
            #expect(test.holdStartedMillis == started)
            test = try Self.test(try Self.send(app, "testStop", at: started + 20_900))
            #expect(test.heldSeconds == 20 && test.holdEndsAtMillis == nil && test.hasResult)
            // Stopped once too.
            #expect(try Self.test(try Self.send(app, "testStop", at: started + 40_000)).heldSeconds == 20)

            // Again, and the phone asleep past the minute: the clock is where it was, and stopped late it's the hold it would have been.
            let again = started + 60_000
            test = try Self.test(try Self.send(app, "testStart", at: again))
            #expect(test.holdStartedMillis == again && test.heldSeconds == nil && !test.hasResult)
            test = try Self.test(try Session.send(app, Session.request("show"), at: again + 300_000))
            #expect(test.holdStartedMillis == again && test.heldSeconds == nil)
            test = try Self.test(try Self.send(app, "testStop", at: again + 300_000))
            #expect(test.heldSeconds == 60)
            try Self.send(app, "testSave", at: again + 301_000)
            #expect(try Self.item(app).mobility?.value == 60 && Self.item(app).sets[0].logged?.seconds == 60)
        }

        @Test func aPainfulTestNeedsAResultToKeepThePainWith() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, start) = try Self.atTheTest(in: folder, hold: true)
            let id = try #require(start.live?.id)
            var test = try Self.test(try Self.send(app, "testHurt", painful: true))
            #expect(test.painful && test.needsResult && !test.hasResult)
            // Set, not flipped: the same answer twice is the same answer.
            #expect(try Self.test(try Self.send(app, "testHurt", painful: true)).painful)
            try Self.send(app, "testSave")
            #expect(try Self.item(app).mobility == nil)
            // Not even a second held is a result.
            try Self.send(app, "testStart", at: Session.at(20))
            test = try Self.test(try Self.send(app, "testStop", at: Session.at(20) + 400))
            #expect(test.heldSeconds == 0 && test.painful && !test.needsResult && test.hasResult)
            try Self.send(app, "testSave", at: Session.at(22))
            #expect(try Self.item(app).mobility?.words == "0 s · it hurt")

            #expect(try Session.finish(app, id, at: Session.at(60)).summaryID == id)
            let kept = try #require(try Session.records(app).first { $0.id.uuidString == id }).tests
            #expect(kept.map(\.test) == [.deepSquatHold] && kept.map(\.value) == [0] && kept.map(\.painful) == [true])
        }

        /// "Take it again", from the finished test's page with the session gone on to the next drill.
        @Test func aSavedTestIsTakenAgainFromItsPage() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, start) = try Self.atTheTest(in: folder)
            let id = try Self.item(app).id.uuidString
            #expect(start.live?.look == nil)
            try Self.send(app, "testRate", place: 3)
            try Self.send(app, "testHurt", painful: true)
            var screen = try Self.send(app, "testSave", at: Session.at(20))
            let first = try #require(try Self.item(app).mobility)
            // The drill after it is done, and the one after that is up.
            let drill = try Session.logger(screen)
            #expect(drill.controls == "timed" && drill.test == nil)
            screen = try Session.send(app, Session.request("logTimed", set: drill.setID), at: Session.at(60))
            let revision = screen.status.revision

            screen = try Session.send(app, Session.request("look", look: id), at: Session.at(61))
            let offer = try #require(screen.live?.look?.doNow)
            #expect(offer.retake && !offer.offered && offer.words == "Done: Clean · it hurt.")
            #expect(screen.live?.focus?.instructions == MobilityTest.hip9090.instructions)
            screen = try Session.send(app, Session.request("retakeTest", item: id, look: id), at: Session.at(62))
            // In front with nothing picked, its result gone and the drill's kept.
            #expect(screen.live?.look == nil && screen.live?.focus?.itemID == id && screen.status.revision == revision + 1)
            let test = try Self.test(screen)
            #expect(test.rating == nil && !test.painful)
            #expect(try Self.item(app).mobility == nil && Session.loggedSets(app).count == 1)
            screen = try Session.send(app, Session.request("retakeTest", item: id), at: Session.at(63))
            #expect(screen.status.revision == revision + 1)

            try Self.send(app, "testRate", place: 1, at: Session.at(64))
            try Self.send(app, "testSave", at: Session.at(65))
            let second = try #require(try Self.item(app).mobility)
            #expect(second.id == first.id && second.value == 1 && !second.painful)
            #expect(try Tools.session(app).items.compactMap(\.mobility).count == 1)
        }

        @Test func onlyATestThatIsSavedIsTakenAgain() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, start) = try Self.atTheTest(in: folder)
            let items = try Tools.session(app).items.map(\.id.uuidString)
            #expect(try Session.send(app, Session.request("look", look: items[0])).live?.look?.doNow?.retake == false)
            for item in items {
                #expect(try Session.send(app, Session.request("retakeTest", item: item)).status.revision == start.status.revision)
            }
            #expect(throws: LiftCoreError.invalidRequest("An action on an exercise names it")) {
                try Session.send(app, Session.request("retakeTest"))
            }
        }

        /// The last thing in the session: Undo is in the dock then, and finds what was saved.
        @Test func aTestTheSessionEndsOnIsTakenBackAsItWas() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, start) = try Self.atTheTest(in: folder, hold: true)
            let id = try #require(start.live?.id)
            let index = try #require(app.live?.items.firstIndex { $0.mobilityTest != nil })
            app.live?.items.removeSubrange((index + 1)...)
            try Self.send(app, "testStart", at: Session.at(10))
            try Self.send(app, "testStop", at: Session.at(45))
            try Self.send(app, "testHurt", painful: true)
            var screen = try Self.send(app, "testSave", at: Session.at(50))
            #expect(screen.live?.dock.kind == "done" && screen.live?.dock.undo?.undoable == true)
            let revision = screen.status.revision
            #expect(try Self.send(app, "testSave", at: Session.at(51)).status.revision == revision)

            screen = try Session.send(app, Session.request("undo"), at: Session.at(52))
            let test = try Self.test(screen)
            #expect(test.heldSeconds == 35 && test.painful && test.hasResult && test.holdStartedMillis == Session.at(10))
            #expect(try Self.item(app).mobility == nil)
            screen = try Self.send(app, "testSave", at: Session.at(53))
            #expect(screen.live?.dock.kind == "done")
            for _ in 0..<2 { #expect(try Session.finish(app, id, at: Session.at(60)).summaryID == id) }
            let record = try #require(try Session.records(app).first { $0.id.uuidString == id })
            #expect(record.tests.map(\.value) == [35] && record.tests.map(\.painful) == [true])
        }

        /// What isn't saved is the handle's, as the sauna's timer is: a new one starts the test again, and has what was saved.
        @Test func aNewHandleHasTheResultAndNotTheClock() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, _) = try Self.atTheTest(in: folder, hold: true)
            try Self.send(app, "testStart", at: Session.at(10))
            var reopened = try Session.openApp(folder)
            var screen = try Session.send(reopened, Session.request("show"), at: Session.at(20))
            if screen.live?.dock.kind == "mobility" { screen = try Session.send(reopened, Session.request("mobilityDo"), at: Session.at(20)) }
            #expect(try Self.test(screen).test == "deepSquatHold" && Self.test(screen).holdStartedMillis == nil)
            try Self.send(reopened, "testStart", at: Session.at(30))
            try Self.send(reopened, "testStop", at: Session.at(60))
            try Self.send(reopened, "testSave", at: Session.at(61))

            reopened = try Session.openApp(folder)
            screen = try Session.send(reopened, Session.request("show"), at: Session.at(70))
            #expect(try Self.item(reopened).mobility?.value == 30)
            // Undone there it's the same test, with nothing held yet.
            screen = try Session.send(reopened, Session.request("undo"), at: Session.at(71))
            #expect(try Self.test(screen).test == "deepSquatHold" && Self.test(screen).heldSeconds == nil)
        }

        @Test func theHeadingSaysWhatCountsLately() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (_, screen) = try Self.atTheTest(in: folder) { first in
                let end = Date(timeIntervalSince1970: Double(Session.monday) / 1000 - 3 * 86_400)
                var record = SessionRecord(
                    id: UUID(), start: end.addingTimeInterval(-3600), end: end, title: "Earlier", mesocycleID: nil, dayID: nil, planned: true,
                    deload: false, exercises: [], conditioning: [], mobility: [], feedback: nil, device: "Android", averageHeartRate: nil,
                    timeZoneID: "Europe/Oslo", updatedAt: end)
                record.mobilityTests = MobilityTestResults([
                    MobilityResult(test: .hip9090, day: Day(year: 2026, month: 10, day: 16), value: 2)
                ])
                try first.database.save([record])
            }
            #expect(try Session.logger(screen).testBest == "Mostly clean")
        }
    }
}
