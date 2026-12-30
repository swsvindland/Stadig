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
    /// The live session through the bridge, over a `LiftApp` set up as `TodayScreenTests` sets one up (4 days, 60 minutes, Monday
    /// 2026-10-19, Oslo) with its live file beside the store: start, the dock, the file, finish. Its plan, Upper A, runs bench press,
    /// row and overhead press (each two warm-ups and three sets to find the weight on) and then conditioning, which Task 6 logs:
    /// the tests that run a whole session skip that last exercise in the session itself.
    @Suite("The live session")
    struct LiveSessionTests {
        static let oslo = TodayScreenTests.oslo
        /// Monday 2026-10-19 10:00 UTC, which is noon in Oslo.
        static let monday = TodayScreenTests.monday

        static func request(
            _ action: String, set: String? = nil, item: String? = nil, rating: String? = nil, reps: Int? = nil, step: Int? = nil,
            text: String? = nil, minutes: Int? = nil, draft: String? = nil, part: Int? = nil, exercise: String? = nil, field: String? = nil,
            place: Int? = nil, painful: Bool? = nil, look: String? = nil, session: String? = nil, tapped: Int64? = nil
        ) -> SessionRequest {
            SessionRequest(
                action: action, itemID: item, setID: set, sessionID: session, minutes: minutes, rating: rating, reps: reps, step: step, text: text,
                draft: draft, part: part, exerciseID: exercise, field: field, place: place, painful: painful, look: look, tappedMillis: tapped)
        }

        /// Throwing away the session that's running.
        static func discard(_ app: LiftApp) -> SessionRequest { request("discard", session: app.live?.id.uuidString) }

        @discardableResult
        static func send(_ app: LiftApp, _ request: SessionRequest, at millis: Int64 = monday, zone: String = oslo) throws -> LiveSessionScreen {
            try JSONDecoder().decode(
                LiveSessionScreen.self,
                from: Data(app.sessionJSON(requestJSON: BridgeJSON.string(request), nowMillis: millis, zoneID: zone).utf8))
        }

        /// A moment `seconds` after the Monday's noon.
        static func at(_ seconds: Int) -> Int64 { monday + Int64(seconds) * 1000 }

        static func logger(_ screen: LiveSessionScreen) throws -> LoggerView { try #require(screen.live?.dock.logger) }

        static func openApp(_ folder: URL) throws -> LiftApp {
            try LiftApp(path: folder.appendingPathComponent("lift.sqlite").path, inMemory: false)
        }

        static func liveFile(_ folder: URL) -> URL { folder.appendingPathComponent(LiveSessionFile.name) }

        static func records(_ app: LiftApp) throws -> [SessionRecord] { try app.database.all(SessionRecord.self) }

        static func loggedSets(_ app: LiftApp) -> [LoggedSet] { (app.live?.items ?? []).flatMap(\.loggedSets) }

        /// Whether `body` fails with `.storage`.
        static func isStorageProblem(_ body: () throws -> Void) -> Bool {
            do {
                try body()
                return false
            } catch let error as LiftCoreError {
                if case .storage = error { return true }
                return false
            } catch {
                return false
            }
        }

        /// Runs `body` with nothing in `folder` writable, as when a phone's storage is full.
        static func withNoWrites(in folder: URL, _ body: () throws -> Void) throws {
            try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder.path)
            try #require(!FileManager.default.isWritableFile(atPath: folder.path), "The folder is still writable (running as root?)")
            try body()
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path)
        }

        /// Logs sets, skipping every rest, until the set in front is a rated one; returns that screen. `clock` is the seconds
        /// after the Monday's noon the last request was at.
        static func toRatedSet(_ app: LiftApp, from screen: LiveSessionScreen, clock: inout Int) throws -> LiveSessionScreen {
            var screen = screen
            for _ in 0..<40 {
                let dock = try #require(screen.live?.dock)
                if dock.kind == "rest" {
                    clock += 1
                    screen = try send(app, request("restSkip"), at: at(clock))
                } else if let logger = dock.logger, logger.kind != "rated" {
                    clock += 1
                    screen = try send(app, request("log", set: logger.setID), at: at(clock))
                } else {
                    return screen
                }
            }
            Issue.record("No rated set came up")
            return screen
        }

        /// Logs every set the session has left at what it asks, rated Just right, skipping each rest, until the dock is done.
        static func logEverything(_ app: LiftApp, from screen: LiveSessionScreen, clock: inout Int) throws -> LiveSessionScreen {
            var screen = screen
            for _ in 0..<80 {
                let dock = try #require(screen.live?.dock)
                clock += 1
                switch dock.kind {
                case "done":
                    return screen
                case "rest":
                    screen = try send(app, request("restSkip"), at: at(clock))
                case "logger":
                    let logger = try #require(dock.logger)
                    if logger.controls == "timed" {
                        screen = try send(app, request("logTimed", set: logger.setID), at: at(clock))
                    } else {
                        screen = try send(
                            app, request("log", set: logger.setID, rating: logger.kind == "rated" ? "orange" : nil), at: at(clock))
                    }
                default:
                    Issue.record("A dock of \(dock.kind)")
                    return screen
                }
            }
            Issue.record("The session didn't finish")
            return screen
        }

        /// A started session without its conditioning exercise (Task 6 logs it), over a folder's own store.
        static func started(in folder: URL) throws -> (app: LiftApp, screen: LiveSessionScreen) {
            let app = try TodayScreenTests.seeded(in: folder)
            var screen = try send(app, request("start"), at: at(0))
            app.live?.items.remove(at: 3)
            screen = try send(app, request("show"), at: at(0))
            return (app, screen)
        }

        /// A session with its first set logged ten seconds in, and its file as it was then: put back, it's one that stayed.
        static func logged(in folder: URL) throws -> (app: LiftApp, id: String, file: Data) {
            let (app, start) = try started(in: folder)
            _ = try send(app, request("log", set: try logger(start).setID), at: at(10))
            return (app, try #require(start.live?.id), try Data(contentsOf: liveFile(folder)))
        }

        /// `tapped` is when Finish was tapped, where that isn't the moment it's sent.
        static func finish(_ app: LiftApp, _ id: String, at millis: Int64, tapped: Int64? = nil, zone: String = oslo) throws -> FinishResult {
            let request = FinishRequest(sessionID: id, energy: 4, soreness: 1, joints: ["knee"], tappedMillis: tapped ?? millis)
            return try JSONDecoder().decode(
                FinishResult.self,
                from: Data(app.finishSession(requestJSON: BridgeJSON.string(request), nowMillis: millis, zoneID: zone).utf8))
        }

        // MARK: Start

        @Test func startingPlansToday() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            let screen = try Self.send(app, Self.request("start"))
            let snapshot = try #require(app.read?.snapshot)
            let plan = try #require(snapshot.plan())
            let live = try #require(screen.live)
            #expect(live.title == plan.title)
            #expect(live.exercises == plan.items.count)
            #expect(live.exercises == 4)
            #expect(screen.live?.dock.kind == "logger")
            #expect(FileManager.default.fileExists(atPath: Self.liveFile(folder).path))
            #expect(app.live?.device == "Android")
            #expect(app.live?.startedAt == Date(timeIntervalSince1970: Double(Self.monday) / 1000))
        }

        @Test func startingTwiceKeepsOneSession() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            let first = try Self.send(app, Self.request("start"), at: Self.at(0))
            let second = try Self.send(app, Self.request("start"), at: Self.at(60))
            #expect(first.live?.id == second.live?.id)
            #expect(second.live?.startedMillis == Self.monday)
            // The second start changed nothing, so it wrote nothing either.
            #expect(second.status.revision == first.status.revision)
        }

        @Test func shortOnTimeStartsTheShorterPlan() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            let screen = try Self.send(app, Self.request("start", minutes: 30))
            let snapshot = try #require(app.read?.snapshot)
            let short = try #require(snapshot.plan(minutes: 30))
            let full = try #require(snapshot.plan())
            #expect(screen.live?.exercises == short.items.count)
            #expect(short.items.count == 3 && full.items.count == 4)
            #expect(app.live?.plan.estimatedMinutes == short.estimatedMinutes)
        }

        @Test func aStartNeedsASessionLengthThatMakesOne() throws {
            let app = try LiftApp(path: "", inMemory: true)
            _ = try LiftAppTests.finish(app, TodayScreenTests.answers, nowMillis: Self.monday)
            for minutes in [0, -5, 601] {
                #expect(throws: LiftCoreError.invalidRequest("A session isn't that many minutes")) {
                    try Self.send(app, Self.request("start", minutes: minutes))
                }
            }
            #expect(app.live == nil)
            #expect(try Self.send(app, Self.request("start", minutes: 600)).live != nil)
        }

        @Test func beforeOnboardingThereIsNoSessionToStart() throws {
            let app = try LiftApp(path: "", inMemory: true)
            let screen = try Self.send(app, Self.request("show"))
            #expect(screen.live == nil && screen.status.onboarded == false)
            #expect(throws: LiftCoreError.storage("No profile to run a session from")) { try Self.send(app, Self.request("start")) }
        }

        @Test func anUnknownActionIsRefused() throws {
            let app = try LiftApp(path: "", inMemory: true)
            #expect(throws: LiftCoreError.invalidRequest("Unknown session action 'dance'")) { try Self.send(app, Self.request("dance")) }
        }

        // MARK: The dock

        @Test func aRatingLogsTheDraftAndStartsTheRest() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            var clock = 0
            var screen = try Self.send(app, Self.request("start"), at: Self.at(0))
            screen = try Self.toRatedSet(app, from: screen, clock: &clock)
            let set = try Self.logger(screen)
            #expect(set.kind == "rated" && set.header.label == "pickWeight")
            // The numbers changed in the dock are what is logged.
            screen = try Self.send(app, Self.request("load", set: set.setID, step: 1), at: Self.at(clock + 1))
            screen = try Self.send(app, Self.request("reps", set: set.setID, step: 1), at: Self.at(clock + 2))
            let draft = try Self.logger(screen)
            #expect(draft.reps == set.reps + 1)
            #expect(draft.load?.amount == 45)
            screen = try Self.send(app, Self.request("log", set: set.setID, rating: "orange"), at: Self.at(clock + 3))
            #expect(screen.live?.dock.kind == "rest")
            let logged = try #require(screen.live?.dock.rest?.logged)
            #expect(logged.number == 1 && logged.rating == "orange" && logged.ratingLabel == "Just right" && logged.undoes == set.setID)
            let saved = try #require(Self.loggedSets(app).last)
            #expect(saved.reps == draft.reps && saved.loadKg == 45 && saved.rating == .orange)
            #expect(saved.date == Date(timeIntervalSince1970: Double(Self.at(clock + 3)) / 1000))
        }

        @Test func aRatedSetNeedsARatingThatExists() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            var clock = 0
            var screen = try Self.send(app, Self.request("start"), at: Self.at(0))
            screen = try Self.toRatedSet(app, from: screen, clock: &clock)
            let id = try Self.logger(screen).setID
            #expect(throws: LiftCoreError.unknownRating("purple")) { try Self.send(app, Self.request("log", set: id, rating: "purple")) }
            #expect(throws: LiftCoreError.invalidRequest("A set that is rated needs a rating")) { try Self.send(app, Self.request("log", set: id)) }
            #expect(throws: LiftCoreError.invalidRequest("A set isn't that many reps")) {
                try Self.send(app, Self.request("log", set: id, rating: "red", reps: -1))
            }
            #expect(Self.loggedSets(app).count == 2)
        }

        @Test func aDoubleTapLogsOnce() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            let first = try Self.logger(try Self.send(app, Self.request("start"), at: Self.at(0)))
            let one = try Self.send(app, Self.request("log", set: first.setID), at: Self.at(1))
            let two = try Self.send(app, Self.request("log", set: first.setID), at: Self.at(1))
            #expect(Self.loggedSets(app).count == 1)
            #expect(one.live?.dock.kind == "rest" && two.live?.dock.kind == "rest")
            #expect(two.status.revision == one.status.revision)
        }

        @Test func theLoggerCarriesWhetherTheCompactLayoutTitlesItsSteppers() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            let first = try Self.logger(try Self.send(app, Self.request("start"), at: Self.at(0)))
            // The first set is a barbell lift (the plain bar) and not a rep-out: the phone says neither title.
            #expect(first.load != nil && first.compactLoadTitle == false && first.compactRepsTitle == false)
        }

        @Test func aStepUsesTheGymsSteps() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            var screen = try Self.send(app, Self.request("start"), at: Self.at(0))
            let id = try Self.logger(screen).setID
            #expect(try Self.logger(screen).load?.amount == 20)
            // A barbell goes from the empty bar to the first plates, not by a kilogram.
            screen = try Self.send(app, Self.request("load", set: id, step: 1), at: Self.at(1))
            #expect(try Self.logger(screen).load?.amount == 22.5)
            #expect(try Self.logger(screen).platesPerSide == [1.25])
            screen = try Self.send(app, Self.request("load", set: id, step: -1), at: Self.at(2))
            #expect(try Self.logger(screen).load?.amount == 20)
            screen = try Self.send(app, Self.request("reps", set: id, step: -1), at: Self.at(3))
            #expect(try Self.logger(screen).reps == 4)
            screen = try Self.send(app, Self.request("reps", set: id, step: 1), at: Self.at(4))
            #expect(try Self.logger(screen).reps == 5)
        }

        @Test func aStepIsMinusOrPlusOne() throws {
            let app = try LiftApp(path: "", inMemory: true)
            _ = try LiftAppTests.finish(app, TodayScreenTests.answers, nowMillis: Self.monday)
            let id = try Self.logger(try Self.send(app, Self.request("start"))).setID
            for step in [0, 2] {
                #expect(throws: LiftCoreError.invalidRequest("A step is -1 or 1")) {
                    try Self.send(app, Self.request("load", set: id, step: step))
                }
            }
            #expect(throws: LiftCoreError.invalidRequest("A step is missing")) { try Self.send(app, Self.request("reps", set: id)) }
        }

        @Test func repsStopAtNothing() throws {
            let app = try LiftApp(path: "", inMemory: true)
            _ = try LiftAppTests.finish(app, TodayScreenTests.answers, nowMillis: Self.monday)
            let id = try Self.logger(try Self.send(app, Self.request("start"))).setID
            var screen = LiveSessionScreen(
                status: AppStatus(onboarded: true, revision: 0, summary: nil, today: ""), live: nil, ended: nil, edit: nil)
            for _ in 0..<7 { screen = try Self.send(app, Self.request("reps", set: id, step: -1)) }
            #expect(try Self.logger(screen).reps == 0)
            screen = try Self.send(app, Self.request("typeReps", set: id, text: "100"))
            #expect(try Self.logger(screen).reps == 100)
            screen = try Self.send(app, Self.request("typeReps", set: id, text: "250"))
            #expect(try Self.logger(screen).reps == 100)
            #expect(try Self.logger(screen).refused == [])
            screen = try Self.send(app, Self.request("typeReps", set: id, text: "1,2"))
            #expect(try Self.logger(screen).refused == [RefusedNumber(number: "reps", part: nil)] && Self.logger(screen).reps == 100)
        }

        @Test func aTypedLoadReadsTheSameInEveryLocale() throws {
            let app = try LiftApp(path: "", inMemory: true)
            _ = try LiftAppTests.finish(app, TodayScreenTests.answers, nowMillis: Self.monday)
            let id = try Self.logger(try Self.send(app, Self.request("start"))).setID
            for typed in ["82,5", "82.5", "٨٢٫٥", " 82,5 "] {
                // Back to a load that isn't 82.5 between them, so each one is seen to change it.
                var screen = try Self.send(app, Self.request("typeLoad", set: id, text: "50"))
                #expect(try Self.logger(screen).load?.amount == 50)
                screen = try Self.send(app, Self.request("typeLoad", set: id, text: typed))
                #expect(try Self.logger(screen).load?.amount == 82.5, "\(typed)")
                #expect(try Self.logger(screen).refused == [], "\(typed)")
            }
            #expect(try Self.send(app, Self.request("show")).live?.dock.logger?.load?.amount == 82.5)
        }

        @Test func aTypedLoadInPoundsIsKeptToAHundredthOfAPound() throws {
            let app = try LiftApp(path: "", inMemory: true)
            var answers = TodayScreenTests.answers
            answers.weightUnit = "lb"
            answers.lengthUnit = "inch"
            _ = try LiftAppTests.finish(app, answers, nowMillis: Self.monday)
            let id = try Self.logger(try Self.send(app, Self.request("start"))).setID
            let screen = try Self.send(app, Self.request("typeLoad", set: id, text: "185,5"))
            #expect(try Self.logger(screen).load == LoadView(kind: .external, amount: 185.5, unit: "lb"))
            #expect(abs(app.draft.loadKg - 84.14) < 0.005)
            #expect(try Self.logger(screen).plateUnit == "lb")
        }

        @Test func aRefusedLoadKeepsTheDraft() throws {
            let app = try LiftApp(path: "", inMemory: true)
            _ = try LiftAppTests.finish(app, TodayScreenTests.answers, nowMillis: Self.monday)
            let id = try Self.logger(try Self.send(app, Self.request("start"))).setID
            var screen = try Self.send(app, Self.request("typeLoad", set: id, text: "60"))
            #expect(try Self.logger(screen).load?.amount == 60 && Self.logger(screen).refused == [])
            let refused = [RefusedNumber(number: "load", part: nil)]
            for typed in ["82,5,0", "1e2", "10000", "1501", "", "kg", "-5", "8 2"] {
                screen = try Self.send(app, Self.request("typeLoad", set: id, text: typed))
                #expect(try Self.logger(screen).refused == refused, "\(typed)")
                #expect(try Self.logger(screen).load?.amount == 60, "\(typed)")
            }
            // The most a gym makes is taken, and one past it isn't.
            screen = try Self.send(app, Self.request("typeLoad", set: id, text: "1500"))
            #expect(try Self.logger(screen).refused == [] && Self.logger(screen).load?.amount == 1500)
            screen = try Self.send(app, Self.request("typeLoad", set: id, text: "1500.01"))
            #expect(try Self.logger(screen).refused == refused && Self.logger(screen).load?.amount == 1500)
            // It stays said, for a page made again as for a rest that ends, until the number is stepped or typed again.
            #expect(try Self.logger(try Self.send(app, Self.request("show"))).refused == refused)
            #expect(try Self.logger(try Self.send(app, Self.request("load", set: id, step: -1))).refused == [])
        }

        @Test func aMissedSetLogsThePickedReps() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            var clock = 0
            var screen = try Self.send(app, Self.request("start"), at: Self.at(0))
            screen = try Self.toRatedSet(app, from: screen, clock: &clock)
            let set = try Self.logger(screen)
            #expect(set.reps == 5 && set.missed == [4, 3, 2, 1, 0])
            screen = try Self.send(app, Self.request("log", set: set.setID, rating: "red", reps: 2), at: Self.at(clock + 1))
            let saved = try #require(Self.loggedSets(app).last)
            #expect(saved.reps == 2 && saved.rating == .red)
            #expect(screen.live?.dock.rest?.logged?.rating == "red")
        }

        @Test func theMissedPicksStopSixUnderTheTargetOrAtNothing() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            _ = try Self.send(app, Self.request("start"), at: Self.at(0))
            // The overhead press asks 8 reps: six picks, the lowest 2. The bench press's 5 has all five down to 0.
            app.live?.skip(item: 0, now: Date(timeIntervalSince1970: Double(Self.at(0)) / 1000))
            app.live?.skip(item: 1, now: Date(timeIntervalSince1970: Double(Self.at(0)) / 1000))
            var clock = 0
            let screen = try Self.toRatedSet(app, from: try Self.send(app, Self.request("show"), at: Self.at(0)), clock: &clock)
            let eight = try Self.logger(screen)
            #expect(eight.reps == 8 && eight.missed == [7, 6, 5, 4, 3, 2])
        }

        @Test func undoOpensTheSetWithItsNumbers() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            var screen = try Self.send(app, Self.request("start"), at: Self.at(0))
            let first = try Self.logger(screen)
            screen = try Self.send(app, Self.request("load", set: first.setID, step: 1), at: Self.at(1))
            screen = try Self.send(app, Self.request("reps", set: first.setID, step: 1), at: Self.at(2))
            screen = try Self.send(app, Self.request("log", set: first.setID), at: Self.at(3))
            #expect(screen.live?.dock.kind == "rest")
            let before = screen.status.revision
            screen = try Self.send(app, Self.request("undo", set: first.setID), at: Self.at(4))
            let again = try Self.logger(screen)
            #expect(again.setID == first.setID)
            #expect(again.load?.amount == 22.5 && again.reps == 6)
            #expect(Self.loggedSets(app).isEmpty)
            #expect(screen.status.revision > before)
            // Logging it again is one tap, and logs what it was logged with.
            _ = try Self.send(app, Self.request("log", set: first.setID), at: Self.at(5))
            let saved = try #require(Self.loggedSets(app).first)
            #expect(saved.loadKg == 22.5 && saved.reps == 6)
        }

        @Test func undoOnlyTakesBackTheSetItIsAskedAbout() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            let first = try Self.logger(try Self.send(app, Self.request("start"), at: Self.at(0)))
            _ = try Self.send(app, Self.request("log", set: first.setID), at: Self.at(1))
            let screen = try Self.send(app, Self.request("undo", set: "00000000-0000-0000-0000-000000000000"), at: Self.at(2))
            #expect(screen.live?.dock.kind == "rest" && Self.loggedSets(app).count == 1)
        }

        @Test func aRequestAboutASetNotInFrontChangesNothing() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            let start = try Self.send(app, Self.request("start"), at: Self.at(0))
            let stranger = "00000000-0000-0000-0000-000000000000"
            for action in ["load", "reps", "log", "typeLoad", "typeReps", "startTimer", "logTimed"] {
                let screen = try Self.send(app, Self.request(action, set: stranger, rating: "red", step: 1, text: "70"), at: Self.at(1))
                #expect(screen.live == start.live, "\(action)")
                #expect(screen.status.revision == start.status.revision, "\(action)")
            }
            #expect(Self.loggedSets(app).isEmpty)
            // And a request with no set at all is about none.
            #expect(try Self.send(app, Self.request("log"), at: Self.at(1)).live == start.live)
        }

        @Test func aRestRunsOutOnItsOwn() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            let first = try Self.logger(try Self.send(app, Self.request("start"), at: Self.at(0)))
            let rest = try #require(try Self.send(app, Self.request("log", set: first.setID), at: Self.at(10)).live?.dock.rest)
            #expect(rest.startedMillis == Self.at(10))
            let ends = rest.endsAtMillis
            #expect(ends - rest.startedMillis == 45_000)
            #expect(try Self.send(app, Self.request("show"), at: ends - 1).live?.dock.kind == "rest")
            let after = try Self.send(app, Self.request("show"), at: ends)
            #expect(after.live?.dock.kind == "logger")
            // The session keeps the rest until the next set is logged, and the next set is in front.
            #expect(try Self.logger(after).header.number == 2)
            #expect(app.live?.rest != nil)
        }

        @Test func minusFifteenTakesFifteenSecondsOff() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            var clock = 0
            var screen = try Self.send(app, Self.request("start"), at: Self.at(0))
            screen = try Self.toRatedSet(app, from: screen, clock: &clock)
            let set = try Self.logger(screen)
            let logged = Self.at(clock + 1)
            let rest = try #require(try Self.send(app, Self.request("log", set: set.setID, rating: "orange"), at: logged).live?.dock.rest)
            let ends = rest.endsAtMillis
            #expect(ends > logged + 60_000)
            // Fifteen seconds off, and fifteen on.
            screen = try Self.send(app, Self.request("restLess"), at: logged + 1000)
            #expect(screen.live?.dock.rest?.endsAtMillis == ends - 15_000)
            screen = try Self.send(app, Self.request("restMore"), at: logged + 1000)
            #expect(screen.live?.dock.rest?.endsAtMillis == ends)
            // No clamp, as on iOS: with sixteen seconds left it takes the rest to one second from over, with fifteen it ends it...
            screen = try Self.send(app, Self.request("restLess"), at: ends - 16_000)
            #expect(screen.live?.dock.rest?.endsAtMillis == ends - 15_000)
            #expect(screen.live?.dock.kind == "rest")
            screen = try Self.send(app, Self.request("restMore"), at: ends - 16_000)
            #expect(screen.live?.dock.rest?.endsAtMillis == ends)
            screen = try Self.send(app, Self.request("restLess"), at: ends - 15_000)
            #expect(screen.live?.dock.kind == "logger")
            #expect(app.live?.activeRest(now: Date(timeIntervalSince1970: Double(ends - 15_000) / 1000)) == nil)
        }

        @Test func aRestWithUnderFifteenSecondsLeftEndsWithMinus() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            let first = try Self.logger(try Self.send(app, Self.request("start"), at: Self.at(0)))
            let rest = try #require(try Self.send(app, Self.request("log", set: first.setID), at: Self.at(10)).live?.dock.rest)
            let screen = try Self.send(app, Self.request("restLess"), at: rest.endsAtMillis - 10_000)
            #expect(screen.live?.dock.kind == "logger")
            #expect(app.live?.rest?.endsAt == Date(timeIntervalSince1970: Double(rest.endsAtMillis - 15_000) / 1000))
        }

        @Test func skippingARestMovesOn() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            let first = try Self.logger(try Self.send(app, Self.request("start"), at: Self.at(0)))
            _ = try Self.send(app, Self.request("log", set: first.setID), at: Self.at(10))
            let screen = try Self.send(app, Self.request("restSkip"), at: Self.at(12))
            #expect(screen.live?.dock.kind == "logger" && app.live?.rest == nil)
            // With no rest running, the rest's buttons do nothing.
            let revision = screen.status.revision
            for action in ["restLess", "restMore", "restSkip"] {
                #expect(try Self.send(app, Self.request(action), at: Self.at(13)).status.revision == revision, "\(action)")
            }
        }

        @Test func theRestSaysWhatIsNextAndWhatItIsUpTo() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            let first = try Self.logger(try Self.send(app, Self.request("start"), at: Self.at(0)))
            let rest = try #require(try Self.send(app, Self.request("log", set: first.setID), at: Self.at(10)).live?.dock.rest)
            #expect(rest.upNext == "Barbell Bench Press")
            #expect(
                rest.logged
                    == JustLoggedView(warmup: true, fast: false, number: 0, rating: nil, ratingLabel: nil, repOutReps: nil, undoes: first.setID))
            let next = try #require(rest.next)
            #expect(next.warmup && next.number == 2 && next.count == 2 && next.exercise == nil && next.repOut == false)
            #expect(
                next.target
                    == SetLineView(
                        kind: "load", seconds: nil, reps: 3, load: LoadView(kind: .external, amount: 42.5, unit: "kg"), parts: [], plus: false))
            #expect(next.platesPerSide == [10, 1.25] && next.plateUnit == "kg" && next.bar == 20)
        }

        // MARK: The way to an exercise's page

        /// A session whose third exercise is a drill with steps, its first the one in front.
        static func startedWithADrill(in folder: URL) throws -> (app: LiftApp, drill: String) {
            let (app, _) = try started(in: folder)
            app.live?.items[2].exerciseID = "wall-slides"
            return (app, try #require(app.live).items[2].id.uuidString)
        }

        @Test func aDrillWithStepsShowsItsStill() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, drill) = try Self.startedWithADrill(in: folder)
            let front = try #require(try Self.send(app, Self.request("show"), at: Self.at(1)).live?.focus)
            #expect(front.exerciseID == "barbell-bench-press" && front.howTo == nil)
            // Looked at, as when it's in front.
            let looked = try #require(try Self.send(app, Self.request("show", look: drill), at: Self.at(1)).live?.focus)
            #expect(looked.exerciseID == "wall-slides" && looked.howTo == "wall-slides-2")
            app.live?.items.swapAt(0, 2)
            let shown = try #require(try Self.send(app, Self.request("show"), at: Self.at(2)).live?.focus)
            #expect(shown.itemID == drill && shown.howTo == "wall-slides-2")
        }

        @Test func noStillWhileResting() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, drill) = try Self.startedWithADrill(in: folder)
            let first = try Self.logger(try Self.send(app, Self.request("show"), at: Self.at(1)))
            #expect(try Self.send(app, Self.request("log", set: first.setID), at: Self.at(10)).live?.dock.kind == "rest")
            let resting = try #require(try Self.send(app, Self.request("show", look: drill), at: Self.at(11)).live?.focus)
            #expect(resting.exerciseID == "wall-slides" && resting.howTo == nil)
            _ = try Self.send(app, Self.request("restSkip"), at: Self.at(12))
            #expect(try Self.send(app, Self.request("show", look: drill), at: Self.at(13)).live?.focus?.howTo == "wall-slides-2")
        }

        @Test func theFillerCarriesItsId() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, screen) = try Self.started(in: folder)
            _ = try Self.send(app, Self.request("log", set: try Self.logger(screen).setID), at: Self.at(10))
            app.live?.rest?.filler = "wall-slides"
            let rest = try #require(try Self.send(app, Self.request("show"), at: Self.at(11)).live?.dock.rest)
            #expect(rest.fillerID == "wall-slides" && rest.filler == app.catalog.resolve("wall-slides").name)
            app.live?.rest?.filler = nil
            let bare = try #require(try Self.send(app, Self.request("show"), at: Self.at(12)).live?.dock.rest)
            #expect(bare.fillerID == nil && bare.filler == nil)
        }

        @Test func everyRowNamesItsExercise() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, _) = try Self.startedWithADrill(in: folder)
            func rows() throws -> [OtherRow] {
                let rows = try #require(try Self.send(app, Self.request("show"), at: Self.at(1)).live).others
                #expect(rows.map(\.exerciseID) == app.live?.items.map(\.exerciseID))
                #expect(rows.map(\.name) == rows.map { app.catalog.resolve($0.exerciseID).name })
                return rows
            }
            #expect(try rows().last?.exerciseID == "wall-slides")
            // Two that take turns are a row each.
            app.live?.items[0].plan.supersetGroup = 7
            app.live?.items[1].plan.supersetGroup = 7
            #expect(try rows().count == app.live?.items.count)
            // One swapped names what it's done as, not what was planned.
            let item = try #require(app.live?.items[1])
            let options = try #require(try LiftCoreSuites.LiveSessionToolsTests.swapOptions(app, item: item.id.uuidString).options.first)
            _ = try Self.send(app, Self.request("swap", item: item.id.uuidString, exercise: options.exerciseID), at: Self.at(1))
            #expect(try rows()[1].exerciseID == options.exerciseID && options.exerciseID != item.exerciseID)
        }

        // MARK: Mobility

        @Test func mobilityIsAskedThenDoIt() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            var answers = TodayScreenTests.answers
            answers.rooms = ["sauna"]
            answers.minutesPerSession = 60
            let app = try TodayScreenTests.seeded(in: folder, answers: answers)
            let moment = Self.at(0)
            _ = try Self.send(app, Self.request("start"), at: moment)
            try Self.reachMobility(app, at: moment)
            let screen = try Self.send(app, Self.request("show"), at: moment)
            #expect(screen.live?.dock.kind == "mobility")
            let words = try #require(screen.live?.dock.mobility)
            #expect(words.hasPrefix("You're at 0:55. Mobility is about "))
            #expect(words == app.live?.mobilityPromptText(now: Date(timeIntervalSince1970: Double(moment) / 1000)))
            // The clock in the words moves, the question stays: it was settled when mobility was reached.
            let later = try Self.send(app, Self.request("show"), at: moment + 5 * 60_000)
            #expect(later.live?.dock.mobility?.hasPrefix("You're at 1:00.") == true)
            let done = try Self.send(app, Self.request("mobilityDo"), at: moment + 1000)
            #expect(done.live?.dock.kind == "logger")
            // Mobility begins with its test, and its drills come after.
            #expect(try Self.logger(done).controls == "test")
            #expect(app.live?.mobilityBegun == false)
        }

        @Test func mobilitySkipSkipsTheBlock() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            var answers = TodayScreenTests.answers
            answers.rooms = ["sauna"]
            answers.minutesPerSession = 60
            let app = try TodayScreenTests.seeded(in: folder, answers: answers)
            let moment = Self.at(0)
            _ = try Self.send(app, Self.request("start"), at: moment)
            try Self.reachMobility(app, at: moment)
            let before = try Self.send(app, Self.request("show"), at: moment)
            let screen = try Self.send(app, Self.request("mobilitySkip"), at: moment + 1000)
            let live = try #require(app.live)
            #expect(live.items.filter { $0.plan.block == .cooldown }.allSatisfy { $0.skipped })
            #expect(screen.status.revision > before.status.revision)
            // On to the sauna, which has its own controls (Task 6).
            #expect(try Self.logger(screen).controls == "heat")
            // Only asked once: with no question, the answers do nothing.
            #expect(try Self.send(app, Self.request("mobilitySkip"), at: moment + 2000).status.revision == screen.status.revision)
        }

        /// The session moved on to its mobility block with the clock 55 minutes in: the question is asked
        /// (`SampleLifter.advance(to: .mobility)`, as `-sessionAt mobility` does), and the app notes where it was reached.
        static func reachMobility(_ app: LiftApp, at millis: Int64) throws {
            let snapshot = try #require(app.read?.snapshot)
            let environment = try #require(snapshot.environment())
            var live = try #require(app.live)
            SampleLifter.advance(
                &live, to: .mobility, environment: environment, catalog: snapshot.catalog, startingLoad: { _, _, _, _ in 20 },
                now: Date(timeIntervalSince1970: Double(millis) / 1000))
            app.live = live
            app.mobility.note(live)
        }

        // MARK: Done

        @Test func everySetDoneOffersUndoAndFinish() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, start) = try Self.started(in: folder)
            var clock = 0
            let screen = try Self.logEverything(app, from: start, clock: &clock)
            #expect(screen.live?.dock.kind == "done")
            let undo = try #require(screen.live?.dock.undo)
            #expect(undo.undoes != nil && undo.warmup == false && undo.number == 3 && undo.rating == "orange")
            #expect(screen.live?.exercise == nil && screen.live?.options == nil)
            // The last exercise stays in front, with every set done.
            let focus = try #require(screen.live?.focus)
            #expect(focus.name == "Overhead Press" && focus.sets.allSatisfy { $0.state == "logged" })
            #expect(screen.live?.progress == 1)
            // Undo takes the last set back, and the logger is the set again.
            let undone = try Self.send(app, Self.request("undo"), at: Self.at(clock + 1))
            #expect(undone.live?.dock.kind == "logger")
            #expect(try Self.logger(undone).header.number == 3)
        }

        // MARK: The file

        @Test func aNewHandleRestoresTheSessionAtTheSameSet() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            var clock = 0
            var screen = try Self.send(app, Self.request("start"), at: Self.at(0))
            for _ in 0..<2 {
                clock += 1
                screen = try Self.send(app, Self.request("log", set: try Self.logger(screen).setID), at: Self.at(clock))
                clock += 1
                screen = try Self.send(app, Self.request("restSkip"), at: Self.at(clock))
            }
            let set = try Self.logger(screen)
            clock += 1
            screen = try Self.send(app, Self.request("load", set: set.setID, step: 1), at: Self.at(clock))
            #expect(try Self.logger(screen).load?.amount == 45)
            let id = try #require(screen.live?.id)

            // The app dies, and starts again an hour later.
            let reopened = try Self.openApp(folder)
            let again = try Self.send(reopened, Self.request("show"), at: Self.at(3600))
            #expect(again.live?.id == id)
            let restored = try Self.logger(again)
            #expect(restored.setID == set.setID)
            #expect(Self.loggedSets(reopened).count == 2)
            // The draft starts again from where its load starts: the numbers changed in the dock aren't in the file (P60).
            #expect(restored.load?.amount == 42.5)
            #expect(again.live?.focus?.sets.map(\.state) == ["now", "open", "open"])
            #expect(again.live?.focus?.warmups?.done == true)
        }

        @Test func aSessionLeftSevenHoursIsSavedAndSummarized() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            let first = try Self.send(app, Self.request("start"), at: Self.at(0))
            let id = try #require(first.live?.id)
            _ = try Self.send(app, Self.request("log", set: try Self.logger(first).setID), at: Self.at(10))
            #expect(try Self.records(app).isEmpty)

            let reopened = try Self.openApp(folder)
            let status = try LiftAppTests.status(reopened.statusJSON(nowMillis: Self.at(10 + 7 * 3600), zoneID: Self.oslo))
            #expect(status.summary == id)
            let records = try Self.records(reopened)
            #expect(records.count == 1)
            let record = try #require(records.first)
            // It ended at the last thing done in it, with no feedback, in the zone the call named.
            #expect(record.id.uuidString == id && record.end == Date(timeIntervalSince1970: Double(Self.at(10)) / 1000))
            #expect(record.feedback == nil && record.timeZoneID == Self.oslo && record.device == "Android")
            #expect(!FileManager.default.fileExists(atPath: Self.liveFile(folder).path))
            let screen = try Self.send(reopened, Self.request("show"), at: Self.at(10 + 7 * 3600))
            #expect(screen.live == nil && screen.status.summary == id)
            // The summary is read once, and then it isn't pending.
            let summary = try JSONDecoder().decode(
                SummaryScreen.self, from: Data(reopened.summaryJSON(sessionID: id, nowMillis: Self.at(10 + 7 * 3600), zoneID: Self.oslo).utf8))
            #expect(summary.id == id && summary.sets == 0 && summary.plannedSets == 9 && summary.minutes == 1)
            #expect(try Self.send(reopened, Self.request("show"), at: Self.at(10 + 7 * 3600)).status.summary == nil)
        }

        @Test func aFileThatWontGoAfterTheRecordIsSavedDoesNotStopTheAppOpening() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer {
                try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path)
                try? FileManager.default.removeItem(at: folder)
            }
            let app = try TodayScreenTests.seeded(in: folder)
            let first = try Self.send(app, Self.request("start"), at: Self.at(0))
            let id = try #require(first.live?.id)
            _ = try Self.send(app, Self.request("log", set: try Self.logger(first).setID), at: Self.at(10))
            let late = Self.at(10 + 7 * 3600)
            let reopened = try Self.openApp(folder)
            // The store is open; the folder is closed to removals before the first call that has a moment reads the file.
            try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder.path)
            try #require(!FileManager.default.isWritableFile(atPath: folder.path), "The folder is still writable (running as root?)")
            let status = try LiftAppTests.status(reopened.statusJSON(nowMillis: late, zoneID: Self.oslo))
            #expect(status.summary == id)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path)
            #expect(try Self.records(reopened).count == 1)
            #expect(FileManager.default.fileExists(atPath: Self.liveFile(folder).path))
            #expect(reopened.staleFileRemains)
            // Writable again: the next call removes it, and the record stays one.
            let screen = try Self.send(reopened, Self.request("show"), at: late)
            #expect(screen.live == nil && screen.status.summary == id)
            #expect(!FileManager.default.fileExists(atPath: Self.liveFile(folder).path))
            #expect(try Self.records(reopened).count == 1)
            #expect(reopened.staleFileRemains == false)
        }

        /// Its record was deleted while its file stayed: the deletion stands, and the app still opens.
        @Test func aSessionDeletedWhileItsFileStayedDoesNotStopTheAppOpening() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            let first = try Self.send(app, Self.request("start"), at: Self.at(0))
            let id = try #require(first.live?.id)
            _ = try Self.send(app, Self.request("log", set: try Self.logger(first).setID), at: Self.at(10))
            let file = try Data(contentsOf: Self.liveFile(folder))
            let late = Self.at(10 + 7 * 3600)
            let closing = try Self.openApp(folder)
            #expect(try LiftAppTests.status(closing.statusJSON(nowMillis: late, zoneID: Self.oslo)).summary == id)
            try closing.delete(SessionRecord.self, ids: [try #require(UUID(uuidString: id))], now: Date(timeIntervalSince1970: Double(late) / 1000))
            try file.write(to: Self.liveFile(folder))

            let reopened = try Self.openApp(folder)
            let status = try LiftAppTests.status(reopened.statusJSON(nowMillis: late, zoneID: Self.oslo))
            #expect(status.onboarded && status.summary == nil)
            #expect(try Self.records(reopened).isEmpty && !FileManager.default.fileExists(atPath: Self.liveFile(folder).path))
        }

        /// Finished, and the app was closed before the file went. The session is over with what was answered, opened again at once or late.
        @Test func aFinishedSessionWhoseFileStayedIsOver() throws {
            for later in [Self.at(601), Self.at(10 + 7 * 3600)] {
                let folder = try TodayScreenTests.makeFolder()
                defer { try? FileManager.default.removeItem(at: folder) }
                let (app, id, file) = try Self.logged(in: folder)
                #expect(try Self.finish(app, id, at: Self.at(600)).summaryID == id)
                let records = try Self.records(app)
                #expect(records.count == 1 && records.first?.feedback == SessionFeedback(soreness: 1, jointPain: [.knee], energy: 4))
                try file.write(to: Self.liveFile(folder))

                let reopened = try Self.openApp(folder)
                let screen = try Self.send(reopened, Self.request("show"), at: later)
                #expect(screen.live == nil, "Running again at \(later)")
                #expect(try Self.records(reopened) == records, "Saved again at \(later)")
                #expect(!FileManager.default.fileExists(atPath: Self.liveFile(folder).path))
                // The app was closed before the finish was answered, so its summary hasn't been seen.
                #expect(screen.ended == id && screen.status.summary == id)
                // A finish from the page as it was: the summary, with nothing saved.
                #expect(try Self.finish(reopened, id, at: later + 1000).summaryID == id)
                #expect(try Self.records(reopened) == records)
                let summary = try JSONDecoder().decode(
                    SummaryScreen.self, from: Data(reopened.summaryJSON(sessionID: id, nowMillis: later + 2000, zoneID: Self.oslo).utf8))
                #expect(summary.id == id && summary.minutes == 10 && summary.plannedSets == nil)
                #expect(try Self.send(reopened, Self.request("show"), at: later + 3000).status.summary == nil)
                let next = try Self.send(reopened, Self.request("start"), at: later + 4000)
                #expect(next.live != nil && next.live?.id != id)
            }
        }

        /// Closed late, and its file stayed then too: the record is left as it was saved, not saved again a moment newer.
        @Test func aSessionClosedLateIsClosedOnce() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (_, id, file) = try Self.logged(in: folder)
            let late = Self.at(10 + 7 * 3600)
            let closing = try Self.openApp(folder)
            #expect(try LiftAppTests.status(closing.statusJSON(nowMillis: late, zoneID: Self.oslo)).summary == id)
            let records = try Self.records(closing)
            try file.write(to: Self.liveFile(folder))

            let reopened = try Self.openApp(folder)
            #expect(try LiftAppTests.status(reopened.statusJSON(nowMillis: late + 60_000, zoneID: Self.oslo)).summary == id)
            #expect(try Self.records(reopened) == records && records.count == 1)
            #expect(!FileManager.default.fileExists(atPath: Self.liveFile(folder).path))
        }

        /// Finished and then deleted, with its file still there: nothing of it comes back, not even when the clock was set back before
        /// the finish, so that the file's last change is later than the deletion.
        @Test func aDeletedSessionsFileBringsNothingBack() throws {
            for (finished, later) in [(100, 101), (100, 10 + 7 * 3600), (5, 6), (5, 10 + 7 * 3600)] {
                let folder = try TodayScreenTests.makeFolder()
                defer { try? FileManager.default.removeItem(at: folder) }
                let (app, id, file) = try Self.logged(in: folder)
                #expect(try Self.finish(app, id, at: Self.at(finished)).summaryID == id)
                let deleted = try #require(UUID(uuidString: id))
                try app.delete(SessionRecord.self, ids: [deleted], now: Date(timeIntervalSince1970: Double(Self.at(finished)) / 1000))
                try file.write(to: Self.liveFile(folder))

                let reopened = try Self.openApp(folder)
                let screen = try Self.send(reopened, Self.request("show"), at: Self.at(later))
                #expect(screen.live == nil && screen.ended == nil && screen.status.summary == nil, "Finished at \(finished) s, opened at \(later) s")
                #expect(try Self.records(reopened).isEmpty, "Finished at \(finished) s, opened at \(later) s")
                #expect(!FileManager.default.fileExists(atPath: Self.liveFile(folder).path))
                #expect(try Self.finish(reopened, id, at: Self.at(later + 1)).summaryID == nil)
                #expect(try Self.records(reopened).isEmpty)
            }
        }

        /// The store won't take the session, and it isn't one that was deleted: its file is the only copy this version can read, so it
        /// stays, for a launch that can keep it. The app opens all the same.
        @Test func aSessionTheStoreWontTakeKeepsItsFile() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (_, id, file) = try Self.logged(in: folder)
            let late = Self.at(10 + 7 * 3600)
            let refused = try Self.openApp(folder)
            refused.database.nextCommitFailure = .notWritten(kind: SessionRecord.kind, reason: String(describing: RecordOutcome.notEncoded))
            try Self.expectLeftAlone(refused, file, in: folder, at: late)

            // The next launch, with nothing in the way.
            let reopened = try Self.openApp(folder)
            #expect(try LiftAppTests.status(reopened.statusJSON(nowMillis: late, zoneID: Self.oslo)).summary == id)
            #expect(try Self.records(reopened).count == 1 && !FileManager.default.fileExists(atPath: Self.liveFile(folder).path))
        }

        /// The store's copy is a newer app version's, saved before the file's last change or, as one that was finished is, after it: the
        /// store then calls the file's not newer, as it does over a deletion.
        @Test func aSessionANewerVersionSavedKeepsItsFile() throws {
            for saved in [5, 100] {
                let folder = try TodayScreenTests.makeFolder()
                defer { try? FileManager.default.removeItem(at: folder) }
                let (app, id, file) = try Self.logged(in: folder)
                let row = BackupRecord(
                    kind: SessionRecord.kind, uuid: try #require(UUID(uuidString: id)),
                    updatedAt: Date(timeIntervalSince1970: Double(Self.at(saved)) / 1000), schemaVersion: SessionRecord.schemaVersion + 1,
                    payload: Data(#"{"future":true}"#.utf8), deleted: false)
                let backup = BackupFile(app: .liftTrack, created: row.updatedAt, records: [row])
                try app.database.importBackup(try SystemJSON.encoder().encode(backup), app: .liftTrack)
                let stored = try app.database.exportBackup(app: .liftTrack, created: row.updatedAt)

                let reopened = try Self.openApp(folder)
                try Self.expectLeftAlone(reopened, file, in: folder, at: Self.at(10 + 7 * 3600))
                #expect(try reopened.database.exportBackup(app: .liftTrack, created: row.updatedAt) == stored)
            }
        }

        /// The app opens with nothing running and no summary, on its first call and the next, and the session's file is as it was.
        private static func expectLeftAlone(_ app: LiftApp, _ file: Data, in folder: URL, at late: Int64) throws {
            let status = try LiftAppTests.status(app.statusJSON(nowMillis: late, zoneID: oslo))
            #expect(status.onboarded && status.summary == nil)
            let screen = try send(app, request("show"), at: late + 1000)
            #expect(screen.live == nil && screen.ended == nil && screen.status.summary == nil)
            #expect(try records(app).isEmpty)
            #expect(try Data(contentsOf: liveFile(folder)) == file)
        }

        @Test func theCallThatClosesASessionLeftOpenNamesItAsEnded() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            let first = try Self.send(app, Self.request("start"), at: Self.at(0))
            let id = try #require(first.live?.id)
            _ = try Self.send(app, Self.request("log", set: try Self.logger(first).setID), at: Self.at(10))
            let reopened = try Self.openApp(folder)
            let screen = try Self.send(reopened, Self.request("show"), at: Self.at(10 + 7 * 3600))
            #expect(screen.ended == id && screen.status.summary == id && screen.live == nil)
            #expect(try Self.send(reopened, Self.request("show"), at: Self.at(10 + 7 * 3600)).ended == nil)
        }

        /// It's kept, and then the store can't be read again. Its file has gone by then, so what the next call says is all that's left to say
        /// that there's a summary.
        @Test func aSummaryIsOfferedThoughTheReadAfterItsSessionWasKeptFailed() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, start) = try Self.started(in: folder)
            let id = try #require(start.live?.id)
            var clock = 0
            _ = try Self.logEverything(app, from: start, clock: &clock)
            let late = Self.at(clock + 7 * 3600)
            // What it says when nothing fails, over a copy.
            let copy = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: copy) }
            for name in try FileManager.default.contentsOfDirectory(atPath: folder.path) {
                try FileManager.default.copyItem(at: folder.appendingPathComponent(name), to: copy.appendingPathComponent(name))
            }
            let untroubled = try Self.openApp(copy)
            #expect(try Self.send(untroubled, Self.request("show"), at: late).ended == id)
            let whole = try SummaryScreenTests.summary(untroubled, id, at: late + 3000)
            #expect(whole.plannedSets != nil && whole.lessons.count > 3)

            let reopened = try Self.openApp(folder)
            var reads = 0
            reopened.beforeRead = {
                reads += 1
                return reads == 2 ? .storage("disk I/O error") : nil
            }
            #expect(throws: LiftCoreError.storage("disk I/O error")) { try Self.send(reopened, Self.request("show"), at: late) }
            #expect(try Self.records(reopened).map(\.id.uuidString) == [id])
            #expect(!FileManager.default.fileExists(atPath: Self.liveFile(folder).path))

            // As the call that failed would have answered, and once.
            let screen = try Self.send(reopened, Self.request("show"), at: late + 1000)
            #expect(screen.ended == id && screen.status.summary == id && screen.live == nil)
            #expect(try Self.send(reopened, Self.request("show"), at: late + 2000).ended == nil)
            #expect(try Self.records(reopened).count == 1)
            #expect(try SummaryScreenTests.summary(reopened, id, at: late + 3000) == whole)
            #expect(try LiftAppTests.status(reopened.statusJSON(nowMillis: late + 4000, zoneID: Self.oslo)).summary == nil)
        }

        @Test func aSessionLeftNothingInIsClosedWithoutASummary() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            _ = try Self.send(app, Self.request("start"), at: Self.at(0))
            let reopened = try Self.openApp(folder)
            let screen = try Self.send(reopened, Self.request("show"), at: Self.at(7 * 3600))
            #expect(screen.live == nil && screen.ended == nil && screen.status.summary == nil)
            #expect(try Self.records(reopened).isEmpty)
            #expect(!FileManager.default.fileExists(atPath: Self.liveFile(folder).path))
        }

        @Test func aSessionIsOpenUpToSixHoursAfterItsLastChange() throws {
            for (seconds, resumes) in [(6 * 3600 - 1, true), (6 * 3600, false)] {
                let folder = try TodayScreenTests.makeFolder()
                defer { try? FileManager.default.removeItem(at: folder) }
                let app = try TodayScreenTests.seeded(in: folder)
                let first = try Self.send(app, Self.request("start"), at: Self.at(0))
                _ = try Self.send(app, Self.request("log", set: try Self.logger(first).setID), at: Self.at(100))
                let reopened = try Self.openApp(folder)
                let screen = try Self.send(reopened, Self.request("show"), at: Self.at(100 + seconds))
                #expect((screen.live?.id == first.live?.id) == resumes, "\(seconds) s")
                #expect((screen.live != nil) == resumes, "\(seconds) s")
            }
        }

        // MARK: Left with the app still in memory

        /// Android can keep the process overnight, and this handle and its session with it: over at the same moment as one from the file.
        @Test func aSessionInMemoryIsOverAfterSixHoursToo() throws {
            for (seconds, goesOn) in [(6 * 3600 - 1, true), (6 * 3600, false)] {
                let folder = try TodayScreenTests.makeFolder()
                defer { try? FileManager.default.removeItem(at: folder) }
                let (app, id, _) = try Self.logged(in: folder)
                let until = try Self.send(app, Self.request("show"), at: Self.at(11)).live?.glance.openUntilMillis
                #expect(until == Self.at(10 + 6 * 3600), "the notification goes at the same moment")
                let screen = try Self.send(app, Self.request("show"), at: Self.at(10 + seconds))
                #expect((screen.live?.id == id) == goesOn && (screen.live == nil) != goesOn, "\(seconds) s")
                #expect(screen.ended == (goesOn ? nil : id) && screen.status.summary == (goesOn ? nil : id), "\(seconds) s")
                #expect(FileManager.default.fileExists(atPath: Self.liveFile(folder).path) == goesOn, "\(seconds) s")
                #expect(try Self.records(app).map(\.end) == (goesOn ? [] : [SentAgainTests.date(10)]), "it ended with the last set")
                // Once, and any call would have found it.
                let status = try LiftAppTests.status(app.statusJSON(nowMillis: Self.at(20 + seconds), zoneID: Self.oslo))
                #expect(status.summary == id && status.revision >= screen.status.revision)
                #expect(try Self.records(app).count == 1)
            }
        }

        /// The clock is moved back a day in between: nothing is over that hasn't been left.
        @Test func aClockSetBackLeavesTheSessionOpen() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, id, _) = try Self.logged(in: folder)
            #expect(try Self.send(app, Self.request("show"), at: Self.at(-86_400)).live?.id == id)
        }

        @Test func aStartTheNextDayIsTodaysSession() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, id, _) = try Self.logged(in: folder)
            let next = 24 * 3600
            let screen = try Self.send(app, Self.request("start"), at: Self.at(next))
            let live = try #require(screen.live)
            #expect(live.id != id && live.startedMillis == Self.at(next) && screen.status.summary == id)
            #expect(Self.loggedSets(app).isEmpty)
            _ = try Self.send(app, Self.request("log", set: try Self.logger(screen).setID), at: Self.at(next + 60))
            #expect(try Self.records(app).first { $0.id.uuidString == id }?.end == SentAgainTests.date(10), "its set isn't in yesterday's")
        }

        /// On a page that was still up: the session is saved as it was left, not twenty hours long.
        @Test func aFinishTheNextDayDoesntMakeItLonger() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, id, _) = try Self.logged(in: folder)
            #expect(try Self.finish(app, id, at: Self.at(20 * 3600)).summaryID == id)
            #expect(try Self.records(app).map(\.end) == [SentAgainTests.date(10)])
        }

        /// The phone couldn't save them at the time. They belong to the session, however late it is by now.
        @Test func whatWasTappedInTimeGoesInFirst() throws {
            for finishes in [true, false] {
                let folder = try TodayScreenTests.makeFolder()
                defer {
                    try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path)
                    try? FileManager.default.removeItem(at: folder)
                }
                let (app, id, _) = try Self.logged(in: folder)
                var screen = try Self.send(app, Self.request("restSkip"), at: Self.at(20))
                let late = 5 * 3600
                let first = Self.request("log", set: try Self.logger(screen).setID, tapped: Self.at(late))
                try SentAgainTests.refuse(app, in: folder, first)
                // Past the six hours after the last that was kept.
                let again = Self.at(9 * 3600)
                screen = try Self.send(app, first, at: again)
                #expect(screen.saved == true && screen.live?.id == id && Self.loggedSets(app).count == 2)
                if finishes {
                    #expect(try Self.finish(app, id, at: again + 1000, tapped: Self.at(late + 60)).summaryID == id)
                } else {
                    // The next to ask finds it left.
                    #expect(try Self.send(app, Self.request("show"), at: again + 11 * 3_600_000).ended == id)
                }
                let record = try #require(try Self.records(app).first)
                #expect(record.end == SentAgainTests.date(finishes ? late + 60 : late) && record.exercises.flatMap(\.sets).count == 2)
            }
        }

        /// They threw the session away inside the six hours, and it couldn't be done then. It isn't kept after all, nor said to be over.
        @Test func aDiscardTappedInTimeThrowsItAway() throws {
            for (tapped, isKept) in [(5 * 3600, false), (9 * 3600, true)] {
                let folder = try TodayScreenTests.makeFolder()
                defer { try? FileManager.default.removeItem(at: folder) }
                let (app, id, _) = try Self.logged(in: folder)
                let screen = try Self.send(app, Self.request("discard", session: id, tapped: Self.at(tapped)), at: Self.at(9 * 3600))
                #expect(screen.live == nil && screen.ended == (isKept ? id : nil), "tapped at \(tapped)")
                #expect(try Self.records(app).count == (isKept ? 1 : 0))
            }
        }

        /// It couldn't be taken at the time, and goes ahead of a set that waits, which isn't to find its session closed by it.
        @Test func aCancelTappedInTimeLeavesItOpen() throws {
            for (tapped, isOpen) in [(5 * 3600, true), (9 * 3600, false)] {
                let folder = try TodayScreenTests.makeFolder()
                defer { try? FileManager.default.removeItem(at: folder) }
                let (app, id, _) = try Self.logged(in: folder)
                let screen = try Self.send(app, Self.request("editCancel", tapped: Self.at(tapped)), at: Self.at(9 * 3600))
                #expect(screen.live?.id == (isOpen ? id : nil) && screen.ended == (isOpen ? nil : id), "tapped at \(tapped)")
            }
        }

        /// What's here is the only copy then of what was done, so it's still there, and is tried again.
        @Test func aSessionTheStoreWontHaveStays() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, id, file) = try Self.logged(in: folder)
            let next = Self.at(24 * 3600)
            // The new day's scores are saved first, and it isn't about them.
            app.beforeSave = { saved in
                guard saved == SessionRecord.self else { return }
                app.beforeSave = nil
                app.database.nextCommitFailure = .notWritten(kind: SessionRecord.kind, reason: String(describing: RecordOutcome.notEncoded))
            }
            var screen = try Self.send(app, Self.request("show"), at: next)
            #expect(screen.live?.id == id && screen.ended == nil && screen.status.summary == nil)
            #expect(try Data(contentsOf: Self.liveFile(folder)) == file && Self.records(app).isEmpty)
            screen = try Self.send(app, Self.request("show"), at: next + 1000)
            #expect(screen.live == nil && screen.ended == id)
            #expect(try Self.records(app).map(\.end) == [SentAgainTests.date(10)])
        }

        /// It's kept, and what's read after it isn't: the next call says that there's a summary.
        @Test func aLeftSessionIsOverThoughTheReadAfterItFailed() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, id, _) = try Self.logged(in: folder)
            app.beforeRead = { .storage("disk I/O error") }
            let next = Self.at(24 * 3600)
            #expect(Self.isStorageProblem { try Self.send(app, Self.request("show"), at: next) })
            app.beforeRead = nil
            let screen = try Self.send(app, Self.request("show"), at: next + 1000)
            #expect(screen.live == nil && screen.status.summary == id)
            #expect(try Self.records(app).count == 1)
        }

        /// The file reads, with a date in it that's no time there is.
        @Test(arguments: ["1e300", "-1e300"]) func aDateNobodyCouldHaveDoesntStopTheAppOpening(damaged: String) throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (_, _, file) = try Self.logged(in: folder)
            let text = try #require(String(data: file, encoding: .utf8))
            let started = try #require(text.firstMatch(of: /"startedAt"\s*:\s*(-?[0-9.]+)/))
            try Data(text.replacingCharacters(in: started.output.1.startIndex..<started.output.1.endIndex, with: damaged).utf8)
                .write(to: Self.liveFile(folder))
            let reopened = try Self.openApp(folder)
            _ = try LiftAppTests.status(reopened.statusJSON(nowMillis: Self.at(20), zoneID: Self.oslo))
            _ = try Self.send(reopened, Self.request("show"), at: Self.at(20))
        }

        @Test func anUnreadableLiveFileIsSetAside() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            try Data("{not a session".utf8).write(to: Self.liveFile(folder))
            _ = app
            let reopened = try Self.openApp(folder)
            let screen = try Self.send(reopened, Self.request("show"))
            #expect(screen.live == nil)
            let aside = folder.appendingPathComponent(LiveSessionFile.unreadableName)
            #expect(try Data(contentsOf: aside) == Data("{not a session".utf8))
            #expect(!FileManager.default.fileExists(atPath: Self.liveFile(folder).path))
            // And the next session starts as any would, with its own file.
            #expect(try Self.send(reopened, Self.request("start")).live != nil)
            #expect(FileManager.default.fileExists(atPath: Self.liveFile(folder).path))
            #expect(try Data(contentsOf: aside) == Data("{not a session".utf8))
        }

        @Test func aSessionPastMidnightResumesOnItsOwnDay() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            // 2026-10-19 23:00 in Oslo (UTC+2): 21:00 UTC.
            let evening = Self.monday + 11 * 3_600_000
            let first = try Self.send(app, Self.request("start"), at: evening)
            #expect(first.status.today == "2026-10-19")
            _ = try Self.send(app, Self.request("log", set: try Self.logger(first).setID), at: evening + 300_000)
            // 00:30 the next day.
            let after = evening + 90 * 60_000
            let reopened = try Self.openApp(folder)
            let screen = try Self.send(reopened, Self.request("show"), at: after)
            #expect(screen.status.today == "2026-10-20")
            #expect(screen.live?.id == first.live?.id)
            #expect(Self.loggedSets(reopened).count == 1)
            let result = try Self.finish(reopened, try #require(first.live?.id), at: after)
            #expect(result.summaryID == first.live?.id)
            let record = try #require(try Self.records(reopened).first)
            #expect(record.day == Day(year: 2026, month: 10, day: 19))
            #expect(record.timeZoneID == Self.oslo)
        }

        @Test func aFinishInAnotherZoneKeepsTheDayThatZoneSees() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            let evening = Self.monday + 11 * 3_600_000
            let first = try Self.send(app, Self.request("start"), at: evening)
            _ = try Self.send(app, Self.request("log", set: try Self.logger(first).setID), at: evening + 300_000)
            // Started 23:00 in Oslo, which is 06:00 on the 20th in Tokyo and 14:00 on the 19th in Los Angeles; the zone the call
            // names is the one the day is read in, never the process's.
            let result = try Self.finish(app, try #require(first.live?.id), at: evening + 600_000, zone: "Asia/Tokyo")
            #expect(result.summaryID != nil)
            let record = try #require(try Self.records(app).first)
            #expect(record.day == Day(year: 2026, month: 10, day: 20))
            #expect(record.timeZoneID == "Asia/Tokyo")
        }

        @Test func aFailedWriteLeavesTheSessionAsItWas() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer {
                try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path)
                try? FileManager.default.removeItem(at: folder)
            }
            let app = try TodayScreenTests.seeded(in: folder)
            var screen = try Self.send(app, Self.request("start"), at: Self.at(0))
            let set = try Self.logger(screen)
            screen = try Self.send(app, Self.request("load", set: set.setID, step: 1), at: Self.at(1))
            let before = try Self.send(app, Self.request("show"), at: Self.at(2))
            let file = try Data(contentsOf: Self.liveFile(folder))

            try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder.path)
            try #require(!FileManager.default.isWritableFile(atPath: folder.path), "The folder is still writable (running as root?)")
            #expect(Self.isStorageProblem { try Self.send(app, Self.request("log", set: set.setID), at: Self.at(3)) })
            #expect(Self.isStorageProblem { try Self.send(app, Self.request("restSkip"), at: Self.at(3)) } == false)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path)

            // Nothing moved: the set is open, the load stepped in the dock is still stepped, and the file is as it was.
            let after = try Self.send(app, Self.request("show"), at: Self.at(4))
            #expect(Self.loggedSets(app).isEmpty)
            #expect(after.live == before.live)
            #expect(after.status.revision == before.status.revision)
            #expect(try Self.logger(after).setID == set.setID && (try Self.logger(after).load?.amount == 22.5))
            #expect(try Data(contentsOf: Self.liveFile(folder)) == file)
            // And the log goes through once the file can be written.
            #expect(try Self.send(app, Self.request("log", set: set.setID), at: Self.at(5)).live?.dock.kind == "rest")
        }

        /// The record is saved, so the session is over: were it still running, what was logged next would be in a file nobody reads again.
        @Test func aFinishedSessionIsOverEvenWhenItsFileWontGo() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer {
                try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path)
                try? FileManager.default.removeItem(at: folder)
            }
            let (app, id, _) = try Self.logged(in: folder)
            try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder.path)
            try #require(!FileManager.default.isWritableFile(atPath: folder.path), "The folder is still writable (running as root?)")
            #expect(try Self.finish(app, id, at: Self.at(100)).summaryID == id)
            #expect(app.live == nil && app.staleFileRemains)
            let records = try Self.records(app)
            #expect(records.count == 1)
            #expect(FileManager.default.fileExists(atPath: Self.liveFile(folder).path))
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path)

            // The app is closed here and opened again: over there too. And this handle's next call removes the file.
            let file = try Data(contentsOf: Self.liveFile(folder))
            #expect(try Self.send(try Self.openApp(folder), Self.request("show"), at: Self.at(101)).live == nil)
            try file.write(to: Self.liveFile(folder))
            #expect(try Self.finish(app, id, at: Self.at(102)).summaryID == id)
            #expect(!app.staleFileRemains && !FileManager.default.fileExists(atPath: Self.liveFile(folder).path))
            #expect(try Self.records(app) == records)
        }

        /// A set and a finish whose save was refused are sent again later, by a person who was done at the tap: neither the rest before the
        /// next set nor the session is any longer for it.
        @Test func whatIsSentAgainEndedWhenItWasTapped() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer {
                try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path)
                try? FileManager.default.removeItem(at: folder)
            }
            let (app, start) = try Self.started(in: folder)
            let set = try Self.logger(start).setID
            let log = Self.request("log", set: set, tapped: Self.at(10))
            try Self.withNoWrites(in: folder) {
                #expect(Self.isStorageProblem { try Self.send(app, log, at: Self.at(10)) })
            }
            let rest = try #require(try Self.send(app, log, at: Self.at(40)).live?.dock.rest)
            #expect(rest.startedMillis == Self.at(10))
            #expect(Self.loggedSets(app).last?.date == Date(timeIntervalSince1970: Double(Self.at(10)) / 1000))

            let id = try #require(start.live?.id)
            app.database.nextCommitFailure = .database(code: 13, message: "disk full")
            #expect(Self.isStorageProblem { _ = try Self.finish(app, id, at: Self.at(100)) })
            #expect(try Self.finish(app, id, at: Self.at(1900), tapped: Self.at(100)).summaryID == id)
            #expect(try Self.records(app).first?.end == Date(timeIntervalSince1970: Double(Self.at(100)) / 1000))
        }

        /// The phone's clock can have been set between the tap and the save: nothing ends after now, or before what came ahead of it.
        @Test func aTapIsNeitherLaterThanNowNorBeforeWhatCameAheadOfIt() throws {
            for (tapped, ended) in [(5000, 1900), (-3600, 10)] {
                let folder = try TodayScreenTests.makeFolder()
                defer { try? FileManager.default.removeItem(at: folder) }
                let (app, id, _) = try Self.logged(in: folder)
                #expect(try Self.finish(app, id, at: Self.at(1900), tapped: Self.at(tapped)).summaryID == id)
                #expect(try Self.records(app).first?.end == Date(timeIntervalSince1970: Double(Self.at(ended)) / 1000), "Tapped at \(tapped)")
            }
        }

        /// Nothing was logged, so nothing is saved, and a file that stayed would be a session running again on the next launch: it goes on,
        /// as after a discard that failed, for the finish to be tried again.
        @Test func anEmptySessionWhoseFileWontGoIsStillRunning() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer {
                try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path)
                try? FileManager.default.removeItem(at: folder)
            }
            let (app, start) = try Self.started(in: folder)
            let id = try #require(start.live?.id)
            try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder.path)
            try #require(!FileManager.default.isWritableFile(atPath: folder.path), "The folder is still writable (running as root?)")
            #expect(Self.isStorageProblem { _ = try Self.finish(app, id, at: Self.at(100)) })
            #expect(app.live?.id.uuidString == id && !app.staleFileRemains)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path)

            #expect(try Self.finish(app, id, at: Self.at(101)).summaryID == nil)
            #expect(app.live == nil && !FileManager.default.fileExists(atPath: Self.liveFile(folder).path))
            #expect(try Self.records(app).isEmpty)
            #expect(try Self.send(try Self.openApp(folder), Self.request("show"), at: Self.at(102)).live == nil)
        }

        @Test func anInMemoryStoreHasNoLiveFile() throws {
            let app = try LiftApp(path: "", inMemory: true)
            _ = try LiftAppTests.finish(app, TodayScreenTests.answers, nowMillis: Self.monday)
            #expect(app.liveURL == nil)
            let first = try Self.send(app, Self.request("start"))
            let screen = try Self.send(app, Self.request("log", set: try Self.logger(first).setID), at: Self.at(1))
            #expect(screen.live?.dock.kind == "rest")
            #expect(try Self.send(app, Self.discard(app), at: Self.at(2)).live == nil)
        }

        @Test func aNonFiniteLoadIsAStorageProblem() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            _ = try Self.send(app, Self.request("start"), at: Self.at(0))
            // JSON can't hold it, so a file can't carry it; a calculation that gave one still mustn't trap the screen.
            app.live?.items[0].sets[0].prescription.loadKg = .nan
            #expect(Self.isStorageProblem { try Self.send(app, Self.request("show"), at: Self.at(1)) })
            app.live?.items[0].sets[0].prescription.loadKg = 20
            app.live?.items[0].sets[1].logged = LoggedSet(
                exerciseID: "barbell-bench-press", date: Date(), kind: .warmup, loadKg: .infinity, reps: 3, targetReps: 3, rating: nil,
                bodyweightKg: nil, stoppedAtFormBreakdown: false, restBeforeSeconds: nil, heartRatePeak: nil, seconds: nil, style: nil)
            #expect(Self.isStorageProblem { try Self.send(app, Self.request("show"), at: Self.at(1)) })
            // The person can still get out of a session the screen can't show.
            #expect(try Self.send(app, Self.discard(app), at: Self.at(2)).live == nil)
        }

        // MARK: Finishing

        @Test func finishingKeepsTheRecordAndRemovesTheFile() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, start) = try Self.started(in: folder)
            var clock = 0
            let done = try Self.logEverything(app, from: start, clock: &clock)
            let id = try #require(done.live?.id)
            let revision = done.status.revision
            let result = try Self.finish(app, id, at: Self.at(3000))
            #expect(result.summaryID == id)
            #expect(result.status.revision > revision && result.status.summary == nil)
            let records = try Self.records(app)
            #expect(records.count == 1)
            let record = try #require(records.first)
            #expect(record.id.uuidString == id && record.title == "Upper A" && record.device == "Android")
            #expect(record.timeZoneID == Self.oslo && record.day == Day(year: 2026, month: 10, day: 19))
            #expect(record.feedback == SessionFeedback(soreness: 1, jointPain: [.knee], energy: 4))
            #expect(record.end == Date(timeIntervalSince1970: Double(Self.at(3000)) / 1000))
            #expect(!FileManager.default.fileExists(atPath: Self.liveFile(folder).path))
            #expect(try Self.send(app, Self.request("show"), at: Self.at(3001)).live == nil)
            // Today now has it trained.
            let today = try TodayScreenTests.today(app, Self.at(3001))
            #expect(today.week.first { $0.isToday }?.trained == true)
        }

        @Test func finishingTwiceKeepsOneRecord() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, start) = try Self.started(in: folder)
            var clock = 0
            let id = try #require(try Self.logEverything(app, from: start, clock: &clock).live?.id)
            let first = try Self.finish(app, id, at: Self.at(3000))
            let record = try #require(try Self.records(app).first)
            // The second one, with a time before the first's.
            let second = try Self.finish(app, id, at: Self.at(2000))
            #expect(second.summaryID == first.summaryID && second.summaryID == id)
            #expect(second.status.revision == first.status.revision)
            #expect(try Self.records(app) == [record])
            // A new handle (the app died before the answer got back) answers the same, from the store.
            let reopened = try Self.openApp(folder)
            #expect(try Self.finish(reopened, id, at: Self.at(4000)).summaryID == id)
            #expect(try Self.records(reopened) == [record])
        }

        @Test func finishingWithNothingKeepsNothing() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            let id = try #require(try Self.send(app, Self.request("start"), at: Self.at(0)).live?.id)
            let result = try Self.finish(app, id, at: Self.at(60))
            #expect(result.summaryID == nil)
            #expect(try Self.records(app).isEmpty)
            #expect(!FileManager.default.fileExists(atPath: Self.liveFile(folder).path))
            #expect(app.live == nil)
            // Finishing it again keeps nothing either.
            #expect(try Self.finish(app, id, at: Self.at(61)).summaryID == nil)
            #expect(try Self.records(app).isEmpty)
        }

        @Test func discardKeepsNothing() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            let first = try Self.send(app, Self.request("start"), at: Self.at(0))
            let id = try #require(first.live?.id)
            let logged = try Self.send(app, Self.request("log", set: try Self.logger(first).setID), at: Self.at(1))
            let screen = try Self.send(app, Self.discard(app), at: Self.at(2))
            #expect(screen.live == nil && screen.ended == nil && screen.status.summary == nil)
            #expect(screen.status.revision > logged.status.revision)
            #expect(try Self.records(app).isEmpty)
            #expect(!FileManager.default.fileExists(atPath: Self.liveFile(folder).path))
            // A finish that arrives after the discard keeps nothing, and a new session starts as any would.
            #expect(try Self.finish(app, id, at: Self.at(3)).summaryID == nil)
            #expect(try Self.records(app).isEmpty)
            let next = try Self.send(app, Self.request("start"), at: Self.at(4))
            #expect(next.live != nil && next.live?.id != id)
            // With none running, discard does nothing.
            let last = Self.discard(app)
            let over = try Self.send(app, last, at: Self.at(5))
            let again = try Self.send(app, last, at: Self.at(6))
            #expect(again.live == nil && again.ended == nil && again.status == over.status)
        }

        /// Sent again late, when its answer had been lost, it finds another session running. That's another workout.
        @Test func aDiscardLeavesAnotherSessionAlone() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            _ = try Self.send(app, Self.request("start"), at: Self.at(0))
            let discard = Self.discard(app)
            _ = try Self.send(app, discard, at: Self.at(1))
            let started = try Self.send(app, Self.request("start"), at: Self.at(2))
            let next = try Self.send(app, Self.request("log", set: try Self.logger(started).setID), at: Self.at(3))
            let late = try Self.send(app, discard, at: Self.at(4))
            #expect(late.live != nil && late.live?.id == next.live?.id && late.ended == nil && late.saved == nil)
            #expect(late.status == next.status)
            #expect(Self.loggedSets(app).count == 1)
            #expect(try Self.send(try Self.openApp(folder), Self.request("show"), at: Self.at(5)).live?.id == next.live?.id, "Nor is its file gone")
        }

        /// It was kept before the discard got here, so it's over with a summary, as a second finish finds it.
        @Test func aDiscardOfAFinishedSessionFindsItsSummary() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, start) = try Self.started(in: folder)
            var clock = 0
            let done = try Self.logEverything(app, from: start, clock: &clock)
            let id = try #require(done.live?.id)
            let discard = Self.discard(app)
            #expect(try Self.finish(app, id, at: Self.at(clock + 60)).summaryID == id)
            let late = try Self.send(app, discard, at: Self.at(clock + 61))
            #expect(late.live == nil && late.ended == id)
            #expect(try Self.records(app).count == 1)
        }

        /// One that names none would take whatever is running.
        @Test func aDiscardHasToNameItsSession() throws {
            let app = try LiftApp(path: "", inMemory: true)
            _ = try LiftAppTests.finish(app, TodayScreenTests.answers, nowMillis: Self.monday)
            _ = try Self.send(app, Self.request("start"))
            for session in [nil, "abc"] {
                #expect(throws: LiftCoreError.invalidRequest("Not a session's id: '\(session ?? "missing")'")) {
                    try Self.send(app, Self.request("discard", session: session))
                }
            }
            #expect(app.live != nil)
        }

        @Test func aFinishNeedsAnIdAndKnownJoints() throws {
            let app = try LiftApp(path: "", inMemory: true)
            _ = try LiftAppTests.finish(app, TodayScreenTests.answers, nowMillis: Self.monday)
            #expect(throws: LiftCoreError.invalidRequest("Not an id: 'abc'")) { try Self.finish(app, "abc", at: Self.monday) }
            let id = try #require(try Self.send(app, Self.request("start")).live?.id)
            let bad = FinishRequest(sessionID: id, energy: 3, soreness: 1, joints: ["elbow", "wing"], tappedMillis: Self.at(100))
            #expect(throws: LiftCoreError.invalidRequest("Unknown joint 'wing'")) {
                try app.finishSession(requestJSON: BridgeJSON.string(bad), nowMillis: Self.monday, zoneID: Self.oslo)
            }
            #expect(app.live != nil)
        }

        @Test func sessionChangesMoveTheRevision() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            var revisions = [try Self.send(app, Self.request("show"), at: Self.at(0)).status.revision]
            let started = try Self.send(app, Self.request("start"), at: Self.at(1))
            revisions.append(started.status.revision)
            let set = try Self.logger(started)
            let logged = try Self.send(app, Self.request("log", set: set.setID), at: Self.at(2))
            revisions.append(logged.status.revision)
            revisions.append(try Self.send(app, Self.request("restLess"), at: Self.at(3)).status.revision)
            revisions.append(try Self.send(app, Self.request("undo"), at: Self.at(4)).status.revision)
            #expect(revisions == Array(revisions.sorted().reduce(into: [Int]()) { if $0.last != $1 { $0.append($1) } }))
            #expect(Set(revisions).count == revisions.count)
            // The draft isn't a change to what is stored: a step and a look move nothing.
            let stepped = try Self.send(app, Self.request("load", set: set.setID, step: 1), at: Self.at(5))
            #expect(stepped.status.revision == revisions.last)
            #expect(try Self.send(app, Self.request("show"), at: Self.at(6)).status.revision == revisions.last)
            // And a session change doesn't make the records stale: no read of the store again.
            var reads = 0
            app.beforeRead = {
                reads += 1
                return nil
            }
            _ = try Self.send(app, Self.request("log", set: set.setID), at: Self.at(7))
            #expect(reads == 0)
        }

        @Test func theSessionWorksOnTheDayItsMomentNames() throws {
            // A zone ahead of everyone, whose Tuesday has begun while it is still Monday in UTC.
            let app = try LiftApp(path: "", inMemory: true)
            _ = try LiftAppTests.finish(app, TodayScreenTests.answers, nowMillis: Self.monday)
            let screen = try Self.send(app, Self.request("show"), at: Self.monday, zone: "Pacific/Kiritimati")
            #expect(screen.status.today == "2026-10-20")
            let started = try Self.send(app, Self.request("start"), at: Self.monday, zone: "Pacific/Kiritimati")
            #expect(started.status.today == "2026-10-20")
            #expect(started.live != nil)
        }

        // MARK: What the screen says

        @Test func theSessionPageIsTheEnginesFacts() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            let screen = try Self.send(app, Self.request("start"), at: Self.at(0))
            let live = try #require(screen.live)
            #expect(live.exercise == 1 && live.exercises == 4 && live.progress == 0)
            #expect(live.strip == [StripRuler](repeating: StripRuler(done: 0, skipped: false), count: 4))
            #expect(live.joints.count == Joint.allCases.count && live.joints.first == ChoiceOption(id: "neck", label: "Neck"))
            let focus = try #require(live.focus)
            #expect(focus.name == "Barbell Bench Press" && focus.block == "Main lift" && focus.muscle == "Chest")
            #expect(focus.superset == false && focus.style == nil && focus.insteadOf == nil && focus.warmups == nil)
            #expect(focus.sets.map(\.state) == ["now", "open", "open", "open", "open"])
            #expect(focus.sets.map(\.warmup) == [true, true, false, false, false])
            #expect(focus.sets.map(\.number) == [1, 2, 1, 2, 3])
            #expect(live.next?.name == "Barbell Row")
            #expect(live.next?.sets == 3 && live.next?.reps == 5)
            #expect(
                live.options
                    == ItemOptionsView(doNow: false, swap: true, addSet: true, weightSteps: false, split: false, straighten: false, skip: true))
            #expect(live.notes == app.live?.plan.notes)
        }

        @Test func aSupersetsWarmupLineIsItsOwnAndNotPartOfTheAdvice() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            let alone = try #require(try Self.send(app, Self.request("start"), at: Self.at(0)).live?.focus)
            #expect(alone.supersetWarmup == nil)
            app.live?.items[0].plan.supersetGroup = 7
            app.live?.items[1].plan.supersetGroup = 7
            let line = try #require(app.live?.supersetWarmupLine(item: 0))
            let paired = try #require(try Self.send(app, Self.request("show"), at: Self.at(0)).live?.focus)
            #expect(paired.supersetWarmup == line)
            #expect(paired.advice == alone.advice)
        }

        @Test func theStripIsOneBarPastTenExercises() throws {
            let app = try LiftApp(path: "", inMemory: true)
            _ = try LiftAppTests.finish(app, TodayScreenTests.answers, nowMillis: Self.monday)
            _ = try Self.send(app, Self.request("start"))
            let live = try #require(app.live)
            // The session as it stands with ten exercises, and with eleven: the strip is up to ten rulers, past it the bar is `progress`.
            for count in [10, 11] {
                var padded = live
                while padded.items.count < count { padded.items.append(padded.items[0]) }
                padded.items = Array(padded.items.prefix(count))
                app.live = padded
                let screen = try Self.send(app, Self.request("show"))
                #expect(screen.live?.exercises == count)
                #expect((screen.live?.strip != nil) == (count == 10), "\(count)")
            }
        }

        @Test func openRowsWearTheirChips() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            _ = try Self.send(app, Self.request("start"), at: Self.at(0))
            // Rows 2 to 4 of the bench press, as each kind of set would be: the first stays a set to find the weight on.
            func chips(_ kinds: [(SetKind, SetStyle?, Bool)]) throws -> [String?] {
                for (offset, (kind, style, stop)) in kinds.enumerated() {
                    app.live?.items[0].sets[2 + offset].prescription.kind = kind
                    app.live?.items[0].sets[2 + offset].prescription.style = style
                    app.live?.items[0].sets[2 + offset].prescription.stopAtFormBreakdown = stop
                }
                let screen = try Self.send(app, Self.request("show"), at: Self.at(1))
                return try #require(screen.live?.focus).sets.suffix(3).map(\.chip)
            }
            #expect(
                try chips([(.findingWeight, nil, false), (.working, .restPause, false), (.repOut, nil, true)]) == [
                    "findWeight", "restPause", "toFormBreakdown",
                ])
            #expect(try chips([(.working, .dropSet, false), (.repOut, nil, false), (.deload, nil, false)]) == ["dropSet", "asManyAsYouCan", "easy"])
            #expect(try chips([(.working, nil, false), (.working, nil, false), (.working, nil, false)]) == [nil, nil, nil])
            // The set in front wears Now, not a chip.
            let screen = try Self.send(app, Self.request("show"), at: Self.at(1))
            #expect(try #require(screen.live?.focus).sets.first?.chip == nil)
        }

        @Test func aRepOutsValueReadsEightPlusAndAFindingSetsTheRepsAlone() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            _ = try Self.send(app, Self.request("start"), at: Self.at(0))
            app.live?.items[0].sets[4].prescription.kind = .repOut
            app.live?.items[0].sets[3].prescription.loadKg = 60
            let rows = try #require(try Self.send(app, Self.request("show"), at: Self.at(1)).live?.focus).sets
            // Warm-ups are loaded; a set whose weight is to be found reads its reps alone; a rep-out's target is plus.
            #expect(
                rows[0].line
                    == SetLineView(
                        kind: "load", seconds: nil, reps: 5, load: LoadView(kind: .external, amount: 20, unit: "kg"), parts: [], plus: false))
            #expect(rows[2].line == SetLineView(kind: "reps", seconds: nil, reps: 5, load: nil, parts: [], plus: false))
            #expect(
                rows[3].line
                    == SetLineView(
                        kind: "load", seconds: nil, reps: 5, load: LoadView(kind: .external, amount: 60, unit: "kg"), parts: [], plus: false))
            #expect(rows[4].line == SetLineView(kind: "reps", seconds: nil, reps: 5, load: nil, parts: [], plus: true))
        }

        @Test func aLoggedRowShowsWhatWasDone() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            var clock = 0
            var screen = try Self.send(app, Self.request("start"), at: Self.at(0))
            screen = try Self.toRatedSet(app, from: screen, clock: &clock)
            let set = try Self.logger(screen)
            screen = try Self.send(app, Self.request("log", set: set.setID, rating: "green", reps: 3), at: Self.at(clock + 1))
            let rows = try #require(screen.live?.focus).sets
            let row = try #require(rows.first { $0.setID == set.setID })
            #expect(row.state == "logged" && row.rating == "green" && row.ratingLabel == "Easy" && row.editable)
            #expect(
                row.line
                    == SetLineView(
                        kind: "load", seconds: nil, reps: 3, load: LoadView(kind: .external, amount: 42.5, unit: "kg"), parts: [], plus: false))
            #expect(row.chip == nil && row.style == nil)
            // The warm-ups before it fold into one line once none is in front.
            let warmups = try #require(screen.live?.focus?.warmups)
            #expect(warmups.done && warmups.sets == [ShortView(amount: 20, reps: 5), ShortView(amount: 42.5, reps: 3)])
            #expect(rows.count == 3 && rows.allSatisfy { !$0.warmup })
        }

        @Test func theOtherRowsSayWhereEachStands() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            _ = try Self.send(app, Self.request("start"), at: Self.at(0))
            let now = Date(timeIntervalSince1970: Double(Self.at(0)) / 1000)
            app.live?.skip(item: 1, now: now)
            // An exercise with no work sets says its block.
            app.live?.items[2].sets.removeAll { $0.prescription.kind != .warmup }
            let others = try #require(try Self.send(app, Self.request("show"), at: Self.at(1)).live).others
            let snapshot = try #require(app.read?.snapshot)
            let conditioningName = snapshot.catalog.resolve(try #require(app.live?.items[3].exerciseID)).name
            #expect(others.map(\.name) == ["Barbell Bench Press", "Barbell Row", "Overhead Press", conditioningName])
            #expect(others.map(\.current) == [true, false, false, false])
            let bench = others[0]
            #expect(bench.setsDone == 0 && bench.setsCount == 3 && !bench.skipped && bench.conditioning == nil && bench.block == nil && !bench.done)
            let skipped = others[1]
            #expect(
                skipped.skipped && !skipped.done && skipped.setsDone == nil && skipped.setsCount == nil && skipped.conditioning == nil
                    && skipped.block == nil)
            let blockOnly = others[2]
            #expect(blockOnly.block == "Accessories" && blockOnly.setsDone == nil && blockOnly.setsCount == nil && !blockOnly.skipped)
            let cardio = others[3]
            #expect(cardio.conditioning == app.live?.items[3].plan.conditioning?.summary && cardio.conditioning?.isEmpty == false)
            #expect(cardio.setsDone == nil && cardio.block == nil && !cardio.skipped)
            // An exercise whose sets are all logged is done, and a skipped one isn't.
            for index in 0..<(app.live?.items[0].sets.count ?? 0) {
                app.live?.items[0].sets[index].skipped = true
            }
            let later = try #require(try Self.send(app, Self.request("show"), at: Self.at(2)).live).others
            #expect(later[0].done && later[0].setsDone == 3 && later[0].setsCount == 3 && later[1].done == false)
        }

        @Test func theMenusSayWhatEachExerciseOffers() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            _ = try Self.send(app, Self.request("start"), at: Self.at(0))
            let snapshot = try #require(app.read?.snapshot)
            let environment = try #require(snapshot.environment())
            // A lift on a machine takes steps of its own; a barbell and a run on the stairs don't.
            app.live?.swap(
                item: 2, to: snapshot.catalog.resolve("lat-pulldown"), environment: environment,
                now: Date(timeIntervalSince1970: Double(Self.at(0)) / 1000))
            let others = try #require(try Self.send(app, Self.request("show"), at: Self.at(1)).live).others
            #expect(others.map(\.options.weightSteps) == [false, false, true, false])
            // Cardio swaps for another machine.
            #expect(others.map(\.options.swap) == [true, true, true, true])
            #expect(others.map(\.options.addSet) == [true, true, true, false])
            #expect(others.map(\.options.doNow) == [false, true, true, true])
            #expect(others.map(\.options.skip) == [true, true, true, true])
        }

        @Test func aStyledSetShowsItsPartsAndWhatIsMissingFromThem() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            _ = try Self.send(app, Self.request("start"), at: Self.at(0))
            let snapshot = try #require(app.read?.snapshot)
            let environment = try #require(snapshot.environment())
            var live = try #require(app.live)
            SampleLifter.advance(
                &live, to: .dropSet, environment: environment, catalog: snapshot.catalog, startingLoad: { _, _, _, _ in 40 },
                now: Date(timeIntervalSince1970: Double(Self.at(0)) / 1000))
            app.live = live
            var screen = try Self.send(app, Self.request("show"), at: Self.at(1))
            var set = try Self.logger(screen)
            #expect(set.styled && set.header.label == "work" && set.header.style == "dropSet")
            let parts = try #require(set.parts)
            #expect(parts.style == "dropSet" && !parts.canAddBurst && !parts.canRemoveBurst && parts.empty == nil)
            #expect(!parts.parts.isEmpty && parts.parts.allSatisfy { $0.amount != nil && $0.guess })
            #expect(screen.live?.focus?.style == "dropSet")
            // A set with a weight nothing lighter exists under has no drops to show, and says why.
            screen = try Self.send(app, Self.request("typeLoad", set: set.setID, text: "1"), at: Self.at(2))
            set = try Self.logger(screen)
            #expect(set.parts?.parts.isEmpty == true && set.parts?.empty != nil)
        }

        @Test func aBurstSetCanTakeABurstOffAndPutOneOn() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            _ = try Self.send(app, Self.request("start"), at: Self.at(0))
            let snapshot = try #require(app.read?.snapshot)
            let environment = try #require(snapshot.environment())
            var live = try #require(app.live)
            SampleLifter.advance(
                &live, to: .restPause, environment: environment, catalog: snapshot.catalog, startingLoad: { _, _, _, _ in 40 },
                now: Date(timeIntervalSince1970: Double(Self.at(0)) / 1000))
            app.live = live
            let set = try Self.logger(try Self.send(app, Self.request("show"), at: Self.at(1)))
            let parts = try #require(set.parts)
            #expect(parts.style == "restPause" && parts.canAddBurst == (parts.parts.count < 4) && parts.canRemoveBurst)
            #expect(parts.parts.allSatisfy { $0.amount == nil && !$0.guess })
            #expect(parts.empty == nil)
        }

        @Test func theLoggerHeaderSaysWhatItWasLastTime() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            // The bench press was done the day before, at 60 for 5, in the zone the call names.
            _ = try app.statusJSON(nowMillis: Self.monday, zoneID: Self.oslo)
            var yesterday = SessionRecord(
                start: Date(timeIntervalSince1970: Double(Self.at(-86_400)) / 1000),
                end: Date(timeIntervalSince1970: Double(Self.at(-83_000)) / 1000),
                title: "Upper A",
                exercises: [
                    ExerciseLog(
                        slotID: UUID(), exerciseID: "barbell-bench-press",
                        sets: [
                            LoggedSet(
                                exerciseID: "barbell-bench-press", date: Date(timeIntervalSince1970: Double(Self.at(-86_000)) / 1000), kind: .working,
                                loadKg: 60, reps: 5, targetReps: 5, rating: .orange, bodyweightKg: 80, stoppedAtFormBreakdown: false,
                                restBeforeSeconds: nil, heartRatePeak: nil, seconds: nil, style: nil)
                        ])
                ], timeZoneID: Self.oslo)
            yesterday.device = "iPhone"
            try app.database.save([yesterday])
            let reopened = try Self.openApp(folder)
            var clock = 0
            var screen = try Self.send(reopened, Self.request("start"), at: Self.at(0))
            // A warm-up has no last time; the first set to work does.
            #expect(try Self.logger(screen).header.lastTime == nil)
            screen = try Self.toRatedSet(reopened, from: screen, clock: &clock)
            let last = try #require(try Self.logger(screen).header.lastTime)
            #expect(
                last
                    == SetLineView(
                        kind: "load", seconds: nil, reps: 5, load: LoadView(kind: .external, amount: 60, unit: "kg"), parts: [], plus: false))
        }

        @Test func lastTimeIsTheDaysBeforeTodayInTheZoneTheCallNames() throws {
            // A session at 23:30 on the 18th in Oslo is the 19th in Tokyo: for a call in Tokyo on the 19th it is today's, not last time's.
            let history = [
                LoggedSet(
                    exerciseID: "barbell-bench-press", date: Date(timeIntervalSince1970: 1_792_351_800), kind: .working, loadKg: 60, reps: 5,
                    targetReps: 5, rating: nil, bodyweightKg: nil, stoppedAtFormBreakdown: false, restBeforeSeconds: nil, heartRatePeak: nil,
                    seconds: nil, style: nil)
            ]
            let tokyo = TimeZone(identifier: "Asia/Tokyo")!
            let oslo = TimeZone(identifier: Self.oslo)!
            let today = Day(year: 2026, month: 10, day: 19)
            #expect(LastTime.set(history, setNumber: 1, today: today, timeZone: oslo) != nil)
            #expect(LastTime.set(history, setNumber: 1, today: today, timeZone: tokyo) == nil)
        }
    }
}
