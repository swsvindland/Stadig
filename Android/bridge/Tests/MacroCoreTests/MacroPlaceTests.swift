import BridgeSupport
import Foundation
import NutritionEngine
import SystemCore
import SystemRecords
import Testing

@testable import MacroCore
@testable import SQLiteStore

extension HandLog {
    static let tomorrow = "2026-12-15"

    /// Foods picked out and taken somewhere.
    static func place(
        _ app: MacroApp, _ foods: [FoodEntry], _ intent: FoodMove.Intent = .move, now toNow: Bool = false, to: Int64? = nil, on days: [String] = [],
        action: String = UUID().uuidString, at millis: Int64 = now, zone: String = newYork
    ) throws -> MacroReceipt {
        let request = MacroPlaceRequest(
            action: action, ids: foods.map(\.id.uuidString), intent: intent.rawValue, now: toNow, toMillis: to, days: days)
        return try decode(app.placeFoodsJSON(requestJSON: BridgeJSON.string(request), nowMillis: millis, zoneID: zone))
    }

    /// The food with this id as the store has it.
    static func stored(_ app: MacroApp, _ food: FoodEntry) throws -> FoodEntry? { try stored(app).first { $0.id == food.id } }
}

extension MacroCoreSuites {
    /// Moving and copying foods. Where each lands is NutritionEngine's and tested there, so these are about the foods there are by then, the
    /// zone, the one write and what takes it back.
    @Suite("Macro's moves and copies")
    struct MacroPlaceTests {
        static let soup = HandLog.food("Soup, lentil", 310, at: HandLog.at(13, daysAgo: 1))
        static let bread = HandLog.food("Bread, rye", 90, at: HandLog.at(13, 20, daysAgo: 1))
        private static let lunch = [soup, bread]

        @Test func aMovePutsFoodsWhereTheyWereToldAndUndoPutsThemBack() throws {
            let app = try HandLog.app(Self.lunch)
            let moved = try HandLog.place(app, Self.lunch, to: HandLog.at(8))
            #expect(moved.kind == "moved" && moved.foods == 2 && moved.name == nil && moved.unsaved == nil && moved.canRetry == nil)
            #expect(moved.toDay == MacroRelativeDay(day: HandLog.today, said: "today") && moved.toMillis == HandLog.at(8))
            #expect(!moved.toNow && moved.toDays == nil)
            let there = try HandLog.stored(app)
            #expect(there.map(\.id) == Self.lunch.map(\.id) && there.map(\.date.wholeMilliseconds) == [HandLog.at(8), HandLog.at(8, 20)])
            #expect(there.allSatisfy { $0.day.iso == HandLog.today })
            #expect(try HandLog.day(app).summary.kcal == 400 && HandLog.day(app, HandLog.yesterday).summary.kcal == 0)

            let undone = try HandLog.undo(app, moved.undo)
            #expect(undone.kind == "undone" && undone.foods == 2)
            let back = try HandLog.stored(app)
            #expect(back.map(\.date) == Self.lunch.map(\.date) && back.map(\.day) == Self.lunch.map(\.day))
            #expect(try HandLog.undo(app, moved.undo).kind == "nothing")
        }

        /// Each at its own time of day, and the day said by its name where it has one.
        @Test(arguments: [("2026-12-13", "yesterday"), ("2026-12-14", "today"), ("2026-12-15", "tomorrow"), ("2026-12-16", "date")])
        func aDayTakesEachAtItsOwnTime(day: String, said: String) throws {
            let app = try HandLog.app(Self.lunch)
            let moved = try HandLog.place(app, [Self.bread], on: [day])
            #expect(moved.toDay == MacroRelativeDay(day: day, said: said) && moved.toMillis == nil && moved.toDays == nil && !moved.toNow)
            #expect(moved.foods == 1 && moved.name == "Bread, rye")
            let there = try #require(try HandLog.stored(app, Self.bread))
            let ahead = try #require(Day(iso: "2026-12-13")).days(until: there.day)
            #expect(there.day.iso == day && there.date.wholeMilliseconds == HandLog.at(13, 20, daysAgo: 1 - ahead))
            #expect(try HandLog.stored(app, Self.soup) == Self.soup, "only what was picked out")
        }

        @Test(arguments: [FoodMove.Intent.move, .copy]) func toNowEndsAtNow(intent: FoodMove.Intent) throws {
            let app = try HandLog.app(Self.lunch)
            let receipt = try HandLog.place(app, Self.lunch, intent, now: true)
            #expect(receipt.toNow && receipt.toDay == nil && receipt.toMillis == nil && receipt.toDays == nil && receipt.foods == 2)
            let there = try HandLog.stored(app).filter { $0.day.iso == HandLog.today }
            #expect(there.map(\.name) == ["Soup, lentil", "Bread, rye"])
            #expect(there.map(\.date.wholeMilliseconds) == [HandLog.now - 1_000, HandLog.now])
        }

        @Test func aMoveToThreeDaysLeavesCopies() throws {
            let app = try HandLog.app(Self.lunch)
            let before = app.revision
            let moved = try HandLog.place(app, Self.lunch, on: ["2026-12-16", "2026-12-14", "2026-12-15", "2026-12-14"])
            #expect(moved.kind == "moved" && moved.foods == 2 && moved.toDays == 3 && moved.toDay == nil && moved.unsaved == nil)
            #expect(moved.status.revision == before + 1, "one write")
            let there = try HandLog.stored(app)
            #expect(there.map(\.day.iso) == ["14", "14", "15", "15", "16", "16"].map { "2026-12-\($0)" })
            #expect(there.map(\.name) == Array(repeating: ["Soup, lentil", "Bread, rye"], count: 3).flatMap { $0 })
            #expect(there.prefix(2).map(\.id) == Self.lunch.map(\.id), "the first day has the foods themselves")
            let copies = there.dropFirst(2)
            #expect(Set(copies.map(\.id)).isDisjoint(with: Self.lunch.map(\.id)) && copies.allSatisfy { $0.source == .copied })
            // New food, first logged by this tap.
            #expect(copies.allSatisfy { $0.loggedAt == nil && $0.updatedAt.wholeMilliseconds == HandLog.now })
        }

        /// Also one whose amount has been changed since, which its own sheet says and nothing else.
        @Test func undoTakesTheCopiesToo() throws {
            let app = try HandLog.app(Self.lunch)
            let moved = try HandLog.place(app, Self.lunch, on: ["2026-12-14", "2026-12-15", "2026-12-16"])
            var copy = try #require(try HandLog.stored(app).last)
            copy.nutrients.kcal = 180
            _ = try app.update([copy], as: .saved, silently: true, HandLog.moment(HandLog.now + 5_000))
            #expect(try HandLog.undo(app, moved.undo, at: HandLog.now + 10_000).kind == "undone")
            let back = try HandLog.stored(app)
            #expect(back.map(\.id) == Self.lunch.map(\.id) && back.map(\.date) == Self.lunch.map(\.date) && back.map(\.day) == Self.lunch.map(\.day))
        }

        /// "Moved 1 food" is what's taken back, and not the amount set after it.
        @Test func anAmountChangedSinceStays() throws {
            let app = try HandLog.app(Self.lunch)
            let moved = try HandLog.place(app, [Self.soup], on: [HandLog.tomorrow])
            var soup = try #require(try HandLog.stored(app, Self.soup))
            soup.nutrients.kcal = 620
            _ = try app.update([soup], as: .saved, silently: true, HandLog.moment(HandLog.now + 5_000))
            _ = try HandLog.undo(app, moved.undo, at: HandLog.now + 10_000)
            let back = try #require(try HandLog.stored(app, Self.soup))
            #expect(back.date == Self.soup.date && back.day == Self.soup.day && back.nutrients.kcal == 620)
        }

        @Test func aMoveThatFailsLeavesNoCopies() throws {
            let app = try HandLog.app(Self.lunch)
            let action = UUID().uuidString
            let days = ["2026-12-14", "2026-12-15"]
            HandLog.failNextSave(app)
            #expect(throws: MacroCoreError.self) { try HandLog.place(app, Self.lunch, on: days, action: action) }
            #expect(try HandLog.stored(app) == Self.lunch)
            // The same tap, tried again, and then sent once more.
            #expect(try HandLog.place(app, Self.lunch, on: days, action: action).kind == "moved")
            #expect(try HandLog.place(app, Self.lunch, on: days, action: action).repeated)
            #expect(try HandLog.stored(app).count == 4)
        }

        @Test func aMovedFoodKeepsWhenItWasFirstLogged() throws {
            let app = try HandLog.app(Self.lunch)
            let moved = try HandLog.place(app, [Self.soup], on: [HandLog.tomorrow])
            let there = try #require(try HandLog.stored(app, Self.soup))
            #expect(there.firstLogged == Self.soup.updatedAt && there.updatedAt.wholeMilliseconds == HandLog.now)
            _ = try HandLog.undo(app, moved.undo)
            #expect(try HandLog.stored(app, Self.soup)?.firstLogged == Self.soup.updatedAt)
        }

        /// Logged in Auckland on Monday morning, which was Sunday in New York, where it's sent to Sunday: its time is Sunday's already, and
        /// only its day is another.
        @Test func foodFromAnotherZoneLandsOnTheDayItWasSentTo() throws {
            var eggs = HandLog.food("Eggs", 210, at: HandLog.at(15, daysAgo: 1))
            eggs.day = try #require(Day(iso: HandLog.today))
            let app = try HandLog.app([eggs])
            #expect(try HandLog.day(app).summary.kcal == 210)
            let moved = try HandLog.place(app, [eggs], on: [HandLog.yesterday])
            #expect(moved.toDay == MacroRelativeDay(day: HandLog.yesterday, said: "yesterday"))
            let there = try #require(try HandLog.stored(app, eggs))
            #expect(there.day.iso == HandLog.yesterday && there.date == eggs.date)
            _ = try HandLog.undo(app, moved.undo)
            #expect(try HandLog.stored(app, eggs)?.day.iso == HandLog.today)
        }

        /// The day is the phone's by now, wherever the process thinks it is.
        @Test func theDayIsTheOneInTheCallsZone() throws {
            let app = try HandLog.app(Self.lunch)
            // Eleven in the evening of the 14th in Auckland, where it's the 15th by now.
            let late = HandLog.at(5, daysAgo: 0)
            let moved = try HandLog.place(app, [Self.soup], .copy, to: late, zone: "Pacific/Auckland")
            #expect(moved.toDay == MacroRelativeDay(day: "2026-12-14", said: "yesterday"))
            #expect(try HandLog.stored(app).last?.day.iso == "2026-12-14")
        }

        /// The foods go back and their copies out in two writes. The second fails: nothing is lost, and the Undo is still there.
        @Test func undoTriedAgainAfterTheCopiesCouldntBeDeleted() throws {
            let app = try HandLog.app(Self.lunch)
            let moved = try HandLog.place(app, Self.lunch, on: ["2026-12-14", "2026-12-15"])
            app.beforeDelete = { _ in HandLog.failNextSave(app) }
            #expect(throws: MacroCoreError.self) { try HandLog.undo(app, moved.undo) }
            app.beforeDelete = nil
            #expect(try HandLog.stored(app).map(\.day.iso) == ["2026-12-13", "2026-12-13", "2026-12-15", "2026-12-15"])
            // Kotlin reads the status again when an Undo fails, and the pages with it.
            #expect(try MacroAppTests.status(app).revision == moved.status.revision + 1)
            #expect(try HandLog.undo(app, moved.undo).kind == "undone")
            #expect(try HandLog.stored(app).map(\.id) == Self.lunch.map(\.id))
            #expect(try HandLog.undo(app, moved.undo).kind == "nothing")
        }

        @Test func aCopyLeavesTheFoodsAndUndoDeletesIt() throws {
            let app = try HandLog.app(Self.lunch)
            let copied = try HandLog.place(app, Self.lunch, .copy, on: ["2026-12-14", "2026-12-15", "2026-12-16"])
            // Three foods is what was picked out, and the calories are of all that went in, as on iOS.
            #expect(copied.kind == "copied" && copied.foods == 2 && copied.toDays == 3 && copied.kcal == 1_200)
            #expect(try HandLog.stored(app).count == 8 && HandLog.stored(app).prefix(2) == Self.lunch[...])
            #expect(try HandLog.undo(app, copied.undo).kind == "undone")
            #expect(try HandLog.stored(app) == Self.lunch)
        }

        @Test func foodDeletedMeanwhileIsLeftOut() throws {
            let app = try HandLog.app(Self.lunch)
            _ = try HandLog.delete(app, [Self.bread.id.uuidString])
            let moved = try HandLog.place(app, Self.lunch, on: [HandLog.tomorrow])
            #expect(moved.kind == "moved" && moved.foods == 1 && moved.unsaved == nil && moved.name == "Soup, lentil")
            _ = try HandLog.delete(app, [Self.soup.id.uuidString])
            let revision = app.revision
            for intent in [FoodMove.Intent.move, .copy] {
                let late = try HandLog.place(app, Self.lunch, intent, on: [HandLog.tomorrow])
                #expect(late.kind == "tooLate" && late.canRetry == false && late.undo == nil && late.toDay == nil)
            }
            #expect(app.revision == revision)
        }

        /// Changed by something else since the records were read: that's the food that's moved, and it isn't passed over for being older.
        @Test func theStoresOwnCopyIsMoved() throws {
            let app = try HandLog.app(Self.lunch)
            _ = try HandLog.day(app)
            var theirs = Self.soup
            theirs.nutrients.kcal = 500
            theirs.updatedAt = MacroAppTests.date(HandLog.now + 60_000)
            try app.database.save([theirs])
            let moved = try HandLog.place(app, Self.lunch, on: ["2026-12-14", "2026-12-15"])
            #expect(moved.foods == 2 && moved.unsaved == nil)
            #expect(try HandLog.stored(app).filter { $0.name == "Soup, lentil" }.map(\.nutrients.kcal) == [500, 500])
            #expect(try HandLog.stored(app, Self.soup)?.day.iso == "2026-12-14")
        }

        /// Lunch moved to `days`, while later copies of `foods` come into the store, which keeps those.
        private static func moved(passingOver foods: [FoodEntry], _ app: MacroApp, on days: [String]) throws -> MacroReceipt {
            app.beforeSave = { _ in
                app.beforeSave = nil
                _ = try? app.database.save(
                    foods.map { food in
                        var theirs = food
                        theirs.updatedAt = MacroAppTests.date(HandLog.now + 3_600_000)
                        return theirs
                    })
            }
            return try HandLog.place(app, lunch, on: days)
        }

        /// The other is moved, and the person is told of this one, which has no more to it on several days.
        @Test(arguments: [[HandLog.tomorrow], [HandLog.tomorrow, "2026-12-16", "2026-12-17"]])
        func aFoodTheStorePassesOverStaysAndIsSaid(days: [String]) throws {
            let app = try HandLog.app(Self.lunch)
            let some = try Self.moved(passingOver: [Self.bread], app, on: days)
            #expect(some.kind == "moved" && some.foods == 1 && some.unsaved == 1 && some.left == [Self.bread.id.uuidString])
            #expect(try HandLog.stored(app, Self.bread)?.day.iso == HandLog.yesterday && HandLog.stored(app, Self.soup)?.day.iso == HandLog.tomorrow)
            let undone = try HandLog.undo(app, some.undo)
            #expect(undone.kind == "undone" && undone.foods == 1 && undone.unsaved == nil, "the one that stayed is nothing to it")
            #expect(try HandLog.stored(app).map(\.day.iso) == [HandLog.yesterday, HandLog.yesterday])
        }

        @Test func aMoveTheStorePassesOverIsRefused() throws {
            let app = try HandLog.app(Self.lunch)
            let none = try Self.moved(passingOver: Self.lunch, app, on: [HandLog.tomorrow])
            #expect(none.kind == "notSaved" && none.foods == 2 && none.undo == nil && none.toDay == nil && none.canRetry == false)
        }

        /// The foods stay where they are, and the days after the first have copies all the same: it's those that are said, and taken back.
        @Test func aMoveThatOnlyLeftItsCopiesIsACopy() throws {
            for first in 14...19 {
                let app = try HandLog.app(Self.lunch)
                let copied = try Self.moved(passingOver: Self.lunch, app, on: ["2026-12-\(first + 1)", "2026-12-\(first)"])
                #expect(copied.kind == "copied" && copied.foods == 2 && copied.kcal == 400 && copied.toDays == nil)
                #expect(copied.toDay?.day == "2026-12-\(first + 1)")
                #expect(copied.unsaved == 2 && copied.left == Self.lunch.map(\.id.uuidString))
                #expect(try HandLog.stored(app).map(\.day.iso) == [13, 13, first + 1, first + 1].map { "2026-12-\($0)" })
                #expect(try HandLog.undo(app, copied.undo).kind == "undone")
                #expect(try HandLog.stored(app).map(\.id) == Self.lunch.map(\.id))
            }
        }

        /// Logged at a time that was picked, they have one moment, and the page has them in an order all the same.
        @Test(arguments: [FoodMove.Intent.move, .copy]) func foodsOfOneMomentKeepThePagesOrder(intent: FoodMove.Intent) throws {
            let foods = (1...8).map { HandLog.food("Food \($0)", 100, at: HandLog.at(13, daysAgo: 1)) }
            let app = try HandLog.app(foods)
            let page = try app.records(at: HandLog.moment()).entries(Set(foods.map(\.id))).map(\.name)
            _ = try HandLog.place(app, foods, intent, now: true)
            #expect(try HandLog.stored(app).filter { $0.day.iso == HandLog.today }.map(\.name) == page)
        }

        @Test func aLaterMoveIsTheOneToTakeBack() throws {
            let app = try HandLog.app(Self.lunch)
            let first = try HandLog.place(app, Self.lunch, on: [HandLog.tomorrow])
            let second = try HandLog.place(app, [Self.soup], on: ["2026-12-16"])
            #expect(try HandLog.undo(app, first.undo).kind == "tooLate")
            #expect(try HandLog.undo(app, second.undo).kind == "undone")
            #expect(try HandLog.stored(app).map(\.day.iso) == [HandLog.tomorrow, HandLog.tomorrow])
        }

        /// The copies are what's left of the move by then.
        @Test func aMovesUndoTakesItsCopiesOutWhenItsFoodsAreGone() throws {
            for gone in [2, 4] {
                let app = try HandLog.app(Self.lunch)
                let moved = try HandLog.place(app, Self.lunch, on: ["2026-12-14", "2026-12-15"])
                // By something else: deleted here, they'd have an Undo of their own.
                try app.delete(FoodEntry.self, ids: HandLog.stored(app).prefix(gone).map(\.id), HandLog.moment())
                let undone = try HandLog.undo(app, moved.undo)
                #expect(undone.kind == (gone == 2 ? "undone" : "tooLate") && undone.foods == 0 && undone.unsaved == nil)
                #expect(try HandLog.stored(app).isEmpty)
            }
        }

        /// Its Undo would delete the copy from where it is by now.
        @Test func aCopyMovedOnIsNoLongerTheMovesToTakeBack() throws {
            let app = try HandLog.app(Self.lunch)
            let first = try HandLog.place(app, Self.lunch, on: [HandLog.today, HandLog.tomorrow])
            let copy = try #require(try HandLog.stored(app).last)
            _ = try HandLog.place(app, [copy], on: ["2026-12-16"])
            #expect(try HandLog.undo(app, first.undo).kind == "tooLate")
            #expect(try HandLog.stored(app).map(\.day.iso) == [HandLog.today, HandLog.today, HandLog.tomorrow, "2026-12-16"])
        }

        @Test func foodsGoToOnePlaceThatThereIs() throws {
            let app = try HandLog.app(Self.lunch)
            #expect(throws: MacroCoreError.self) { try HandLog.place(app, Self.lunch) }
            #expect(throws: MacroCoreError.self) { try HandLog.place(app, Self.lunch, now: true, to: HandLog.now) }
            #expect(throws: MacroCoreError.self) { try HandLog.place(app, Self.lunch, now: true, on: [HandLog.today]) }
            #expect(throws: MacroCoreError.self) { try HandLog.place(app, Self.lunch, to: HandLog.now, on: [HandLog.today]) }
            #expect(throws: MacroCoreError.invalidRequest("Not a day")) { try HandLog.place(app, Self.lunch, on: [HandLog.today, "Tuesday"]) }
            let request = BridgeJSON.string(MacroPlaceRequest(action: UUID().uuidString, ids: [], intent: "lend", now: true, days: []))
            #expect(throws: MacroCoreError.self) { try app.placeFoodsJSON(requestJSON: request, nowMillis: HandLog.now, zoneID: HandLog.newYork) }
            #expect(try HandLog.stored(app) == Self.lunch)
        }
    }
}
