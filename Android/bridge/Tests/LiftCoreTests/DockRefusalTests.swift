import Foundation
import LiftEngine
import SystemCore
import Testing

@testable import LiftCore

extension LiftCoreSuites {
    /// A number typed into the dock as something it can't be, with the tap that would log the set right behind it: the set would be
    /// logged at a number nobody typed. So that tap logs nothing, whatever kind of set it is, and the next logs what shows.
    @Suite("The dock's refused number")
    struct DockRefusalTests {
        typealias Session = LiveSessionTests
        typealias Tools = LiveSessionToolsTests

        enum Kind: String, CaseIterable { case warmup, fast, repOut, rated, failed, restPause, dropSet, cardio }

        /// A set in front, and what its requests name. `after` is seconds since the session's start.
        struct Dock {
            let app: LiftApp
            let folder: URL
            let item: String
            let set: String
            let after: Int

            /// `at` is milliseconds after it came up.
            @discardableResult
            func send(
                _ action: String, rating: String? = nil, reps: Int? = nil, step: Int? = nil, text: String? = nil, part: Int? = nil,
                field: String? = nil, exercise: String? = nil, at millis: Int64 = 0
            ) throws -> LiveSessionScreen {
                try Session.send(
                    app,
                    Session.request(
                        action, set: set, item: item, rating: rating, reps: reps, step: step, text: text, part: part, exercise: exercise,
                        field: field), at: Session.at(after) + millis)
            }

            func show(at millis: Int64 = 0) throws -> LiveSessionScreen {
                try Session.send(app, Session.request("show"), at: Session.at(after) + millis)
            }

            var logged: LoggedSet? { app.live?.items.flatMap(\.sets).first { $0.id.uuidString == set }?.logged }
            var piece: ConditioningLog? { app.live?.items.first { $0.id.uuidString == item }?.conditioning }
            func file() throws -> Data { try Data(contentsOf: Session.liveFile(folder)) }
        }

        static func dock(_ app: LiftApp, _ folder: URL, _ screen: LiveSessionScreen, after: Int) throws -> Dock {
            let logger = try Session.logger(screen)
            return Dock(app: app, folder: folder, item: logger.itemID, set: logger.setID, after: after)
        }

        static func front(_ kind: Kind, in folder: URL) throws -> Dock {
            switch kind {
            case .warmup, .fast, .repOut:
                let (app, _) = try Session.started(in: folder)
                if kind == .fast { app.live?.items[0].sets[0].prescription.kind = .fast }
                if kind == .repOut { app.live?.items[0].sets[0].prescription.kind = .repOut }
                let screen = try Session.send(app, Session.request("show"))
                #expect(try Session.logger(screen).kind == kind.rawValue)
                return try dock(app, folder, screen, after: 10)
            case .rated, .failed:
                let (app, start) = try Session.started(in: folder)
                var clock = 0
                let dock = try dock(app, folder, try Session.toRatedSet(app, from: start, clock: &clock), after: clock + 10)
                // Under what it asks, Missed logs without asking how many.
                if kind == .failed { try dock.send("reps", step: -1) }
                return dock
            case .restPause, .dropSet:
                let app = try TodayScreenTests.seeded(in: folder)
                try Tools.debug(app, at: kind == .dropSet ? "drop-set" : "rest-pause")
                return try dock(app, folder, try Session.send(app, Session.request("show")), after: 10)
            case .cardio:
                return try cardio(in: folder, last: CardioNumbers(intensity: 8, amount: 90))
            }
        }

        /// The cardio piece at "How did it go?", ten seconds after Done.
        static func cardio(in folder: URL, last: CardioNumbers?) throws -> Dock {
            let (app, start) = try Tools.atCardio(in: folder, last: last)
            let dock = try dock(app, folder, start, after: 30)
            let screen = try dock.send("conditioningDone", at: -10_000)
            #expect(try Tools.cardio(screen).stage == "confirming")
            return dock
        }

        static let load = RefusedNumber(number: "load", part: nil)
        static let amount = RefusedNumber(number: "amount", part: nil)

        /// Types what the number can't be, or can.
        static func type(_ kind: Kind, _ dock: Dock, _ text: String, at millis: Int64 = 0) throws -> LiveSessionScreen {
            switch kind {
            case .restPause: try dock.send("typePartReps", text: text, part: 0, at: millis)
            case .dropSet: try dock.send("typePartLoad", text: text, part: 1, at: millis)
            case .cardio: try dock.send("cardioType", text: text, field: "amount", at: millis)
            default: try dock.send("typeLoad", text: text, at: millis)
            }
        }
        static func number(_ kind: Kind) -> RefusedNumber {
            switch kind {
            case .restPause: RefusedNumber(number: "reps", part: 0)
            case .dropSet: RefusedNumber(number: "load", part: 1)
            case .cardio: amount
            default: load
            }
        }

        /// What logs it: Done, "Log N reps", or how it felt.
        static func tap(_ kind: Kind, _ dock: Dock, at millis: Int64) throws -> LiveSessionScreen {
            switch kind {
            case .warmup, .fast, .repOut: try dock.send("log", at: millis)
            case .failed: try dock.send("log", rating: "red", at: millis)
            case .rated, .restPause, .dropSet: try dock.send("log", rating: "orange", at: millis)
            case .cardio: try dock.send("cardioRate", rating: "orange", at: millis)
            }
        }

        /// The number as the dock shows it, and as it's logged.
        static func shown(_ kind: Kind, _ screen: LiveSessionScreen) throws -> Double {
            let logger = try Session.logger(screen)
            switch kind {
            case .restPause: return Double(try #require(logger.parts).parts[0].reps)
            case .dropSet:
                let parts = try #require(logger.parts).parts
                return try #require(parts[1].amount)
            case .cardio:
                let floors = try Tools.field(screen, "amount").number
                return try #require(Double(floors))
            default: return try #require(logger.load?.amount)
            }
        }
        static func logged(_ kind: Kind, _ dock: Dock) throws -> Double? {
            switch kind {
            case .restPause: return dock.logged?.parts?.first.map { Double($0.reps) }
            case .dropSet: return dock.logged?.parts?.last?.loadKg
            case .cardio: return dock.piece?.numbers?.amount
            default: return dock.logged?.loadKg
            }
        }

        /// A mark in a load is a decimal's, however many digits come after it: a small plate is 1.250 kg.
        @Test func aLoadsMarkIsADecimals() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let dock = try Self.front(.rated, in: folder)
            #expect(try Self.shown(.rated, Self.type(.rated, dock, "1.250")) == 1.25)
        }

        @Test(arguments: Kind.allCases) func theTapBehindARefusedNumberLogsNothing(_ kind: Kind) throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let dock = try Self.front(kind, in: folder)
            let before = try dock.show()
            let (number, file) = (try Self.shown(kind, before), try dock.file())

            var screen = try Self.type(kind, dock, "1e2")
            #expect(try Session.logger(screen).refused == [Self.number(kind)] && Self.shown(kind, screen) == number)
            // The rating, in the queue right behind it, and the second of a double tap.
            for millis in [5, 200] as [Int64] {
                screen = try Self.tap(kind, dock, at: millis)
                let logger = try Session.logger(screen)
                #expect(logger.setID == dock.set && logger.refused == [Self.number(kind)])
                #expect(try Self.shown(kind, screen) == number && Self.logged(kind, dock) == nil)
                #expect(screen.status.revision == before.status.revision)
            }
            #expect(try dock.file() == file)

            // Read, the next logs the number that shows, once however often it arrives.
            screen = try Self.tap(kind, dock, at: 900)
            #expect(try Self.logged(kind, dock) == number && screen.status.revision == before.status.revision + 1)
            let log = (set: dock.logged, piece: dock.piece)
            screen = try Self.tap(kind, dock, at: 905)
            #expect(dock.logged == log.set && dock.piece == log.piece && screen.status.revision == before.status.revision + 1)
        }

        /// The reason is news once: with the number that was refused, not again with the tap behind it. A tap that waits later is news again.
        @Test(arguments: Kind.allCases) func theReasonIsNewsOnceForTheTapThatBroughtIt(_ kind: Kind) throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let dock = try Self.front(kind, in: folder)
            #expect(try Session.logger(try dock.show()).refusedNews == 0)
            #expect(try Session.logger(try Self.type(kind, dock, "1e2")).refusedNews == 1)
            #expect(try Session.logger(try Self.tap(kind, dock, at: 5)).refusedNews == 1)
            #expect(try Session.logger(try Self.tap(kind, dock, at: 200)).refusedNews == 1)
            // Refused again, and only then a tap, a good while after: that one waits as well, and says why.
            #expect(try Session.logger(try Self.type(kind, dock, "9x9", at: 1000)).refusedNews == 2)
            let screen = try Self.tap(kind, dock, at: 60_000)
            #expect(try Session.logger(screen).refusedNews == 3 && Self.logged(kind, dock) == nil)
            _ = try Self.tap(kind, dock, at: 61_000)
            #expect(try Self.logged(kind, dock) != nil)
        }

        /// Put right it logs at the first tap, and so it does typed as the number that shows already.
        @Test(arguments: Kind.allCases) func typedAgainItLogsAtOnce(_ kind: Kind) throws {
            for same in [true, false] {
                let folder = try TodayScreenTests.makeFolder()
                defer { try? FileManager.default.removeItem(at: folder) }
                let dock = try Self.front(kind, in: folder)
                let number = try Self.shown(kind, try dock.show())
                _ = try Self.type(kind, dock, "1e2")
                _ = try Self.tap(kind, dock, at: 5)
                let typed = same ? number : kind == .restPause ? 5 : kind == .cardio ? 95 : 12.5
                let screen = try Self.type(kind, dock, typed.formatted(.number.locale(Locale(identifier: "en_US_POSIX"))), at: 10)
                #expect(try Session.logger(screen).refused == [] && Self.shown(kind, screen) == typed)
                _ = try Self.tap(kind, dock, at: 15)
                #expect(try Self.logged(kind, dock) == typed)
            }
        }

        @Test func aStepAnswersOneToo() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let dock = try Self.front(.rated, in: folder)
            try dock.send("typeReps", text: "eight")
            #expect(try Session.logger(try Self.type(.rated, dock, "1e2")).refused == [RefusedNumber(number: "reps", part: nil), Self.load])
            #expect(try Session.logger(try dock.send("load", step: 1)).refused == [RefusedNumber(number: "reps", part: nil)])
            #expect(try Session.logger(try dock.send("reps", step: 1)).refused == [])
            _ = try Self.tap(.rated, dock, at: 5)
            #expect(dock.logged != nil)
        }

        // MARK: Missed

        /// Missed asks how many first, over the dock and its reason: the tap that commits a refused number doesn't.
        @Test func missedOverARefusedNumberDoesntAskYet() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let dock = try Self.front(.rated, in: folder)
            let load = try Self.shown(.rated, try dock.show())
            _ = try Self.type(.rated, dock, "1e2")
            for millis in [5, 200] as [Int64] {
                let logger = try Session.logger(try dock.send("log", rating: "red", at: millis))
                #expect(!logger.asksMissed && logger.refused == [Self.load] && logger.refusedNews == 1)
            }
            // A pick from a question that isn't up any more is a tap like another.
            _ = try Self.type(.rated, dock, "1e2", at: 1000)
            #expect(try Session.logger(try dock.send("log", rating: "red", reps: 2, at: 1005)).setID == dock.set && dock.logged == nil)

            #expect(try Session.logger(try dock.send("log", rating: "red", at: 2000)).asksMissed)
            // The page made again finds the question up.
            #expect(try Session.logger(try dock.show(at: 2500)).asksMissed && dock.logged == nil)
            _ = try dock.send("log", rating: "red", reps: 2, at: 2600)
            #expect(dock.logged?.reps == 2 && dock.logged?.loadKg == load && dock.logged?.rating == .red)
        }

        @Test func theMissedQuestionIsAskedAnsweredAndClosed() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let dock = try Self.front(.rated, in: folder)
            let before = try dock.show()
            #expect(try !Session.logger(before).asksMissed)
            // A double tap asks once.
            let asked = try dock.send("log", rating: "red")
            #expect(try Session.logger(asked).asksMissed)
            #expect(try dock.send("log", rating: "red", at: 150) == asked)
            let closed = try dock.send("missedClose")
            #expect(closed == before && dock.logged == nil)
            // One about another set asks nothing.
            let other = Session.request("log", set: UUID().uuidString, rating: "red")
            #expect(try !Session.logger(try Session.send(dock.app, other)).asksMissed)
            // It goes with its set, and Undo doesn't bring it back.
            try dock.send("log", rating: "red")
            try dock.send("log", rating: "red", reps: 3, at: 100)
            #expect(try dock.send("undo", at: 200).live?.dock.logger?.asksMissed ?? false == false)
            #expect(try Session.logger(try Session.send(dock.app, Session.request("restSkip"), at: Session.at(dock.after + 1))).asksMissed == false)
        }

        /// Whether it asks goes by the reps as they are when the tap comes, which may just have been typed: under the target they say how
        /// many already.
        @Test func missedGoesByTheRepsJustTyped() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let dock = try Self.front(.rated, in: folder)
            let target = try Session.logger(try dock.show()).reps
            try dock.send("typeReps", text: "3")
            // Tapped twice, it logs one set.
            let logged = try dock.send("log", rating: "red", at: 5)
            #expect(dock.logged?.reps == 3 && dock.logged?.rating == .red && logged.live?.dock.rest != nil)
            let (sets, file) = (Session.loggedSets(dock.app).count, try dock.file())
            #expect(try dock.send("log", rating: "red", at: 150).status.revision == logged.status.revision)
            #expect(try Session.loggedSets(dock.app).count == sets && dock.file() == file)

            // And back up to the target, where it's no miss until they've said how many.
            try dock.send("undo", at: 1000)
            try dock.send("typeReps", text: "3", at: 2000)
            try dock.send("typeReps", text: String(target), at: 3000)
            #expect(try Session.logger(try dock.send("log", rating: "red", at: 3005)).asksMissed && dock.logged == nil)
        }

        // MARK: Cardio

        /// "Didn't finish" can only ask how far, and it waits too. The amount is asked again there, and can be refused again.
        @Test func aPieceThatWasntFinishedWaitsAtBothQuestions() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let dock = try Self.front(.cardio, in: folder)
            _ = try Self.type(.cardio, dock, "9000")
            var screen = try dock.send("cardioRate", rating: "red", at: 5)
            #expect(try Tools.cardio(screen).stage == "confirming" && Session.logger(screen).refused == [Self.amount])
            screen = try dock.send("cardioRate", rating: "red", at: 1000)
            // Another number is under it now, so what was refused is done with.
            #expect(try Tools.cardio(screen).stage == "howFar" && Session.logger(screen).refused == [])
            let floors = try Self.shown(.cardio, screen)
            _ = try Self.type(.cardio, dock, "ninety", at: 2000)
            for millis in [2005, 2200] as [Int64] {
                screen = try dock.send("cardioLog", at: millis)
                #expect(try Tools.cardio(screen).stage == "howFar" && Session.logger(screen).refused == [Self.amount] && dock.piece == nil)
            }
            // Back isn't held, and brings the amount there was.
            screen = try dock.send("cardioBack", at: 2300)
            #expect(try Tools.cardio(screen).stage == "confirming" && Session.logger(screen).refused == [])
            _ = try dock.send("cardioRate", rating: "red", at: 3000)
            _ = try Self.type(.cardio, dock, "ninety", at: 4000)
            _ = try dock.send("cardioLog", at: 4005)
            _ = try dock.send("cardioLog", at: 5000)
            #expect(dock.piece?.numbers == CardioNumbers(intensity: 8, amount: floors) && dock.piece?.rating == .red)
        }

        /// A piece keeps its level and its floors together or neither. With the floors refused and blank, a rating would drop the level the
        /// person did type, so it waits until they're put right, and says it's the floors, whatever else was refused since.
        @Test func aGoodLevelIsntDroppedWithTheRefusedFloors() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let dock = try Self.cardio(in: folder, last: nil)
            try dock.send("cardioType", text: "7", field: "intensity")
            _ = try Self.type(.cardio, dock, "9000")
            let minutes = RefusedNumber(number: "minutes", part: nil)
            var logger = try Session.logger(try dock.send("cardioType", text: "a while", field: "minutes", at: 1000))
            #expect(logger.refused == [Self.amount, minutes] && logger.refusedNews == 2)
            logger = try Session.logger(try dock.send("cardioRate", rating: "orange", at: 1005))
            #expect(logger.refused == [minutes, Self.amount] && logger.refusedNews == 3)
            for (count, millis) in ([3000, 60_000] as [Int64]).enumerated() {
                let screen = try dock.send("cardioRate", rating: "orange", at: millis)
                logger = try Session.logger(screen)
                #expect(try logger.refused == [minutes, Self.amount] && Tools.field(screen, "intensity").number == "7" && dock.piece == nil)
                #expect(logger.refusedNews == 4 + count)
            }
            logger = try Session.logger(try Self.type(.cardio, dock, "60", at: 61_000))
            #expect(logger.refused == [minutes])
            // The time was never what held it, so it has its own turn.
            _ = try dock.send("cardioRate", rating: "orange", at: 62_000)
            #expect(dock.piece == nil)
            _ = try dock.send("cardioRate", rating: "orange", at: 63_000)
            #expect(dock.piece?.numbers == CardioNumbers(intensity: 7, amount: 60))
        }

        /// With both blank there's nothing to lose, and Keep going is never held: the time it had refused is the clock's again.
        @Test func aPieceWithNothingToLoseLogsAtTheSecondTap() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, start) = try Tools.atCardio(in: folder)
            let dock = try Self.dock(app, folder, start, after: 1000)
            try dock.send("conditioningStart", at: -900_000)
            try dock.send("conditioningDone")
            _ = try Self.type(.cardio, dock, "9000", at: 1000)
            try dock.send("cardioType", text: "a while", field: "minutes", at: 1000)
            var screen = try dock.send("cardioKeepGoing", at: 1005)
            #expect(try Tools.cardio(screen).stage == "running" && Session.logger(screen).refused == [Self.amount])
            screen = try dock.send("conditioningDone", at: 60_000)
            #expect(try Session.logger(screen).refused == [Self.amount] && Tools.field(screen, "minutes").number == "16")
            _ = try dock.send("cardioRate", rating: "green", at: 61_000)
            #expect(dock.piece == nil)
            _ = try dock.send("cardioRate", rating: "green", at: 62_000)
            #expect(dock.piece?.minutes == 16 && dock.piece?.numbers == nil && dock.piece?.rating == .green)
        }

        // MARK: The sauna

        /// Its thermometer goes at Done, so Done is what waits, with the time it was tapped kept: the wait isn't time in the heat.
        @Test func aRefusedReadingHoldsDoneAndNotItsTime() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder, answers: Tools.withSauna)
            try Tools.debug(app, at: "heat")
            let dock = try Self.dock(app, folder, try Session.send(app, Session.request("show")), after: 10)
            let refused = [RefusedNumber(number: "temperature", part: nil)]
            try dock.send("heatType", text: "90")
            #expect(try Session.logger(try dock.send("heatType", text: "9o")).refused == refused)
            // Start logs nothing and leaves the thermometer up, so it goes ahead.
            var logger = try Session.logger(try dock.send("heatStart", at: 5))
            #expect(logger.heat?.startedMillis != nil && logger.refused == refused && logger.refusedNews == 1)
            let done: Int64 = 5 + 600_000
            for millis in [done, done + 200] {
                logger = try Session.logger(try dock.send("heatDone", at: millis))
                #expect(logger.heat?.finished == false && logger.heat?.shown == 90 && logger.refused == refused && logger.refusedNews == 2)
            }
            // A rating that came without the question is held like any other.
            #expect(try Session.logger(try dock.send("heatRate", rating: "orange", at: done + 300)).setID == dock.set)

            logger = try Session.logger(try dock.send("heatDone", at: done + 120_000))
            #expect(logger.heat?.finished == true && logger.refused == [])
            _ = try dock.send("heatRate", rating: "orange", at: done + 121_000)
            let log = try #require(app.live?.items.first { $0.id.uuidString == dock.item }?.heat)
            #expect(log.minutes == 10 && log.temperatureC == 90 && log.date == Date(timeIntervalSince1970: Double(Session.at(10) + done) / 1000))
        }

        /// Done comes up where Start was. Taken for Done, the second tap of a double one would keep its time while the reading was refused, and
        /// the sauna would be logged as a minute however long they stayed.
        @Test func startsDoubleTapIsntDone() throws {
            for refused in [true, false] {
                let folder = try TodayScreenTests.makeFolder()
                defer { try? FileManager.default.removeItem(at: folder) }
                let app = try TodayScreenTests.seeded(in: folder, answers: Tools.withSauna)
                try Tools.debug(app, at: "heat")
                let dock = try Self.dock(app, folder, try Session.send(app, Session.request("show")), after: 10)
                try dock.send("heatType", text: refused ? "9o" : "90")
                let started = try dock.send("heatStart", at: 5)
                #expect(try Session.logger(started).heat?.startedMillis == Session.at(10) + 5)
                #expect(try dock.send("heatDone", at: 205) == started, "refused \(refused)")
                let done: Int64 = 5 + 900_000
                try dock.send("heatDone", at: done)
                // The first one meant is held over the reading, with its time kept.
                #expect(try Session.logger(try dock.send("heatDone", at: done + 60_000)).heat?.finished == true)
                try dock.send("heatRate", rating: "orange", at: done + 61_000)
                #expect(app.live?.items.first { $0.id.uuidString == dock.item }?.heat?.minutes == 15, "refused \(refused)")
            }
        }

        // MARK: What isn't held

        @Test func leavingTheSetIsntHeldAndTakesTheRefusalWithIt() throws {
            for action in ["skipItem", "swap", "doNow"] {
                let folder = try TodayScreenTests.makeFolder()
                defer { try? FileManager.default.removeItem(at: folder) }
                let dock = try Self.front(.rated, in: folder)
                _ = try Self.type(.rated, dock, "1e2")
                let screen: LiveSessionScreen
                switch action {
                case "skipItem": screen = try dock.send("skipItem", at: 5)
                case "swap":
                    let swap = try #require(try Tools.swapOptions(dock.app, item: dock.item).options.first)
                    screen = try dock.send("swap", exercise: swap.exerciseID, at: 5)
                default:
                    let other = try #require(dock.app.live?.items.first { $0.id.uuidString != dock.item && !$0.sets.isEmpty })
                    screen = try Session.send(dock.app, Session.request("doNow", item: other.id.uuidString), at: Session.at(dock.after))
                }
                let logger = try Session.logger(screen)
                #expect(logger.setID != dock.set && logger.refused == [] && logger.refusedNews == 0 && dock.logged == nil, "\(action)")
                // The set in front now logs at the first tap.
                _ = try Session.send(
                    dock.app, Session.request("log", set: logger.setID, rating: "orange"), at: Session.at(dock.after) + 10)
                #expect(dock.app.live?.items.flatMap(\.sets).first { $0.id.uuidString == logger.setID }?.logged != nil, "\(action)")
            }
        }

        @Test func undoIsntHeldAndBringsNoRefusalBack() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let dock = try Self.front(.warmup, in: folder)
            let load = try Self.shown(.warmup, try dock.show())
            _ = try Self.type(.warmup, dock, "1e2")
            _ = try dock.send("log", at: 5)
            _ = try dock.send("log", at: 1000)
            #expect(dock.logged?.loadKg == load)
            // Taken back during its rest, it's open again with nothing refused, and one tap logs it.
            var logger = try Session.logger(try dock.send("undo", at: 2000))
            #expect(logger.setID == dock.set && logger.refused == [] && logger.refusedNews == 0 && dock.logged == nil)
            _ = try dock.send("log", at: 2005)
            #expect(dock.logged?.loadKg == load)

            // And from the next set, with a number of its own refused.
            logger = try Session.logger(try Session.send(dock.app, Session.request("restSkip"), at: Session.at(dock.after + 3)))
            let next = Dock(app: dock.app, folder: folder, item: logger.itemID, set: logger.setID, after: dock.after + 4)
            #expect(try Session.logger(try Self.type(.warmup, next, "1e2")).refused == [Self.load])
            _ = try dock.send("undo", at: 4005)
            #expect(dock.logged == nil && next.logged == nil)
        }

        /// A set timed by the clock and a mobility test have no number to type.
        @Test func whatHasNoFieldRefusesNothing() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, screen) = try SessionMobilityTestTests.atTheTest(in: folder)
            let dock = try Self.dock(app, folder, screen, after: 10)
            for screen in [
                try dock.send("typeLoad", text: "x"), try dock.send("typeReps", text: "x"), try dock.send("typePartReps", text: "x", part: 0),
                try dock.send("cardioType", text: "x", field: "minutes"), try dock.send("heatType", text: "x"),
            ] { #expect(try Session.logger(screen).refused == []) }
        }

        // MARK: What it stays through

        /// The page made again, another exercise looked at and an earlier set's correction leave it as it was.
        @Test func theReasonStaysWithItsSet() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, start) = try Session.started(in: folder)
            var clock = 0
            let (_, item, set) = try Tools.logRated(app, from: start, clock: &clock)
            let screen = try Session.send(app, Session.request("restSkip"), at: Session.at(clock + 1))
            let dock = try Self.dock(app, folder, screen, after: clock + 10)
            _ = try Self.type(.rated, dock, "1e2")
            for request in [
                Session.request("show"), Session.request("look", look: app.live?.items[1].id.uuidString),
                Session.request("editOpen", set: set, item: item), Session.request("typeReps", set: set, item: item, text: "7", draft: "edit"),
                Session.request("editSave", set: set, item: item), Session.request("addSet", item: dock.item),
            ] {
                let screen = try Session.send(app, request, at: Session.at(dock.after) + 5)
                #expect(try Session.logger(screen).refused == [Self.load] && screen.edit?.refused ?? [] == [], "\(request.action)")
            }
            _ = try dock.send("log", rating: "orange", at: 60_000)
            #expect(dock.logged == nil)
        }

        /// A correction made in the rest is still open when it ends: its number stays refused and its Save held, and the set the dock now has
        /// in front is no part of it.
        @Test func aCorrectionsNumberStaysRefusedWhenTheRestEnds() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, start) = try Session.started(in: folder)
            var clock = 0
            let (rest, item, set) = try Tools.logRated(app, from: start, clock: &clock)
            let ends = try #require(rest.live?.dock.rest?.endsAtMillis)
            func send(_ action: String, text: String? = nil, draft: String? = nil, at millis: Int64) throws -> LiveSessionScreen {
                try Session.send(app, Session.request(action, set: set, item: item, text: text, draft: draft), at: millis)
            }
            _ = try send("editOpen", at: ends - 1000)
            #expect(try send("typeLoad", text: "1e2", draft: "edit", at: ends - 100).edit?.refused == [Self.load])
            let ended = try Session.send(app, Session.request("show"), at: ends + 10)
            #expect(try ended.edit?.refused == [Self.load] && ended.edit?.refusedNews == 1 && Session.logger(ended).refused == [])
            #expect(try send("editSave", at: ends + 20).edit != nil)
            // Typed in the field as the rest ran out, and sent after it: the same.
            #expect(try send("typeReps", text: "x", draft: "edit", at: ends + 1000).edit?.refused.count == 2)
            #expect(try send("editSave", at: ends + 1005).edit != nil && send("editSave", at: ends + 2000).edit == nil)
            let logger = try Session.logger(ended)
            _ = try Session.send(app, Session.request("log", set: logger.setID, rating: "orange"), at: ends + 3000)
            #expect(app.live?.items.flatMap(\.sets).first { $0.id.uuidString == logger.setID }?.logged != nil)
        }

        /// A burst or a drop that's gone takes its refusal with it, whether it's taken off or the set is made a plain one.
        @Test func aPartThatIsGoneTakesItsRefusalWithIt() throws {
            for action in ["removeBurst", "straighten"] {
                let folder = try TodayScreenTests.makeFolder()
                defer { try? FileManager.default.removeItem(at: folder) }
                let dock = try Self.front(.restPause, in: folder)
                let last = try #require(try Session.logger(try dock.show()).parts?.parts.count) - 1
                try dock.send("typePartReps", text: "x", part: last)
                #expect(try Session.logger(try dock.send(action)).refused == [], "\(action)")
            }
        }
    }
}
