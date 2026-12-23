import Foundation
import LiftEngine
import SystemCore
import SystemRecords
import Testing

@testable import LiftCore

extension LiftCoreSuites {
    /// "Correct it" on a finished cardio piece, through the bridge: opened from its page, its numbers and rating put right as the dock's
    /// were, and written once or, with nothing changed, not at all. The rules are LiftEngine's (`CardioDraft.correcting`,
    /// `LiveSession.correctConditioning`).
    @Suite("Correcting a cardio piece")
    struct CardioCorrectionTests {
        typealias Session = LiveSessionTests
        typealias Tools = LiveSessionToolsTests

        /// The stairs done in 14 minutes, as asked, and rated Just right.
        static func done(in folder: URL, last: CardioNumbers? = CardioNumbers(intensity: 8, amount: 90)) throws -> (
            app: LiftApp, screen: LiveSessionScreen
        ) {
            let (app, start) = try Tools.atCardio(in: folder, last: last)
            let set = try Session.logger(start).setID
            try Session.send(app, Session.request("conditioningStart", set: set), at: Session.at(100))
            try Session.send(app, Session.request("conditioningDone", set: set), at: Session.at(960))
            let screen = try Session.send(app, Session.request("cardioRate", set: set, rating: "orange"), at: Session.at(970))
            return (app, screen)
        }

        /// A request about the open correction, or that opens it, `seconds` after the start.
        @discardableResult
        static func send(
            _ app: LiftApp, _ action: String, rating: String? = nil, field: String? = nil, step: Int? = nil, text: String? = nil,
            at seconds: Int = 1000
        ) throws -> LiveSessionScreen {
            let item = try Tools.cardioItem(app)
            let request = Session.request(
                action, set: action == "editOpen" ? nil : item.sets.last?.id.uuidString, item: item.id.uuidString, rating: rating, step: step,
                text: text, draft: field == nil ? nil : "edit", field: field)
            return try Session.send(app, request, at: Session.at(seconds))
        }

        static func field(_ screen: LiveSessionScreen, _ name: String) throws -> CardioFieldView {
            try #require(screen.edit?.cardio?.first { $0.field == name })
        }

        @Test func aFinishedPieceIsPutRight() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, start) = try Self.done(in: folder)
            let before = try Tools.cardioItem(app)
            let log = try #require(before.conditioning)
            let numbers = try #require(log.numbers)
            #expect(start.live?.focus?.conditioningDone?.canCorrect == true && start.edit == nil)

            var screen = try Self.send(app, "editOpen")
            let edit = try #require(screen.edit)
            #expect(edit.itemID == before.id.uuidString && edit.name == start.live?.focus?.name && edit.rating == "orange")
            #expect(edit.cardio?.map(\.field) == ["intensity", "amount", "minutes"] && edit.load == nil && edit.parts == nil)
            #expect(edit.cardio?.map(\.number) == ["\(Int(numbers.intensity))", "\(Int(numbers.amount))", "14"])
            let (revision, file) = (screen.status.revision, try Data(contentsOf: Session.liveFile(folder)))
            screen = try Self.send(app, "cardioStep", field: "intensity", step: 1)
            #expect(try Self.field(screen, "intensity").number == "\(Int(numbers.intensity) + 1)")
            screen = try Self.send(app, "cardioType", field: "amount", text: " 95 ")
            #expect(try Self.field(screen, "amount").number == "95" && screen.edit?.refused == [])
            // A second tap on Correct it keeps what's been changed.
            #expect(try Self.field(try Self.send(app, "editOpen"), "amount").number == "95")
            // "Didn't finish" doesn't ask how far here: the numbers are on the screen.
            screen = try Self.send(app, "editRating", rating: "red")
            #expect(screen.edit?.rating == "red" && screen.edit?.cardio?.count == 3)
            // Nothing is written until Save.
            #expect(try screen.status.revision == revision && Data(contentsOf: Session.liveFile(folder)) == file)

            screen = try Self.send(app, "editSave")
            let after = try Tools.cardioItem(app)
            let corrected = try #require(after.conditioning)
            #expect(screen.edit == nil && screen.status.revision == revision + 1 && screen.live?.dock.kind == "done")
            #expect(corrected.numbers == CardioNumbers(intensity: numbers.intensity + 1, amount: 95) && corrected.rating == .red)
            #expect(corrected.minutes == 14 && corrected.seconds == log.seconds && corrected.asked == log.asked)
            #expect(after.sets.map(\.id) == before.sets.map(\.id))
            #expect(screen.live?.focus?.conditioningDone?.summary == "Level \(Int(numbers.intensity) + 1) · 95 floors · 14 min")
            // Saved again, there's nothing open to save.
            #expect(try Self.send(app, "editSave").status.revision == revision + 1)

            // The record says what it was corrected to.
            let id = try #require(start.live?.id)
            #expect(try Session.finish(app, id, at: Session.at(1100)).summaryID == id)
            let record = try #require(try Session.records(app).first { $0.id.uuidString == id })
            #expect(record.conditioning == [corrected])
        }

        /// Saved as it was, twice or once: closed, and neither the file nor the session's own time moves.
        @Test func savedAsItWasItWritesNothing() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, _) = try Self.done(in: folder)
            let (session, file) = (try Tools.session(app), try Data(contentsOf: Session.liveFile(folder)))
            let opened = try Self.send(app, "editOpen")
            let revision = opened.status.revision
            #expect(opened.edit != nil)
            // Changed and changed back is as it was.
            try Self.send(app, "cardioStep", field: "amount", step: 1)
            try Self.send(app, "cardioStep", field: "amount", step: -1)
            for _ in 0..<2 {
                let screen = try Self.send(app, "editSave")
                #expect(screen.edit == nil && screen.status.revision == revision)
            }
            #expect(try app.live == session && Data(contentsOf: Session.liveFile(folder)) == file)
        }

        @Test func aNumberItCantBeIsRefusedAndTheRestStays() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, _) = try Self.done(in: folder)
            let floors = try Self.field(try Self.send(app, "editOpen"), "amount").number
            let floorsRefused = RefusedNumber(number: "amount", part: nil)
            for text in ["9000", "ninety", ""] {
                let screen = try Self.send(app, "cardioType", field: "amount", text: text)
                #expect(try screen.edit?.refused == [floorsRefused] && Self.field(screen, "amount").number == floors)
                #expect(try Self.field(screen, "amount").accepts == "Between 10 and 500 floors.")
            }
            // The time takes any digits, and the floors are still refused.
            let screen = try Self.send(app, "cardioType", field: "minutes", text: "٢٠")
            #expect(try screen.edit?.refused == [floorsRefused] && Self.field(screen, "minutes").number == "20")
            // A set's numbers aren't its: it has no weight and no reps to put right.
            #expect(throws: LiftCoreError.invalidRequest("Unknown cardio number 'missing'")) {
                try Session.send(
                    app,
                    Session.request(
                        "cardioStep", set: try Tools.cardioItem(app).sets.last?.id.uuidString, item: try Tools.cardioItem(app).id.uuidString, step: 1,
                        draft: "edit"), at: Session.at(1000))
            }
        }

        /// A first time on the machine, rated with only its level filled in: with one number missing neither was kept, and both are
        /// blank to fill in here.
        @Test func aPieceWithNumbersMissingIsFilledIn() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, start) = try Tools.atCardio(in: folder)
            let set = try Session.logger(start).setID
            try Session.send(app, Session.request("conditioningDone", set: set), at: Session.at(10))
            try Session.send(app, Session.request("cardioType", set: set, text: "7", field: "intensity"), at: Session.at(20))
            try Session.send(app, Session.request("cardioRate", set: set, rating: "green"), at: Session.at(30))
            #expect(try Tools.cardioItem(app).conditioning?.numbers == nil)

            var screen = try Self.send(app, "editOpen")
            #expect(try Self.field(screen, "intensity").blank && Self.field(screen, "amount").blank && screen.edit?.rating == "green")
            // One of them is still only one.
            try Self.send(app, "cardioType", field: "intensity", text: "7")
            let revision = try Self.send(app, "editSave").status.revision
            #expect(try Tools.cardioItem(app).conditioning?.numbers == nil && revision == start.status.revision + 2)
            try Self.send(app, "editOpen")
            try Self.send(app, "cardioType", field: "intensity", text: "7")
            try Self.send(app, "cardioType", field: "amount", text: "60")
            screen = try Self.send(app, "editSave")
            #expect(try Tools.cardioItem(app).conditioning?.numbers == CardioNumbers(intensity: 7, amount: 60))
            #expect(screen.status.revision == revision + 1)
        }

        /// One kept with its minutes alone has no rating, and is saved with one.
        @Test func withNoRatingItAsksForOne() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, _) = try Self.done(in: folder)
            let index = try #require(app.live?.items.firstIndex { $0.plan.conditioning != nil })
            app.live?.items[index].conditioning?.rating = nil
            var screen = try Self.send(app, "editOpen")
            #expect(screen.edit != nil && screen.edit?.rating == nil)
            screen = try Self.send(app, "editSave")
            #expect(try screen.edit != nil && Tools.cardioItem(app).conditioning?.rating == nil)
            try Self.send(app, "editRating", rating: "green")
            screen = try Self.send(app, "editSave")
            #expect(try screen.edit == nil && Tools.cardioItem(app).conditioning?.rating == .green)
        }

        @Test func onlyAFinishedPieceOpens() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let (app, start) = try Tools.atCardio(in: folder, last: CardioNumbers(intensity: 8, amount: 90))
            #expect(try Self.send(app, "editOpen").edit == nil)
            let set = try Session.logger(start).setID
            try Session.send(app, Session.request("conditioningDone", set: set), at: Session.at(960))
            try Session.send(app, Session.request("cardioRate", set: set, rating: "orange"), at: Session.at(970))
            // Cancel drops the change; a skipped lift's id opens nothing.
            #expect(try Self.send(app, "editOpen").edit != nil)
            try Self.send(app, "cardioStep", field: "amount", step: 1)
            let numbers = try Tools.cardioItem(app).conditioning?.numbers
            #expect(try Self.send(app, "editCancel").edit == nil && Tools.cardioItem(app).conditioning?.numbers == numbers)
            let lift = try Tools.session(app).items[0].id.uuidString
            #expect(try Session.send(app, Session.request("editOpen", item: lift), at: Session.at(980)).edit == nil)
            // Discarded with it open, there's nothing left to correct.
            #expect(try Self.send(app, "editOpen").edit != nil)
            #expect(try Session.send(app, Session.request("discard"), at: Session.at(990)).edit == nil)
        }

        /// From its page with the session gone on, a correction leaves the page and the rest where they were.
        @Test func anEarlierPieceIsCorrectedWhileARestRuns() throws {
            let folder = try TodayScreenTests.makeFolder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try TodayScreenTests.seeded(in: folder)
            let start = try Session.send(app, Session.request("start"))
            let cardio = try #require(start.live?.others.last?.itemID)
            var screen = try Session.send(app, Session.request("doNow", item: cardio))
            let set = try Session.logger(screen).setID
            try Session.send(app, Session.request("conditioningDone", set: set), at: Session.at(10))
            screen = try Session.send(app, Session.request("cardioRate", set: set, rating: "orange"), at: Session.at(20))
            screen = try Session.send(app, Session.request("log", set: try Session.logger(screen).setID), at: Session.at(30))
            #expect(screen.live?.dock.kind == "rest")
            screen = try Session.send(app, Session.request("look", look: cardio), at: Session.at(31))
            #expect(screen.live?.focus?.conditioningDone?.canCorrect == true)
            screen = try Session.send(app, Session.request("editOpen", item: cardio, look: cardio), at: Session.at(32))
            let edit = try #require(screen.edit)
            for request in [
                Session.request("editRating", set: edit.setID, item: cardio, rating: "green", look: cardio),
                Session.request("editSave", set: edit.setID, item: cardio, look: cardio),
            ] { screen = try Session.send(app, request, at: Session.at(33)) }
            #expect(screen.edit == nil && screen.live?.look?.itemID == cardio && screen.live?.dock.kind == "rest")
            #expect(try Tools.cardioItem(app).conditioning?.rating == .green)
        }
    }
}
