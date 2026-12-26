import Foundation
import LiftEngine
import SystemCore
import Testing

@testable import LiftCore

extension LiftCoreSuites {
    /// The set last logged, as the dock names it: a screen reader is told "Logged" when it changes, so it's a set a tap logged and never
    /// one that was held, skipped or left.
    @Suite("The set last logged")
    struct DockLoggedTests {
        typealias Session = LiveSessionTests
        typealias Tools = LiveSessionToolsTests
        typealias Refused = DockRefusalTests

        static func logged(_ screen: LiveSessionScreen) throws -> String? { try #require(screen.live).dock.logged }

        @Test(arguments: Refused.Kind.allCases) func itsTheOneATapLogged(_ kind: Refused.Kind) throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let dock = try Refused.front(kind, in: folder)
            let before = try Self.logged(try dock.show())
            #expect(before != dock.set)
            // Held twice, the second time with nothing new to say of it.
            _ = try Refused.type(kind, dock, "1e2")
            #expect(try Self.logged(try Refused.tap(kind, dock, at: 5)) == before)
            #expect(try Self.logged(try Refused.tap(kind, dock, at: 200)) == before)
            #expect(try Self.logged(try Refused.tap(kind, dock, at: 1000)) == dock.set)
            // The page made again, or a second tap, changes nothing.
            #expect(try Self.logged(try Refused.tap(kind, dock, at: 1005)) == dock.set)
            #expect(try Self.logged(try dock.show(at: 600_000)) == dock.set)
        }

        @Test(arguments: ["skipItem", "swap", "doNow"]) func aSetLeftIsntIt(_ action: String) throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let dock = try Refused.front(.warmup, in: folder)
            _ = try Refused.type(.warmup, dock, "1e2")
            _ = try Refused.tap(.warmup, dock, at: 5)
            _ = try Refused.tap(.warmup, dock, at: 10)
            var item = dock.item
            var exercise: String?
            if action == "swap" { exercise = try #require(try Tools.swapOptions(dock.app, item: item).options.first).exerciseID }
            if action == "doNow" {
                item = try #require(dock.app.live?.items.first { $0.id.uuidString != dock.item && !$0.sets.isEmpty }).id.uuidString
            }
            let screen = try Session.send(dock.app, Session.request(action, item: item, exercise: exercise), at: Session.at(dock.after) + 20)
            #expect(try Session.logger(screen).setID != dock.set)
            #expect(try Self.logged(screen) == nil)
        }

        /// Taken back it's no longer logged, so logging it again is news again.
        @Test func undoTakesItBack() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let dock = try Refused.front(.warmup, in: folder)
            #expect(try Self.logged(try dock.send("log")) == dock.set)
            #expect(try Self.logged(try dock.send("undo", at: 1000)) == nil)
            #expect(try Self.logged(try dock.send("log", at: 2000)) == dock.set)
            #expect(try Session.send(dock.app, Session.discard(dock.app), at: Session.at(dock.after + 3)).live == nil)
            let next = try Session.send(dock.app, Session.request("start"), at: Session.at(dock.after + 4))
            #expect(try Self.logged(next) == nil)
        }

        /// Undo says it's done by this one being gone, so a session that was opened again has it too.
        @Test func aSessionOpenedAgainKnowsWhatUndoTakesBack() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (first, _, _) = try Session.logged(in: folder)
            let set = try #require(first.live?.undoableSetID).uuidString
            let app = try Session.openApp(folder)
            let shown = try Session.send(app, Session.request("show"), at: Session.at(20))
            #expect(try Self.logged(shown) == set)
            #expect(try #require(shown.live).dock.rest?.logged?.undoes == set)
            #expect(try Self.logged(try Session.send(app, Session.request("undo"), at: Session.at(21))) == nil)
        }

        /// A tap that logs says whether it's in: Swift answers one that isn't too, and the app can't take that for a set that was saved.
        @Test(arguments: Refused.Kind.allCases) func aTapSaysWhetherItsIn(_ kind: Refused.Kind) throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let dock = try Refused.front(kind, in: folder)
            #expect(try dock.show().saved == nil)
            #expect(try Refused.type(kind, dock, "1e2").saved == nil)
            #expect(try Refused.tap(kind, dock, at: 5).saved == false, "A refused number holds it")
            #expect(try Refused.tap(kind, dock, at: 1000).saved == true)
            #expect(try Refused.tap(kind, dock, at: 1005).saved == true, "Tapped again, it's in all the same")
        }

        @Test func aSetThatIsntInFrontIsntSaved() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let dock = try Refused.front(.warmup, in: folder)
            #expect(try dock.send("skipItem").saved == nil)
            #expect(try dock.send("log", at: 1000).saved == false)
            #expect(try Session.send(dock.app, Session.discard(dock.app), at: Session.at(dock.after + 3)).saved == nil)
            #expect(try dock.send("log", at: 5000).saved == false, "Nor is one whose session is over")
        }

        @Test func aMissedThatAsksHowManyIsntSaved() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let dock = try Refused.front(.rated, in: folder)
            let asked = try dock.send("log", rating: "red")
            #expect(try Session.logger(asked).asksMissed && asked.saved == false)
            #expect(try dock.send("missedClose").saved == nil)
            #expect(try dock.send("log", rating: "red", reps: 2, at: 1000).saved == true)
        }

        /// What has no reps or load to log is named the same way: a hold, the sauna and the mobility test.
        @Test func aHoldTheSaunaAndTheTestAreNamedToo() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let sauna = try TodayScreenTests.seeded(in: folder, answers: Tools.withSauna)
            try Tools.debug(sauna, at: "heat")
            let heat = try Refused.dock(sauna, folder, try Session.send(sauna, Session.request("show")), after: 10)
            #expect(try Self.logged(try heat.send("heatRate", rating: "orange")) == heat.set)

            let other = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: other) }
            let (app, start) = try SessionMobilityTestTests.atTheTest(in: other)
            let test = try Refused.dock(app, other, start, after: 10)
            #expect(try Self.logged(try SessionMobilityTestTests.send(app, "testRate", place: 2)) != test.set)
            var screen = try SessionMobilityTestTests.send(app, "testSave")
            #expect(try Self.logged(screen) == test.set)
            // Taken again, it's open until it's saved again.
            screen = try Session.send(app, Session.request("retakeTest", item: test.item), at: Session.at(20))
            #expect(try Self.logged(screen) == nil)
            try SessionMobilityTestTests.send(app, "testRate", place: 2, at: Session.at(21))
            screen = try SessionMobilityTestTests.send(app, "testSave", at: Session.at(22))
            #expect(try Self.logged(screen) == test.set)
            let drill = try Session.logger(screen)
            #expect(drill.controls == "timed")
            #expect(try Self.logged(try Session.send(app, Session.request("logTimed", set: drill.setID), at: Session.at(60))) == drill.setID)
        }
    }
}
