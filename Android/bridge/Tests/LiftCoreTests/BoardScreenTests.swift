import BridgeSupport
import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore
import Testing

@testable import LiftCore

extension LiftCoreSuites {
    /// The scoreboard through the bridge, over `LiveSessionTests`' session: bench press, row and overhead press, each with two warm-ups.
    /// What it says is LiftEngine's (`BoardFactsTests`, `TapeFactsTests`); these are what crosses, that it goes by the session's own draft
    /// and look, and that it's a read.
    @Suite("The scoreboard over the bridge")
    struct BoardScreenTests {
        typealias Session = LiveSessionTests
        typealias Tools = LiveSessionToolsTests

        static func board(_ app: LiftApp, at millis: Int64 = Session.monday, zone: String = Session.oslo) throws -> BoardView? {
            try JSONDecoder().decode(BoardScreen.self, from: Data(app.boardJSON(nowMillis: millis, zoneID: zone).utf8)).board
        }

        @Test func withoutASessionThereIsNone() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            #expect(try Self.board(try TodayScreenTests.seeded(in: folder)) == nil)
        }

        @Test func theSetInFrontAndTheTapeBesideIt() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, start) = try Session.started(in: folder)
            let (live, logger) = (try #require(start.live), try Session.logger(start))
            let board = try #require(try Self.board(app))
            #expect(board.sessionID == live.id && board.pane == "set" && board.rest == nil && board.logger == nil)
            let set = try #require(board.set)
            #expect(set.itemID == logger.itemID && set.setID == logger.setID && set.name == live.focus?.name)
            #expect(set.block == "Main lifts" && set.muscle == "Chest" && set.style == nil && !set.superset)
            #expect(set.warmup && set.number == 1 && set.count == 2 && set.strip == ["now", "open"] && set.placeBlock == nil)
            #expect(set.exercise == 1 && set.exercises == 3 && set.prompt == "warmup" && set.lastTime == nil && set.holdSeconds == nil)

            let tape = board.tape
            #expect(tape.stage == "assessment" && tape.blockWeek == nil && !tape.resting && tape.restAfterSeconds != nil)
            #expect(tape.rows.map(\.itemID) == live.others.map(\.itemID) && tape.rows.map(\.name) == live.others.map(\.name))
            #expect(tape.rows.map(\.current) == [true, false, false] && tape.rows.map(\.shown) == [true, false, false])
            #expect(tape.rows.map(\.line.kind) == ["set", "sets", "sets"] && tape.rows[0].line.warmup && tape.rows[0].line.target != nil)
            #expect(tape.rows.allSatisfy { $0.warmups == [false, false] && $0.ticks.allSatisfy { $0.state == "open" } && !$0.done })
            #expect(tape.rows.map { $0.ticks.count } == [3, 3, 3])
            let starts = tape.rows.compactMap(\.startMillis)
            let doneBy = try #require(tape.doneByMillis)
            #expect(starts.count == 3 && starts == starts.sorted() && starts[0] == Session.monday && doneBy > starts[2])
            // Ten minutes on, what's left has moved ten minutes on.
            let later = try #require(try Self.board(app, at: Session.at(600)))
            #expect(later.tape.rows.map(\.startMillis) == starts.map { $0 + 600_000 } && later.tape.doneByMillis == doneBy + 600_000)
        }

        /// The weight that's set on the dock is the one the bar is drawn for.
        @Test func thePlatesGoByTheDocksWeight() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, start) = try Session.started(in: folder)
            var clock = 0
            let rated = try Session.toRatedSet(app, from: start, clock: &clock)
            let logger = try Session.logger(rated)
            for typed in ["60", "105", "20"] {
                let screen = try Session.send(app, Session.request("typeLoad", set: logger.setID, text: typed), at: Session.at(clock))
                let plates = try #require(try Self.board(app, at: Session.at(clock))?.set).plates
                #expect(plates?.perSide == Optional(try Session.logger(screen).platesPerSide ?? []).flatMap { $0.isEmpty ? nil : $0 }, "\(typed)")
                #expect(plates?.side == ["60": 20, "105": 42.5][typed] && plates?.bar == (typed == "20" ? nil : 20), "\(typed)")
            }
        }

        @Test func anotherExerciseThatsLookedAt() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, _) = try Session.started(in: folder)
            let ids = try LiveSessionLookTests.ids(app)
            _ = try LiveSessionLookTests.show(app, ids[2])
            let board = try #require(try Self.board(app))
            #expect(board.pane == "exercise" && board.set == nil && board.tape.rows.map(\.shown) == [false, false, true])
            #expect(board.tape.rows.map(\.current) == [true, false, false])
            _ = try LiveSessionLookTests.show(app, nil)
            #expect(try Self.board(app)?.pane == "set")
        }

        /// While a rest runs, its board. Once its time is up the set after it, with that set's numbers, though nothing was sent.
        @Test func theRestAndTheSetAfterIt() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, start) = try Session.started(in: folder)
            let logger = try Session.logger(start)
            let logged = try Session.send(app, Session.request("log", set: logger.setID), at: Session.at(10))
            let rest = try #require(logged.live?.dock.rest)
            let board = try #require(try Self.board(app, at: Session.at(11)))
            #expect(board.pane == "rest" && board.set == nil && board.rest?.exercise == 1 && board.rest?.exercises == 3)
            #expect(board.rest?.name == start.live?.focus?.name && board.rest?.nextPlates?.perSide == rest.next?.platesPerSide)
            #expect(board.tape.resting && board.tape.rows[0].line.kind == "restThenSet" && board.tape.rows[0].line.number == 2)
            #expect(board.tape.rows[0].warmups == [true, false] && board.tape.rows[0].startMillis == nil)
            #expect(board.tape.restAfterSeconds.map(Int64.init) == (rest.endsAtMillis - Session.at(10)) / 1000)

            let after = rest.endsAtMillis + 1000
            let next = try #require(try Self.board(app, at: after))
            #expect(next.pane == "set" && next.set?.number == 2 && next.set?.setID != logger.setID && !next.tape.resting)
            #expect(next.set?.strip == ["done", "now"])
            let shown = try Session.logger(try Session.send(app, Session.request("show"), at: after))
            #expect(next.set?.setID == shown.setID && next.set?.plates?.perSide == shown.platesPerSide)
        }

        /// It changes nothing: not the session, its file, the numbers on the dock or the revision.
        @Test func itsARead() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, start) = try Session.started(in: folder)
            let screen = try Session.send(app, Session.request("typeLoad", set: try Session.logger(start).setID, text: "52.5"), at: Session.at(5))
            let (session, look) = (try Tools.session(app), app.look)
            let file = try Data(contentsOf: Session.liveFile(folder))
            for second in [5, 6, 4000] { _ = try Self.board(app, at: Session.at(second)) }
            #expect(try Tools.session(app) == session && app.draft.loadKg == 52.5 && app.look == look)
            #expect(try Data(contentsOf: Session.liveFile(folder)) == file)
            let again = try Session.send(app, Session.request("show"), at: Session.at(5))
            #expect(again.status.revision == screen.status.revision && again.live?.dock == screen.live?.dock)
        }

        /// A drop set in front is named on the board and on the tape, which has its first set alone.
        @Test func aStyledSet() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            try Tools.debug(app, at: "drop-set")
            let board = try #require(try Self.board(app))
            let set = try #require(board.set)
            #expect(set.style == "dropSet" && set.block == nil && !set.superset && set.prompt == "rate")
            let row = board.tape.rows.first { $0.current }
            let line = try #require(row).line
            #expect(line.kind == "set" && line.style == "dropSet" && line.target?.parts.isEmpty == true)
        }

        /// The question comes before the first drill, and once it's answered the drill, whose clock is the dock's.
        @Test func theQuestionAndThenTheHold() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder, answers: Tools.withSauna)
            try Tools.debug(app, at: "mobility")
            // Mobility begins with its test: past it, to the first drill, held as a plank would be.
            app.live?.items.removeAll { $0.mobilityTest != nil }
            let drill = try #require(try Tools.session(app).current?.item)
            for index in try Tools.session(app).items[drill].sets.indices { app.live?.items[drill].sets[index].prescription.seconds = 30 }
            let asked = try #require(try Self.board(app, at: Session.at(1)))
            #expect(asked.pane == "mobility" && asked.set == nil && asked.logger == nil && asked.tape.rows[drill].current)

            let answered = try Session.send(app, Session.request("mobilityDo"), at: Session.at(2))
            let ready = try #require(try Self.board(app, at: Session.at(2)))
            #expect(ready.pane == "set" && ready.set?.prompt == "hold" && ready.set?.holdSeconds == 30)
            _ = try Session.send(app, Session.request("startTimer", set: try Session.logger(answered).setID), at: Session.at(10))
            let holding = try #require(try Self.board(app, at: Session.at(12))?.set)
            #expect(holding.prompt == "holding" && holding.holdSeconds == nil && holding.setID == ready.set?.setID)
        }

        /// A training block's session has its week, and its deload has the word alone.
        @Test func aBlocksWeek() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, _) = try Session.started(in: folder)
            app.live?.plan.assessment = false
            app.live?.plan.week = 2
            let third = try #require(try Self.board(app)).tape
            #expect(third.stage == "week" && third.blockWeek == 3)
            app.live?.plan.deload = true
            let last = try #require(try Self.board(app)).tape
            #expect(last.stage == "deload" && last.blockWeek == nil)
        }

        /// What the board has no size for is the dock's, by name; a mobility test says how it's done.
        @Test func theLoggersPane() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            try Tools.debug(app, at: "cardio")
            let cardio = try #require(try Self.board(app))
            let current = try #require(try Tools.session(app).current?.item)
            #expect(cardio.pane == "logger" && cardio.logger == BoardLoggerView(name: cardio.tape.rows[current].name, instructions: nil))
            #expect(cardio.tape.rows[current].line.kind == "cardio" && cardio.tape.rows[current].line.words?.isEmpty == false)
            app.live?.items[current].exerciseID = MobilityTest.hip9090.exerciseID
            let test = try #require(try Self.board(app)?.logger)
            #expect(test.instructions == MobilityTest.hip9090.instructions && test.name == MobilityTest.hip9090.exercise.name)
        }

        /// Every set done: the logger with nothing of its own, and a tape with nothing to come.
        @Test func aFinishedSession() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, start) = try Session.started(in: folder)
            var clock = 0
            _ = try Session.logEverything(app, from: start, clock: &clock)
            let board = try #require(try Self.board(app, at: Session.at(clock)))
            #expect(board.pane == "logger" && board.logger == nil && board.set == nil && board.rest == nil)
            #expect(board.tape.doneByMillis == nil && board.tape.restAfterSeconds == nil)
            #expect(board.tape.rows.allSatisfy { $0.done && $0.line.kind == "done" && !$0.current && $0.startMillis == nil })
            #expect(board.tape.rows.flatMap(\.ticks).allSatisfy { $0.state == "done" && $0.rating != nil })
        }

        /// Each case of the facts has its own word over the bridge, and its fields beside it.
        @Test func everyCaseHasItsWord() throws {
            let place = SetPosition(isWarmup: false, isFast: true, number: 1, count: 2)
            let target = SetLineFacts(amount: .duration(seconds: 45), parts: [])
            let lines: [(TapeFacts.Line, String)] = [
                (.set(place, style: .dropSet, target: target), "set"), (.restThenSet(place, style: .restPause), "restThenSet"),
                (.mobilityTest, "mobilityTest"), (.restThenMobility, "restThenMobility"), (.cardio("20 min · steady"), "cardio"),
                (.restThenCardio, "restThenCardio"), (.done, "done"), (.skipped, "skipped"),
                (.sets(count: 2, reps: 1, seconds: 45, styled: "2 × 45 s, then 2 fast", load: .added(10)), "sets"), (.block(.cooldown), "block"),
            ]
            for (line, kind) in lines {
                let view = try TapeLineView(line, unit: .kg)
                #expect(view.kind == kind)
                #expect((view.number != nil) == (kind.hasSuffix("Set") || kind == "set") && view.fast == (view.number != nil), "\(kind)")
                #expect((view.target != nil) == (kind == "set") && (view.sets != nil) == (kind == "sets"), "\(kind)")
                #expect((view.words != nil) == (kind == "cardio" || kind == "block"), "\(kind)")
            }
            #expect(try TapeLineView(lines[0].0, unit: .kg).style == "dropSet" && TapeLineView(lines[1].0, unit: .kg).style == "restPause")
            let sets = try TapeLineView(lines[8].0, unit: .kg)
            #expect(sets.seconds == 45 && sets.reps == 1 && sets.styled != nil && sets.load == LoadView(kind: .added, amount: 10, unit: "kg"))
            #expect(try TapeLineView(lines[9].0, unit: .kg).words == SessionBlockKind.cooldown.label)
            let ticks: [TapeFacts.Tick.State] = [.done(.red), .done(nil), .now, .next, .open, .skipped]
            #expect(ticks.map { TickView(TapeFacts.Tick($0)).state } == ["done", "done", "now", "next", "open", "skipped"])
            #expect(ticks.map { TickView(TapeFacts.Tick($0)).rating } == ["red", nil, nil, nil, nil, nil])
            #expect(TickView(TapeFacts.Tick(.open, fast: true)).fast)
            let prompts: [BoardFacts.Prompt] = [
                .rate, .warmup, .fast, .stopAtFormBreakdown, .asManyAsYouCan, .hold(seconds: 45), .holding, .logWhenDone,
            ]
            #expect(prompts.map(LiveSessionBuilder.token) == ["rate", "warmup", "fast", "stop", "max", "hold", "holding", "log"])
        }
    }
}
