import BridgeSupport
import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore
import Testing

@testable import LiftCore
@testable import SQLiteStore

extension LiftCoreSuites {
    /// The step of one exercise's machine, asked for from a session's menu. At noon on Wednesday 2026-12-16 in Oslo, unless a test says
    /// otherwise.
    @Suite("A machine's own steps")
    struct WeightStepTests: SheetSuite {
        typealias Live = LiveSessionTests

        @discardableResult
        static func step(_ app: LiftApp, _ action: String, _ text: String? = nil, _ exercise: String = "leg-press", at millis: Int64 = now) throws
            -> WeightStepScreen
        {
            let request = WeightStepRequest(action: action, exerciseID: exercise, text: text)
            return try decoded(app.weightStepJSON(requestJSON: BridgeJSON.string(request), nowMillis: millis, zoneID: Today.oslo))
        }

        static func stored(_ app: LiftApp) throws -> Gym { try GymEditTests.stored(app) }

        @Test func theFieldStartsAtItsOwnElseTheUsual() throws {
            let app = try Today.setUp()
            let before = app.revision
            let gym = try Self.stored(app)
            let shown = try Self.step(app, "show", nil, "lat-pulldown")
            #expect(shown.name == app.catalog.resolve("lat-pulldown").name && shown.gym == gym.name && shown.unit == "kg")
            #expect(shown.own == nil && shown.usual == 5 && !shown.refused && shown.done == nil && app.revision == before)
            let saved = try Self.step(app, "save", "2.5", "lat-pulldown")
            #expect(saved.own == 2.5 && saved.usual == 5 && saved.done?.revision == before + 1)
            #expect(try Self.step(app, "show", nil, "lat-pulldown").own == 2.5 && Self.stored(app).exerciseSteps == ["lat-pulldown": 2.5])
        }

        @Test func aCommaReadsAsAPoint() throws {
            let app = try Today.setUp()
            #expect(try Self.step(app, "save", " 12,5 ").own == 12.5)
        }

        @Test func overAHundredIsRefusedAndSaid() throws {
            let app = try Today.setUp()
            try Self.step(app, "save", "20")
            let before = app.revision
            for text in ["100.5", "0", "-5", "", "twenty", "1 0"] {
                let refused = try Self.step(app, "save", text)
                #expect(refused.refused && refused.done == nil && refused.own == 20, "\(text)")
            }
            #expect(app.revision == before)
            #expect(try Self.step(app, "save", "100").own == 100)
        }

        /// A step is kept to the hundredth, and judged by what's kept.
        @Test func aThousandthIsNoStep() throws {
            let app = try Today.setUp()
            try Self.step(app, "save", "20", "lat-pulldown")
            let refused = try Self.step(app, "save", "0.004", "lat-pulldown")
            #expect(try refused.refused && refused.own == 20 && Self.stored(app).exerciseSteps == ["lat-pulldown": 20])
            let usual = try Self.step(app, "save", "5.004", "lat-pulldown")
            #expect(try !usual.refused && usual.own == nil && Self.stored(app).exerciseSteps.isEmpty)
        }

        /// It follows the gym's again, whatever that's changed to later.
        @Test func theUsualStepClearsIt() throws {
            let app = try Today.setUp()
            try Self.step(app, "save", "2.5", "lat-pulldown")
            let cleared = try Self.step(app, "save", "5", "lat-pulldown")
            #expect(cleared.own == nil && !cleared.refused && cleared.done != nil)
            #expect(try Self.stored(app).exerciseSteps.isEmpty)
        }

        @Test func resetTwiceIsOneWrite() throws {
            let app = try Today.setUp()
            try Self.step(app, "save", "20")
            let before = app.revision
            for _ in 1...2 {
                let reset = try Self.step(app, "reset")
                #expect(reset.own == nil && reset.done?.revision == before + 1)
            }
            #expect(app.revision == before + 1)
        }

        /// The machine is the gym's, not the hotel's that stands in for it this week.
        @Test func inACrunchItIsTheUsualGyms() throws {
            let app = try PlanScreenTests.seeded()
            let gym = try Self.stored(app)
            try app.save([Today.lifeMode(PlanScreenTests.hotel, 14, 20)])
            _ = try Today.today(app, Self.now)
            #expect(try #require(app.read?.snapshot).gymForToday.name != gym.name)
            #expect(try Self.step(app, "save", "20").gym == gym.name)
            #expect(try Self.stored(app).exerciseSteps == ["leg-press": 20])
        }

        @Test func twentiesMoveTheSessionsNextStep() throws {
            let folder = try Today.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try Today.seeded(in: folder)
            _ = try Live.send(app, Live.request("start"), at: Live.at(0))
            let snapshot = try #require(app.read?.snapshot)
            app.live?.swap(
                item: 0, to: snapshot.catalog.resolve("leg-press"), environment: try #require(snapshot.environment()), now: Self.date(Live.at(0)))
            func load(_ request: SessionRequest, _ second: Int) throws -> (set: String, value: Double) {
                let logger = try Live.logger(Live.send(app, request, at: Live.at(second)))
                return (logger.setID, try #require(logger.load?.amount))
            }
            var (set, start) = try load(Live.request("show"), 1)
            // To a whole twenty, from which the steps can be seen.
            try Self.step(app, "save", "20", at: Live.at(2))
            repeat { start = try load(Live.request("load", set: set, step: 1), 3).value } while start < 40
            #expect(start.truncatingRemainder(dividingBy: 20) == 0)
            #expect(try load(Live.request("load", set: set, step: 1), 4).value == start + 20)
            #expect(try load(Live.request("load", set: set, step: -1), 5).value == start)
            try Self.step(app, "reset", at: Live.at(6))
            #expect(try load(Live.request("load", set: set, step: 1), 7).value < start + 20)
        }

        @Test func whatTakesNoStepIsRefused() throws {
            let app = try Today.setUp()
            try Self.expectInvalid(
                app,
                [
                    ("a barbell's", { try Self.step(app, "save", "20", "barbell-bench-press") }),
                    ("the stairs'", { try Self.step(app, "show", nil, "stairmaster-intervals") }),
                    ("no such action", { try Self.step(app, "double") }),
                ])
        }
    }
}
