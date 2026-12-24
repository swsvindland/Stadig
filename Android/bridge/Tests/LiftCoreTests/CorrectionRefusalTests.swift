import Foundation
import LiftEngine
import SystemCore
import Testing

@testable import LiftCore

extension LiftCoreSuites {
    /// A number typed into a correction as something it can't be, a set's and a cardio piece's alike. The keyboard's last word and the tap
    /// on Save come one after the other, so what was refused stays said until it's put right, and the Save behind it saves nothing.
    @Suite("A correction's refused number")
    struct CorrectionRefusalTests {
        typealias Session = LiveSessionTests
        typealias Tools = LiveSessionToolsTests

        enum Sheet: String, CaseIterable { case set, cardio }

        /// A correction that is open, and what its requests name. `after` is seconds since the session's start.
        struct Correction {
            let app: LiftApp
            let item: String
            let set: String
            let after: Int

            /// `at` is milliseconds after it was opened.
            @discardableResult
            func send(
                _ action: String, rating: String? = nil, step: Int? = nil, text: String? = nil, part: Int? = nil, field: String? = nil,
                at millis: Int64 = 0
            ) throws -> LiveSessionScreen {
                let named = ["editOpen", "editRating", "editSave", "editCancel"].contains(action) ? nil : "edit"
                return try Session.send(
                    app,
                    Session.request(action, set: set, item: item, rating: rating, step: step, text: text, draft: named, part: part, field: field),
                    at: Session.at(after) + millis)
            }

            var logged: LoggedSet? { app.live?.items.flatMap(\.sets).first { $0.id.uuidString == set }?.logged }
            var piece: ConditioningLog? { app.live?.items.first { $0.id.uuidString == item }?.conditioning }
        }

        static func open(_ sheet: Sheet, in folder: URL) throws -> Correction {
            switch sheet {
            case .set:
                let (app, start) = try Session.started(in: folder)
                var clock = 0
                let (_, item, set) = try Tools.logRated(app, from: start, clock: &clock)
                let correction = Correction(app: app, item: item, set: set, after: clock + 10)
                try correction.send("editOpen")
                return correction
            case .cardio:
                let (app, _) = try CardioCorrectionTests.done(in: folder)
                let piece = try Tools.cardioItem(app)
                let set = try #require(piece.sets.last)
                let correction = Correction(app: app, item: piece.id.uuidString, set: set.id.uuidString, after: 1000)
                try correction.send("editOpen")
                return correction
            }
        }

        /// The weight or the floors: typed as what it can't be, typed as what it can, and stepped.
        static func refuse(_ sheet: Sheet, _ correction: Correction, at millis: Int64 = 0) throws -> LiveSessionScreen {
            switch sheet {
            case .set: try correction.send("typeLoad", text: "82,5,0", at: millis)
            case .cardio: try correction.send("cardioType", text: "9000", field: "amount", at: millis)
            }
        }
        static func type(_ sheet: Sheet, _ correction: Correction, _ text: String, at millis: Int64 = 0) throws -> LiveSessionScreen {
            switch sheet {
            case .set: try correction.send("typeLoad", text: text, at: millis)
            case .cardio: try correction.send("cardioType", text: text, field: "amount", at: millis)
            }
        }
        static func step(_ sheet: Sheet, _ correction: Correction, at millis: Int64 = 0) throws -> LiveSessionScreen {
            switch sheet {
            case .set: try correction.send("load", step: 1, at: millis)
            case .cardio: try correction.send("cardioStep", step: 1, field: "amount", at: millis)
            }
        }
        static func number(_ sheet: Sheet) -> RefusedNumber { RefusedNumber(number: sheet == .set ? "load" : "amount", part: nil) }

        /// The weight or the floors as the sheet has them, and as they're logged.
        static func shown(_ sheet: Sheet, _ screen: LiveSessionScreen) throws -> Double {
            let edit = try #require(screen.edit)
            switch sheet {
            case .set: return try #require(edit.load?.amount)
            case .cardio:
                let floors = try #require(edit.cardio?.first { $0.field == "amount" })
                return try #require(Double(floors.number))
            }
        }
        static func saved(_ sheet: Sheet, _ correction: Correction) throws -> Double {
            switch sheet {
            case .set: try #require(correction.logged?.loadKg)
            case .cardio: try #require(correction.piece?.numbers?.amount)
            }
        }
        static func rating(_ sheet: Sheet, _ correction: Correction) -> SetRating? {
            sheet == .set ? correction.logged?.rating : correction.piece?.rating
        }

        @Test(arguments: Sheet.allCases) func aSaveBehindARefusedNumberSavesNothing(_ sheet: Sheet) throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let correction = try Self.open(sheet, in: folder)
            let before = try Self.saved(sheet, correction)
            var screen = try correction.send("editRating", rating: "green")
            #expect(screen.edit?.refused == [])
            let (revision, file) = (screen.status.revision, try Data(contentsOf: Session.liveFile(folder)))

            screen = try Self.refuse(sheet, correction)
            #expect(try screen.edit?.refused == [Self.number(sheet)] && Self.shown(sheet, screen) == before)
            // The dock's fields are others: nothing is said under one of them.
            #expect(screen.live?.dock.logger?.refused ?? [] == [])
            // Save, in the queue right behind it, and the second of a double tap.
            for millis in [5, 200] as [Int64] {
                screen = try correction.send("editSave", at: millis)
                #expect(try screen.edit?.refused == [Self.number(sheet)] && Self.shown(sheet, screen) == before)
                #expect(screen.edit?.rating == "green" && screen.status.revision == revision && screen.saved == false)
            }
            #expect(try Data(contentsOf: Session.liveFile(folder)) == file && Self.rating(sheet, correction) == .orange)

            // Read, a Save is of the numbers as they show, with the rest of what was changed.
            screen = try correction.send("editSave", at: 900)
            #expect(try screen.edit == nil && Self.saved(sheet, correction) == before && Self.rating(sheet, correction) == .green)
            #expect(screen.status.revision == revision + 1 && screen.saved == true)
            // With no correction open there's nothing to save.
            #expect(try correction.send("editSave", at: 2000).saved == false)
        }

        /// Not only right behind it: one refused a while ago, and scrolled past, is still not saved over at the first tap.
        @Test(arguments: Sheet.allCases) func theFirstSaveWaitsHoweverLongAgoItWasRefused(_ sheet: Sheet) throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let correction = try Self.open(sheet, in: folder)
            _ = try Self.refuse(sheet, correction)
            #expect(try correction.send("editSave", at: 60_000).edit?.refused == [Self.number(sheet)])
            // With the clock set back since, the next doesn't wait for it to come round.
            #expect(try correction.send("editSave", at: 20_000).edit == nil)
        }

        @Test(arguments: Sheet.allCases) func theReasonStaysThroughARating(_ sheet: Sheet) throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let correction = try Self.open(sheet, in: folder)
            _ = try Self.refuse(sheet, correction)
            var screen = try correction.send("editRating", rating: "red", at: 5)
            #expect(screen.edit?.rating == "red" && screen.edit?.refused == [Self.number(sheet)])
            // A page made again, or a second tap on what opened it, finds it too.
            screen = try Session.send(correction.app, Session.request("show"), at: Session.at(correction.after))
            #expect(screen.edit?.refused == [Self.number(sheet)])
            #expect(try correction.send("editOpen").edit?.refused == [Self.number(sheet)])
            // Cancelled, it goes with the correction.
            #expect(try correction.send("editCancel").edit == nil)
            #expect(try correction.send("editOpen").edit?.refused == [])
        }

        @Test(arguments: Sheet.allCases) func steppedOrTypedAgainItSavesAtOnce(_ sheet: Sheet) throws {
            for stepped in [true, false] {
                let folder = try TodayScreenTests.makeFolder()
                defer { try? FileManager.default.removeItem(at: folder) }
                let correction = try Self.open(sheet, in: folder)
                let before = try Self.saved(sheet, correction)
                _ = try Self.refuse(sheet, correction)
                #expect(try correction.send("editSave", at: 5).edit != nil)
                let screen = try stepped ? Self.step(sheet, correction, at: 10) : Self.type(sheet, correction, "95", at: 10)
                let shown = try Self.shown(sheet, screen)
                #expect(screen.edit?.refused == [] && (stepped ? shown > before : shown == 95))
                #expect(try correction.send("editSave", at: 15).edit == nil && Self.saved(sheet, correction) == shown)
            }
        }

        /// Each number has its own: putting one right leaves the other's, and one refused after a Save has waited makes the next wait.
        @Test(arguments: Sheet.allCases) func eachNumberHasItsOwn(_ sheet: Sheet) throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let correction = try Self.open(sheet, in: folder)
            func other(_ text: String, at millis: Int64) throws -> LiveSessionScreen {
                sheet == .set
                    ? try correction.send("typeReps", text: text, at: millis)
                    : try correction.send("cardioType", text: text, field: "minutes", at: millis)
            }
            let second = RefusedNumber(number: sheet == .set ? "reps" : "minutes", part: nil)
            _ = try Self.refuse(sheet, correction)
            #expect(try correction.send("editSave", at: 5).edit != nil)
            #expect(try other("25:30", at: 1000).edit?.refused == [Self.number(sheet), second])
            #expect(try correction.send("editSave", at: 2000).edit != nil, "The second hasn't been waited for")
            #expect(try Self.step(sheet, correction, at: 2100).edit?.refused == [second])
            // Refused twice is refused once.
            #expect(try other("ninety", at: 2200).edit?.refused == [second])
            #expect(try correction.send("editSave", at: 2300).edit != nil)
            #expect(try other("9", at: 2400).edit?.refused == [])
            #expect(try correction.send("editSave", at: 2500).edit == nil)
        }

        /// A piece keeps its level and its floors together or neither: with the floors refused and none there before, saving would drop a
        /// good level without a word. So it waits until they're put right, or the correction is cancelled.
        @Test func aGoodNumberIsntDroppedWithTheRefusedOne() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, start) = try Tools.atCardio(in: folder)
            let set = try Session.logger(start).setID
            try Session.send(app, Session.request("conditioningDone", set: set), at: Session.at(10))
            try Session.send(app, Session.request("cardioRate", set: set, rating: "green"), at: Session.at(30))
            let piece = try Tools.cardioItem(app)
            let correction = Correction(app: app, item: piece.id.uuidString, set: set, after: 100)
            try correction.send("editOpen")
            #expect(piece.conditioning != nil && piece.conditioning?.numbers == nil)

            // Both blank and one refused: there's nothing to lose, so the second Save goes.
            _ = try Self.refuse(.cardio, correction)
            #expect(try correction.send("editSave", at: 5).edit != nil)
            #expect(try correction.send("editSave", at: 1000).edit == nil)

            try correction.send("editOpen", at: 2000)
            #expect(try correction.send("cardioType", text: "7", field: "intensity", at: 2000).edit?.refused == [])
            _ = try Self.refuse(.cardio, correction, at: 2000)
            for millis in [2005, 4000, 60_000] as [Int64] {
                let edit = try correction.send("editSave", at: millis).edit
                #expect(edit?.refused == [Self.number(.cardio)] && edit?.cardio?.first?.number == "7")
            }
            _ = try Self.type(.cardio, correction, "60", at: 61_000)
            #expect(try correction.send("editSave", at: 61_005).edit == nil)
            #expect(correction.piece?.numbers == CardioNumbers(intensity: 7, amount: 60))
        }

        /// The reason is news once for a Save that brings the refused number with it, and again for one that waits later. Refused again, a
        /// number is the last once more, which is the one that's said.
        @Test(arguments: Sheet.allCases) func theReasonIsNewsOnceForEachTimeItMatters(_ sheet: Sheet) throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let correction = try Self.open(sheet, in: folder)
            func other(at millis: Int64) throws -> LiveSessionScreen {
                sheet == .set
                    ? try correction.send("typeReps", text: "x", at: millis)
                    : try correction.send("cardioType", text: "x", field: "minutes", at: millis)
            }
            let (first, second) = (Self.number(sheet), RefusedNumber(number: sheet == .set ? "reps" : "minutes", part: nil))
            #expect(try Self.refuse(sheet, correction).edit?.refusedNews == 1)
            // Scrolled past, then a Save.
            #expect(try correction.send("editSave", at: 5000).edit?.refusedNews == 2)
            // A second one typed, and the Save that commits it.
            #expect(try other(at: 6000).edit?.refusedNews == 3)
            #expect(try correction.send("editSave", at: 6005).edit?.refusedNews == 3)
            #expect(try correction.send("editSave", at: 6200).edit?.refused == [first, second])
            let again = try Self.refuse(sheet, correction, at: 7000)
            #expect(again.edit?.refused == [second, first] && again.edit?.refusedNews == 4)
        }

        /// The floors hold the Save, since the level would go with them, so they're what's said, not the time refused after them.
        @Test func theNumberThatHoldsSaveIsTheOneToSay() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, start) = try Tools.atCardio(in: folder)
            let set = try Session.logger(start).setID
            try Session.send(app, Session.request("conditioningDone", set: set), at: Session.at(10))
            try Session.send(app, Session.request("cardioRate", set: set, rating: "green"), at: Session.at(30))
            let correction = Correction(app: app, item: try Tools.cardioItem(app).id.uuidString, set: set, after: 100)
            try correction.send("editOpen")
            try correction.send("cardioType", text: "7", field: "intensity")
            _ = try Self.refuse(.cardio, correction)
            try correction.send("cardioType", text: "a while", field: "minutes", at: 1000)
            let held = try correction.send("editSave", at: 1005).edit
            #expect(held?.refused == [RefusedNumber(number: "minutes", part: nil), Self.number(.cardio)] && held?.refusedNews == 3)
        }

        /// A drop's weight is told from the set's own and from another drop's.
        @Test func aDropsWeightHasItsOwn() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            try Tools.debug(app, at: "drop-set")
            let logger = try Session.logger(try Session.send(app, Session.request("show")))
            try Session.send(app, Session.request("log", set: logger.setID, rating: "orange"), at: Session.at(1))
            let correction = Correction(app: app, item: logger.itemID, set: logger.setID, after: 10)
            let parts = try #require(try correction.send("editOpen").edit?.parts?.parts)
            try #require(parts.count > 1)
            let refused = RefusedNumber(number: "load", part: 1)
            #expect(try correction.send("typePartLoad", text: "1e2", part: 1).edit?.refused == [refused])
            #expect(try correction.send("partLoad", step: -1, part: 0).edit?.refused == [refused])
            #expect(try correction.send("partReps", step: 1, part: 1).edit?.refused == [refused])
            #expect(try correction.send("editSave", at: 5).edit?.refused == [refused])
            #expect(try correction.send("partLoad", step: -1, part: 1, at: 10).edit?.refused == [])
            #expect(try correction.send("editSave", at: 15).edit == nil)
        }

        /// A burst taken off takes its refusal with it: there's nowhere left to put it right.
        @Test func aBurstTakenOffTakesItsRefusalWithIt() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            try Tools.debug(app, at: "rest-pause")
            let logger = try Session.logger(try Session.send(app, Session.request("show")))
            try Session.send(app, Session.request("log", set: logger.setID, rating: "orange"), at: Session.at(1))
            let correction = Correction(app: app, item: logger.itemID, set: logger.setID, after: 10)
            let last = try #require(try correction.send("editOpen").edit?.parts?.parts.count) - 1
            for part in [0, last] { try correction.send("typePartReps", text: "eight", part: part) }
            #expect(try correction.send("removeBurst").edit?.refused == [RefusedNumber(number: "reps", part: 0)])
        }
    }
}
