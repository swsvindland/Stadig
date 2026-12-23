import ExerciseLibrary
import Foundation
import LiftEngine
import Testing

@testable import LiftCore

extension LiftCoreSuites {
    /// Looking at another exercise through the bridge: the request names it (`SessionRequest.look`), and the screen shows it for as
    /// long as iOS's page would. The rules are LiftEngine's (`SessionLookTests`); these are what crosses, and that the look is never
    /// more than what is shown.
    @Suite("Looking at another exercise in the live session")
    struct LiveSessionLookTests {
        typealias Session = LiveSessionTests
        typealias Tools = LiveSessionToolsTests

        static func ids(_ app: LiftApp) throws -> [String] { try Tools.session(app).items.map(\.id.uuidString) }

        /// What the screen shows for `look`, asked for with nothing else.
        static func show(_ app: LiftApp, _ look: String?, at millis: Int64 = Session.monday) throws -> LiveView {
            try #require(try Session.send(app, Session.request("show", look: look), at: millis).live)
        }

        /// Logs every set of the exercise in front, skipping the rests between them; the last one's rest is left running.
        static func finishFirst(_ app: LiftApp, from screen: LiveSessionScreen, clock: inout Int) throws -> LiveSessionScreen {
            var screen = screen
            let first = try #require(try ids(app).first)
            for _ in 0..<20 {
                if screen.live?.others.first(where: { $0.itemID == first })?.done == true { return screen }
                clock += 1
                if screen.live?.dock.kind == "rest" { screen = try Session.send(app, Session.request("restSkip"), at: Session.at(clock)) }
                let logger = try Session.logger(screen)
                screen = try Session.send(
                    app, Session.request("log", set: logger.setID, rating: logger.kind == "rated" ? "orange" : nil), at: Session.at(clock))
            }
            Issue.record("The first exercise didn't finish")
            return screen
        }

        // MARK: What shows

        @Test func aLaterExerciseShowsInPlaceOfTheCurrentOne() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, start) = try Session.started(in: folder)
            let ids = try Self.ids(app)
            let names = try #require(start.live).others.map(\.name)
            let (before, session) = (try #require(start.live), try Tools.session(app))
            let file = try Data(contentsOf: Session.liveFile(folder))
            #expect(before.look == nil && before.others.map(\.shown) == [true, false, false])

            let screen = try Session.send(app, Session.request("show", look: ids[2]))
            let live = try #require(screen.live)
            #expect(live.focus?.itemID == ids[2] && live.focus?.name == names[2])
            #expect(live.focus?.sets.isEmpty == false && live.focus?.sets.contains { $0.state == "now" || $0.editable } == false)
            #expect(live.look?.itemID == ids[2])
            #expect(live.look?.doNow == DoNowView(offered: true, words: "\(names[0]) waits until it's done.", retake: false))
            #expect(live.look?.back == BackView(name: names[0], state: "now"))
            // The row that shows and the one being done are two rows now, and what's next is the current one's to say.
            #expect(live.others.map(\.shown) == [false, false, true] && live.others.map(\.current) == [true, false, false])
            #expect(before.next != nil && live.next == nil)
            // The dock still logs the set in front.
            #expect(live.dock == before.dock && live.exercise == 1)
            // Looking is no change: not to the session, its file or the revision.
            #expect(screen.status.revision == start.status.revision)
            #expect(try Tools.session(app) == session && Data(contentsOf: Session.liveFile(folder)) == file)
            // Asked again without it, the page follows the session.
            #expect(try Self.show(app, nil) == before)
        }

        @Test func theCurrentExerciseIsNoLook() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, start) = try Session.started(in: folder)
            let ids = try Self.ids(app)
            #expect(try Self.show(app, ids[0]) == start.live)
            // From another one too: opening the one in front is going back to it.
            #expect(try Self.show(app, ids[2]).look != nil)
            #expect(try Self.show(app, ids[0]) == start.live)
        }

        @Test func aFinishedExerciseShowsItsSetsToCorrect() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, start) = try Session.started(in: folder)
            let ids = try Self.ids(app)
            var clock = 0
            let resting = try #require(try Self.finishFirst(app, from: start, clock: &clock).live)
            #expect(resting.dock.kind == "rest")

            var screen = try Session.send(app, Session.request("show", look: ids[0]), at: Session.at(clock))
            var live = try #require(screen.live)
            #expect(live.focus?.itemID == ids[0])
            #expect(live.look?.doNow == DoNowView(offered: false, words: "Done. Tap a set to correct it.", retake: false))
            // Resting, the one in front is what's up next.
            #expect(live.look?.back == BackView(name: resting.others[1].name, state: "upNext"))
            #expect(live.dock.kind == "rest" && live.dock.rest?.endsAtMillis == resting.dock.rest?.endsAtMillis)

            // A set is corrected from there, with the sheet every correction has, and the page stays.
            let set = try #require(live.focus?.sets.last { $0.editable })
            screen = try Session.send(app, Session.request("editOpen", set: set.setID, item: ids[0], look: ids[0]), at: Session.at(clock))
            #expect(screen.edit?.setID == set.setID && screen.live?.look?.itemID == ids[0])
            let logged = try #require(screen.edit?.reps)
            screen = try Session.send(
                app, Session.request("reps", set: set.setID, item: ids[0], step: -1, draft: "edit", look: ids[0]), at: Session.at(clock))
            #expect(screen.edit?.reps == logged - 1)
            screen = try Session.send(app, Session.request("editSave", set: set.setID, item: ids[0], look: ids[0]), at: Session.at(clock))
            live = try #require(screen.live)
            #expect(screen.edit == nil && live.look?.itemID == ids[0])
            #expect(live.focus?.sets.first { $0.setID == set.setID }?.line.reps == logged - 1)
        }

        @Test func anExerciseNotInTheSessionShowsTheCurrentOne() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, start) = try Session.started(in: folder)
            let ids = try Self.ids(app)
            #expect(try Self.show(app, UUID().uuidString) == start.live)
            #expect(try Self.show(app, "not an id") == start.live)
            // Looked at, then gone from the session.
            #expect(try Self.show(app, ids[2]).look != nil)
            app.live?.items.remove(at: 2)
            let live = try Self.show(app, ids[2])
            #expect(live.look == nil && live.focus?.itemID == ids[0])
        }

        @Test func withNoSessionThereIsNothingToLookAt() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            #expect(try Session.send(app, Session.request("show", look: UUID().uuidString)).live == nil)
        }

        /// Every set done: the page rests on the last exercise, and another opens from there.
        @Test func aFinishedSessionIsLookedThrough() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, start) = try Session.started(in: folder)
            let ids = try Self.ids(app)
            var clock = 0
            let done = try #require(try Session.logEverything(app, from: start, clock: &clock).live)
            #expect(done.dock.kind == "done" && done.focus?.itemID == ids[2] && done.options == nil && done.look == nil)
            #expect(done.others.map(\.shown) == [false, false, true])
            let live = try Self.show(app, ids[0], at: Session.at(clock))
            #expect(live.focus?.itemID == ids[0] && live.look?.back == BackView(name: done.others[2].name, state: "done"))
            #expect(live.dock == done.dock)
            // Its menu is there again, for the exercise that shows.
            #expect(live.options?.addSet == true && live.options?.doNow == false)
            // The last one is where the page rests, so it isn't a look.
            #expect(try Self.show(app, ids[2], at: Session.at(clock)) == done)
        }

        /// The session's menu acts on the exercise that shows. "Do this now" is on the page, so the menu leaves it out, as iOS's does.
        @Test func theMenuIsTheShownExercises() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, start) = try Session.started(in: folder)
            let ids = try Self.ids(app)
            app.live?.items[1].plan.supersetGroup = 7
            app.live?.items[2].plan.supersetGroup = 7
            #expect(start.live?.options?.split == false)
            let live = try Self.show(app, ids[2])
            #expect(live.options?.split == true && live.options?.skip == true && live.options?.doNow == false)
            #expect(live.others[2].options.doNow)
            let (current, partner) = (live.others[0].name, live.others[1].name)
            #expect(live.look?.doNow?.words == "A superset with \(partner), which goes first. \(current) waits until they're done.")
        }

        // MARK: How long it lasts

        @Test func aRestGoesOnAndEndsWhileLooking() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, start) = try Session.started(in: folder)
            let ids = try Self.ids(app)
            let logger = try Session.logger(start)
            _ = try Session.send(app, Session.request("log", set: logger.setID, rating: logger.kind == "rated" ? "orange" : nil), at: Session.at(1))
            var live = try Self.show(app, ids[2], at: Session.at(2))
            #expect(live.look?.back.state == "upNext" && live.dock.kind == "rest")
            live = try #require(try Session.send(app, Session.request("restMore", look: ids[2]), at: Session.at(3)).live)
            #expect(live.look?.itemID == ids[2])
            // Run out, with nothing sent but the look at the screen.
            let ends = try #require(live.dock.rest?.endsAtMillis)
            live = try Self.show(app, ids[2], at: ends + 1000)
            #expect(live.look?.itemID == ids[2] && live.look?.back.state == "now" && live.dock.kind == "logger")
        }

        @Test func loggingUndoingAndSkippingEndIt() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, start) = try Session.started(in: folder)
            let ids = try Self.ids(app)
            let logger = try Session.logger(start)
            _ = try Self.show(app, ids[2])
            var screen = try Session.send(
                app, Session.request("log", set: logger.setID, rating: logger.kind == "rated" ? "orange" : nil, look: ids[2]), at: Session.at(1))
            #expect(screen.live?.look == nil && screen.live?.focus?.itemID == ids[0])
            // Undone, the session is as it was when the look was opened: it stays over.
            screen = try Session.send(app, Session.request("undo", set: logger.setID), at: Session.at(2))
            #expect(screen.live?.look == nil && screen.live?.focus?.itemID == ids[0])

            _ = try Session.send(app, Session.request("log", set: logger.setID, rating: logger.kind == "rated" ? "orange" : nil), at: Session.at(3))
            #expect(try Self.show(app, ids[2], at: Session.at(4)).look != nil)
            screen = try Session.send(app, Session.request("undo", set: logger.setID, look: ids[2]), at: Session.at(5))
            #expect(screen.live?.look == nil)

            // Skipped while it's looked at: done with, so back to the session.
            #expect(try Self.show(app, ids[2], at: Session.at(6)).look != nil)
            screen = try Session.send(app, Session.request("skipItem", item: ids[2], look: ids[2]), at: Session.at(7))
            #expect(screen.live?.look == nil && screen.live?.others[2].skipped == true)
            // Opened once it's skipped, it shows, and says why it isn't offered.
            let live = try Self.show(app, ids[2], at: Session.at(8))
            #expect(live.look?.doNow == DoNowView(offered: false, words: "Skipped. To do it after all, add a set from its menu.", retake: false))
        }

        /// The look is held between requests, so it lasts as iOS's does: opened skipped, given a set and skipped again, it still shows.
        @Test func changingTheExerciseLookedAtStaysOnIt() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, _) = try Session.started(in: folder)
            let ids = try Self.ids(app)
            _ = try Session.send(app, Session.request("skipItem", item: ids[2]))
            #expect(try Self.show(app, ids[2]).look != nil)
            var screen = try Session.send(app, Session.request("addSet", item: ids[2], look: ids[2]))
            #expect(screen.live?.look?.doNow?.offered == true)
            screen = try Session.send(app, Session.request("skipItem", item: ids[2], look: ids[2]))
            #expect(screen.live?.look?.itemID == ids[2] && screen.live?.look?.doNow?.offered == false)

            // Swapped, the item is the same one with another exercise in it.
            #expect(try Self.show(app, ids[1]).look != nil)
            let exercise = try #require(try Tools.swapOptions(app, item: ids[1]).options.first)
            screen = try Session.send(app, Session.request("swap", item: ids[1], exercise: exercise.exerciseID, look: ids[1]))
            #expect(screen.live?.look?.itemID == ids[1] && screen.live?.focus?.name == exercise.name)
        }

        /// A tap on the row that already shows opens it again, as iOS's does: from then on the look lasts by how the session stands now.
        @Test func theRowThatShowsTappedAgainOpensItAfresh() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, _) = try Session.started(in: folder)
            let ids = try Self.ids(app)
            _ = try Session.send(app, Session.request("skipItem", item: ids[2]))
            var screen = try Session.send(app, Session.request("look", look: ids[2]))
            #expect(screen.live?.look?.itemID == ids[2])
            screen = try Session.send(app, Session.request("addSet", item: ids[2], look: ids[2]))
            // Opened again while it has a set to do: skipping it now is being done with it.
            screen = try Session.send(app, Session.request("look", look: ids[2]))
            #expect(screen.live?.look?.itemID == ids[2])
            screen = try Session.send(app, Session.request("skipItem", item: ids[2], look: ids[2]))
            #expect(screen.live?.look == nil && screen.live?.focus?.itemID == ids[0])
            // Named by none, or by the one in front, it's the way back.
            _ = try Session.send(app, Session.request("look", look: ids[1]))
            #expect(try Session.send(app, Session.request("look")).live?.look == nil)
            #expect(try Session.send(app, Session.request("look", look: ids[0])).live?.look == nil)
        }

        /// The app closed and opened again: Kotlin still has the id, and the handle that reads the file opens it afresh.
        @Test func aNewHandleOpensTheOneNamed() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, _) = try Session.started(in: folder)
            let ids = try Self.ids(app)
            let live = try Self.show(app, ids[2])
            // The file holds the session as the tests left it, without the exercise they took out.
            try app.writeLive(app.live)
            let again = try Session.openApp(folder)
            #expect(try Self.show(again, ids[2]) == live)
            #expect(try Self.show(try Session.openApp(folder), nil).look == nil)
        }

        // MARK: Do this now

        @Test func doingItNowMovesItOnceAndEndsTheLook() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, start) = try Session.started(in: folder)
            let ids = try Self.ids(app)
            _ = try Self.show(app, ids[2])
            var screen = try Session.send(app, Session.request("doNow", item: ids[2], look: ids[2]))
            #expect(try Self.ids(app) == [ids[2], ids[0], ids[1]])
            #expect(screen.live?.look == nil && screen.live?.focus?.itemID == ids[2] && screen.live?.dock.logger?.itemID == ids[2])
            #expect(screen.status.revision == start.status.revision + 1)
            // A second tap, still naming the look or not: nothing moves again.
            for look in [ids[2], nil] {
                screen = try Session.send(app, Session.request("doNow", item: ids[2], look: look))
                #expect(try Self.ids(app) == [ids[2], ids[0], ids[1]] && screen.status.revision == start.status.revision + 1)
                #expect(screen.live?.look == nil)
            }
        }

        /// A superset's second half: its partner comes to the front with it, so it isn't the current one, and a second tap still finds
        /// it as it left it.
        @Test func doingAPairNowTwiceMovesItOnce() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, _) = try Session.started(in: folder)
            app.live?.items[1].plan.supersetGroup = 7
            app.live?.items[2].plan.supersetGroup = 7
            let ids = try Self.ids(app)
            _ = try Self.show(app, ids[2])
            let screen = try Session.send(app, Session.request("doNow", item: ids[2], look: ids[2]))
            #expect(try Self.ids(app) == [ids[1], ids[2], ids[0]])
            #expect(screen.live?.look == nil && screen.live?.focus?.itemID == ids[1])
            // Tapped again a moment later, once the first has been answered.
            _ = try Session.send(app, Session.request("doNow", item: ids[2]), at: Session.at(1))
            #expect(try Self.ids(app) == [ids[1], ids[2], ids[0]])
            // Its page says why there's no button: it comes up by itself.
            let live = try Self.show(app, ids[2])
            #expect(live.look?.doNow?.offered == false)
            #expect(live.look?.doNow?.words == "A superset with \(live.others[0].name). You alternate, so it comes up by itself.")
        }

        @Test func aLookThatCantBeSavedIsLeftAsItWas() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, _) = try Session.started(in: folder)
            let ids = try Self.ids(app)
            let live = try Self.show(app, ids[2])
            try FileManager.default.removeItem(at: Session.liveFile(folder))
            try FileManager.default.createDirectory(at: Session.liveFile(folder), withIntermediateDirectories: false)
            #expect(Session.isStorageProblem { _ = try Session.send(app, Session.request("doNow", item: ids[2], look: ids[2])) })
            #expect(try Self.ids(app) == ids)
            #expect(try Self.show(app, ids[2]) == live)
        }
    }
}
