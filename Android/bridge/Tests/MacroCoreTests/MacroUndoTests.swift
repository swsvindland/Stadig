import Foundation
import NutritionEngine
import SystemCore
import SystemRecords
import Testing

@testable import MacroCore
@testable import SQLiteStore

extension MacroCoreSuites {
    /// Taking an action back: a token for each, good once, and until something else is done to the same food.
    @Suite("Macro's Undo")
    struct MacroUndoTests {
        static let soup = HandLog.food("Soup", 310, at: HandLog.at(13, daysAgo: 1))
        static let eggs = HandLog.food("Yogurt, Greek, plain, nonfat", 210, at: HandLog.at(8, daysAgo: 1))

        @Test func undoOfALogDeletesIt() throws {
            let app = try HandLog.app([Self.soup])
            let logged = try HandLog.again(app, "food", [Self.soup.id.uuidString])
            let undone = try HandLog.undo(app, logged.undo)
            #expect(undone.kind == "undone" && undone.foods == 1 && undone.undo == nil && undone.status.revision == logged.status.revision + 1)
            #expect(try HandLog.stored(app) == [Self.soup])
            #expect(try app.database.deletedIDs(FoodEntry.self).count == 1)
        }

        @Test func undoOfADeleteBringsBackAllOfIt() throws {
            let app = try HandLog.app([Self.soup, Self.eggs])
            let deleted = try HandLog.delete(app, [Self.soup.id.uuidString, Self.eggs.id.uuidString])
            #expect(deleted.kind == "deleted" && deleted.name == nil && deleted.foods == 2 && deleted.kcal == 520)
            #expect(try HandLog.stored(app).isEmpty && HandLog.day(app, HandLog.yesterday).summary.kcal == 0)
            let undone = try HandLog.undo(app, deleted.undo, at: HandLog.now + 4_000)
            #expect(undone.kind == "undone" && undone.foods == 2)
            let back = try HandLog.stored(app)
            #expect(back.map(\.id) == [Self.eggs.id, Self.soup.id] && back.map(\.date) == [Self.eggs.date, Self.soup.date])
            // As first logged, so a day logged live stays one.
            #expect(back.map(\.firstLogged) == [Self.eggs.updatedAt, Self.soup.updatedAt])

            let one = try HandLog.delete(app, [Self.eggs.id.uuidString])
            #expect(one.name == "Yogurt, Greek, plain, nonfat" && one.foods == 1 && one.kcal == 210)
        }

        /// The store stamps a deletion past the copy it replaces, whatever the clock says (`RecordRules.deletionStamp`), and keeps
        /// it over any older save. A clock set back between the two, or behind the food's own stamp, mustn't lose the food.
        @Test(arguments: [0, -1, -90_000, -3_600_000] as [Int64], [HandLog.at(13, daysAgo: 1), HandLog.now, HandLog.at(9, daysAgo: -2)])
        func undoOfADeleteBeatsTheDeletion(step: Int64, stamped: Int64) throws {
            var soup = Self.soup
            soup.updatedAt = MacroAppTests.date(stamped)
            let app = try HandLog.app([soup])
            let deleted = try HandLog.delete(app, [soup.id.uuidString])
            let current = RecordVersion(
                kind: FoodEntry.kind, uuid: soup.id, updatedAt: soup.updatedAt, schemaVersion: FoodEntry.schemaVersion, payload: Data(),
                deleted: false)
            let deletion = RecordRules.deletionStamp(now: MacroAppTests.date(HandLog.now), after: current)
            #expect(try HandLog.undo(app, deleted.undo, at: HandLog.now + step).kind == "undone")
            let back = try #require(try HandLog.stored(app).first)
            #expect(back.id == soup.id && back.updatedAt > deletion)
            #expect(try HandLog.day(app, HandLog.yesterday, at: HandLog.now + step).summary.kcal == 310)
        }

        @Test func undoTwiceDoesNothing() throws {
            let app = try HandLog.app([Self.soup])
            let deleted = try HandLog.delete(app, [Self.soup.id.uuidString])
            _ = try HandLog.undo(app, deleted.undo)
            let revision = app.revision
            let again = try HandLog.undo(app, deleted.undo)
            #expect(again.kind == "nothing" && again.foods == 0 && app.revision == revision)
            #expect(try HandLog.stored(app).count == 1)
        }

        /// The page offers the first one's until the second one's receipt is there, and it can be pressed in between.
        @Test func theOneBeforeTheLastCanBeUndoneToo() throws {
            let app = try HandLog.app([Self.soup, Self.eggs])
            let first = try HandLog.delete(app, [Self.soup.id.uuidString])
            let second = try HandLog.delete(app, [Self.eggs.id.uuidString])
            #expect(first.undo != second.undo)
            #expect(try HandLog.undo(app, first.undo).kind == "undone")
            #expect(try HandLog.stored(app).map(\.id) == [Self.soup.id])
            #expect(try HandLog.undo(app, first.undo).kind == "nothing")
            #expect(try HandLog.undo(app, second.undo).kind == "undone", "still there after the one before it was taken back")
            #expect(try HandLog.stored(app).map(\.id) == [Self.eggs.id, Self.soup.id])
            #expect(try HandLog.undo(app, second.undo).kind == "nothing")
        }

        @Test func theLastEightCanBeUndone() throws {
            let app = try HandLog.app([Self.soup])
            let logged = try (0..<9).map { _ in try HandLog.again(app, "food", [Self.soup.id.uuidString]) }
            let late = try HandLog.undo(app, logged[0].undo)
            #expect(late.kind == "tooLate" && late.canRetry == false && late.foods == 0)
            for receipt in logged[1...] { #expect(try HandLog.undo(app, receipt.undo).kind == "undone") }
            #expect(try HandLog.stored(app).count == 2, "the soup, and the first of the nine")
        }

        /// Taking the first edit back would take the second with it, also once that has been taken back itself.
        @Test func whatALaterActionChangedStays() throws {
            let app = try HandLog.app([Self.soup, Self.eggs])
            let moment = try HandLog.moment()
            func edit(_ kcal: Double) throws -> MacroReceipt {
                var soup = Self.soup
                soup.nutrients.kcal = kcal
                return try app.update([soup], as: .saved, moment)
            }
            let first = try edit(400)
            let other = try HandLog.delete(app, [Self.eggs.id.uuidString])
            let second = try edit(500)
            #expect(try HandLog.undo(app, first.undo).kind == "tooLate")
            #expect(try HandLog.stored(app).map(\.nutrients.kcal) == [500])
            #expect(try HandLog.undo(app, second.undo).kind == "undone")
            #expect(try HandLog.undo(app, first.undo).kind == "tooLate")
            #expect(try HandLog.stored(app).map(\.nutrients.kcal) == [400])
            #expect(try HandLog.undo(app, other.undo).kind == "undone", "that was another food")
        }

        /// Each of the taps on what's tracked: taken back once, still there to take back after something newer was done, and gone when that
        /// newer thing took it away itself.
        @Test(arguments: ["water", "doses", "extra", "drink"]) func whatsTrackedIsTakenBack(what: String) throws {
            typealias Hand = HandTrackers
            func tap(_ app: MacroApp, at millis: Int64) throws -> MacroReceipt {
                switch what {
                case "water": return try Hand.water(app, at: millis)
                case "doses": return try Hand.mark(app, Hand.ids(Hand.fishOil), time: "morning", at: millis)
                case "extra": return try Hand.extra(app, Hand.fishOil, at: millis)
                default: return try Hand.drink(app, usual: try #require(try Hand.page(app).drinks).usual[0].id, at: millis)
                }
            }
            func left(_ app: MacroApp) throws -> Int { try Hand.waters(app).count + Hand.logs(app).count + HandLog.stored(app).count - 1 }
            let cola = Hand.drunk("Cola, diet", 355, caffeine: 46, at: HandLog.at(12, daysAgo: 1))
            let app = try Hand.app([Hand.fishOil], entries: [cola])
            let count = what == "doses" ? 2 : 1
            let first = try tap(app, at: HandLog.now)
            #expect(try first.undo != nil && left(app) == count)
            let undone = try HandLog.undo(app, first.undo)
            #expect(try undone.kind == "undone" && undone.undo == nil && left(app) == 0)
            #expect(try HandLog.undo(app, first.undo).kind == "nothing", "twice")

            let second = try tap(app, at: HandLog.now + 1_000)
            _ = try Hand.water(app, 500, at: HandLog.now + 2_000)
            #expect(try HandLog.undo(app, second.undo).kind == "undone", "after something newer")
            #expect(try left(app) == 1 && Hand.waters(app).map(\.ml) == [500])

            let third = try tap(app, at: HandLog.now + 3_000)
            let moment = try HandLog.moment(HandLog.now + 4_000)
            try app.delete(WaterLog.self, ids: Hand.waters(app).map(\.id), moment)
            try app.delete(SupplementLog.self, ids: Hand.logs(app).map(\.id), moment)
            try app.delete(FoodEntry.self, ids: HandLog.stored(app).map(\.id).filter { $0 != cola.id }, moment)
            #expect(try HandLog.undo(app, third.undo).kind == "nothing" && left(app) == 0)
        }

        /// It couldn't be taken back, and something else was logged before it was tried again.
        @Test func aFailedUndoIsThereAfterTheNextAction() throws {
            let app = try HandLog.app([Self.soup, Self.eggs])
            let deleted = try HandLog.delete(app, [Self.soup.id.uuidString])
            app.database.nextCommitFailure = .database(code: 13, message: "disk full")
            #expect(throws: MacroCoreError.self) { try HandLog.undo(app, deleted.undo) }
            let logged = try HandLog.again(app, "food", [Self.eggs.id.uuidString])
            #expect(try HandLog.undo(app, deleted.undo).kind == "undone")
            #expect(try HandLog.undo(app, logged.undo).kind == "undone")
            #expect(try HandLog.stored(app).map(\.id) == [Self.eggs.id, Self.soup.id])
        }

        /// Taken back, and then something else done: it's still taken back, and not overtaken.
        @Test func whatWasTakenBackStaysSo() throws {
            let app = try HandLog.app([Self.soup, Self.eggs])
            let deleted = try HandLog.delete(app, [Self.soup.id.uuidString])
            _ = try HandLog.undo(app, deleted.undo)
            _ = try HandLog.delete(app, [Self.eggs.id.uuidString])
            #expect(try HandLog.undo(app, deleted.undo).kind == "nothing")
        }

        /// The Undo of a logged food couldn't be saved, and the person deletes the food by hand, which is a newer action: it's gone all
        /// the same, and isn't said not to be. With the food brought back by the delete's own Undo, there's something to undo again,
        /// and it's too late for it.
        @Test func aFailedUndoOfFoodDeletedByHandIsDone() throws {
            let app = try HandLog.app([Self.soup])
            let logged = try HandLog.again(app, "food", [Self.soup.id.uuidString])
            HandLog.failNextSave(app)
            #expect(throws: MacroCoreError.self) { try HandLog.undo(app, logged.undo) }
            #expect(try HandLog.stored(app).count == 2)
            let copy = try #require(try HandLog.stored(app).last)
            let deleted = try HandLog.delete(app, [copy.id.uuidString])
            let revision = app.revision
            let late = try HandLog.undo(app, logged.undo)
            #expect(late.kind == "nothing" && late.canRetry == nil && app.revision == revision)
            #expect(try HandLog.undo(app, deleted.undo).kind == "undone", "the delete can still be taken back")
            #expect(try HandLog.undo(app, logged.undo).kind == "tooLate")
            #expect(try HandLog.stored(app).count == 2)
        }

        /// One of the two foods it logged is still there, so it hasn't been taken back, whatever has been done since.
        @Test func anOvertakenUndoWithFoodLeftIsRefused() throws {
            let app = try HandLog.app([Self.soup, Self.eggs])
            let logged = try HandLog.again(app, "meal", [Self.soup.id.uuidString, Self.eggs.id.uuidString])
            let copies = try HandLog.stored(app).filter { $0.source == .copied }.map(\.id.uuidString)
            try #require(copies.count == 2)
            _ = try HandLog.delete(app, [copies[0]])
            #expect(try HandLog.undo(app, logged.undo).kind == "tooLate")
            _ = try HandLog.delete(app, [copies[1]])
            #expect(try HandLog.undo(app, logged.undo).kind == "nothing")
        }

        /// What was logged is gone by another way, so there's nothing left to take back, and it's as the Undo would have it.
        @Test func anUndoOfFoodThatHasGoneIsDone() throws {
            let app = try HandLog.app([Self.soup])
            let logged = try HandLog.again(app, "food", [Self.soup.id.uuidString])
            let moment = try HandLog.moment()
            let copy = try #require(try HandLog.stored(app).last)
            try app.delete(FoodEntry.self, ids: [copy.id], moment)
            let undone = try HandLog.undo(app, logged.undo)
            #expect(undone.kind == "nothing" && undone.canRetry == nil)
        }

        /// A second tap on Delete finds nothing, and the first is still there to take back.
        @Test func doingNothingLeavesTheLastUndo() throws {
            let app = try HandLog.app([Self.soup])
            let deleted = try HandLog.delete(app, [Self.soup.id.uuidString])
            #expect(try HandLog.delete(app, [Self.soup.id.uuidString]).kind == "nothing")
            #expect(try HandLog.undo(app, deleted.undo).kind == "undone")
        }

        @Test func anUndoThatFailedCanBeTriedAgain() throws {
            let app = try HandLog.app([Self.soup])
            let deleted = try HandLog.delete(app, [Self.soup.id.uuidString])
            app.database.nextCommitFailure = .database(code: 13, message: "disk full")
            #expect(throws: MacroCoreError.self) { try HandLog.undo(app, deleted.undo) }
            #expect(try HandLog.undo(app, deleted.undo).kind == "undone")
            #expect(try HandLog.stored(app).count == 1)
        }

        /// The store has a later copy than the one brought back. It's not saved, which isn't done with: later on it can be.
        @Test func anUndoTheStorePassedOverCanBeTriedAgain() throws {
            let app = try HandLog.app([Self.soup])
            let deleted = try HandLog.delete(app, [Self.soup.id.uuidString])
            var theirs = Self.soup
            theirs.updatedAt = MacroAppTests.date(HandLog.now + 60_000)
            try app.database.save([theirs])
            let early = try HandLog.undo(app, deleted.undo, at: HandLog.now + 1_000)
            #expect(early.kind == "notUndone" && early.foods == 1 && early.kcal == 0 && early.undo == nil && early.canRetry == true)
            #expect(try HandLog.undo(app, deleted.undo, at: HandLog.now + 120_000).kind == "undone")
        }

        /// The store has a later copy of one of the two.
        @Test func anUndoOfSomeOfItSaysHowManyWerent() throws {
            let app = try HandLog.app([Self.soup, Self.eggs])
            let deleted = try HandLog.delete(app, [Self.soup.id.uuidString, Self.eggs.id.uuidString])
            var theirs = Self.soup
            theirs.updatedAt = MacroAppTests.date(HandLog.now + 60_000)
            try app.database.save([theirs])
            let undone = try HandLog.undo(app, deleted.undo, at: HandLog.now + 1_000)
            #expect(undone.kind == "undone" && undone.foods == 1 && undone.unsaved == 1 && undone.of == nil)
            #expect(try HandLog.day(app, HandLog.yesterday).summary.kcal == 520, "theirs is read, and is there")
        }

        /// Done at 23:59 and taken back at 00:01: it's of that action, and that action's day.
        @Test func anUndoAfterMidnightIsOfTheDayBefore() throws {
            let app = try HandLog.app([Self.soup])
            let late = HandLog.at(23, 59)
            let after = HandLog.at(0, 1, daysAgo: -1)
            let logged = try HandLog.again(app, "food", [Self.soup.id.uuidString], at: late)
            #expect(try HandLog.day(app, HandLog.today, at: after).summary.kcal == 310)
            let undone = try HandLog.undo(app, logged.undo, at: after)
            #expect(undone.kind == "undone" && undone.status.today == "2026-12-15")
            #expect(try HandLog.stored(app) == [Self.soup])
            #expect(try HandLog.day(app, HandLog.today, at: after).summary.kcal == 0)

            let deleted = try HandLog.delete(app, [Self.soup.id.uuidString], at: after)
            #expect(try HandLog.undo(app, deleted.undo, at: after + 1_000).kind == "undone")
            let back = try #require(try HandLog.stored(app).first)
            #expect(back.day.iso == HandLog.yesterday && back.date == Self.soup.date)
        }

        /// Something else is saved before the Undo is tapped: a weigh-in, or a kind after which everything is read again.
        @Test(arguments: [false, true]) func anUndoStandsThroughAnotherSave(readsAgain: Bool) throws {
            let app = try HandLog.app([Self.soup, Self.eggs])
            let deleted = try HandLog.delete(app, [Self.soup.id.uuidString])
            let moment = try HandLog.moment(HandLog.now + 1_000)
            if readsAgain {
                try app.put([WaterLog(date: moment.now, day: moment.today, ml: 300, updatedAt: moment.now)], moment)
            } else {
                try app.put([WeighIn(date: moment.now, kg: 81.4, updatedAt: moment.now)], moment)
            }
            #expect(try HandLog.day(app, HandLog.yesterday, at: HandLog.now + 2_000).summary.kcal == 210)
            #expect(try HandLog.undo(app, deleted.undo, at: HandLog.now + 3_000).kind == "undone")
            #expect(try HandLog.day(app, HandLog.yesterday, at: HandLog.now + 4_000).summary.kcal == 520)
        }

        /// Past midnight and back again: the food is on the day it was on, though its time is another zone's.
        @Test func undoOfAnEditPutsItBack() throws {
            var soup = Self.soup
            soup.day = MacroAppTests.monday.adding(days: -3)
            let app = try HandLog.app([soup])
            _ = try HandLog.day(app)
            var moved = soup
            moved.date = MacroAppTests.date(HandLog.at(1))
            moved.nutrients.kcal = 400
            let receipt = try app.update([moved], as: .saved, try HandLog.moment())
            #expect(receipt.kind == "saved" && receipt.name == "Soup" && receipt.foods == 1 && receipt.kcal == 400)
            let edited = try #require(try HandLog.stored(app).first)
            #expect(edited.day.iso == HandLog.today && edited.nutrients.kcal == 400 && edited.loggedAt == soup.updatedAt)

            #expect(try HandLog.undo(app, receipt.undo, at: HandLog.now - 60_000).kind == "undone")
            let back = try #require(try HandLog.stored(app).first)
            #expect(back.day == soup.day && back.date == soup.date && back.nutrients == soup.nutrients)
            #expect(back.updatedAt > edited.updatedAt && back.loggedAt == soup.updatedAt)
        }

        /// The person changed it and isn't told that it's saved.
        @Test func aFoodGoneMeanwhileIsntEdited() throws {
            let app = try HandLog.app([Self.soup])
            let late = try app.update([Self.eggs], as: .saved, try HandLog.moment())
            #expect(late.kind == "tooLate" && late.canRetry == false)
            #expect(try HandLog.stored(app) == [Self.soup])
        }

        /// The food an edit was of has gone by another way: there's nothing to put back as it was.
        @Test func anUndoOfAnEditOfFoodThatHasGoneIsRefused() throws {
            let app = try HandLog.app([Self.soup])
            let moment = try HandLog.moment()
            var changed = Self.soup
            changed.nutrients.kcal = 400
            let edited = try app.update([changed], as: .saved, moment)
            try app.delete(FoodEntry.self, ids: [Self.soup.id], moment)
            #expect(try HandLog.undo(app, edited.undo).kind == "tooLate")
            #expect(try HandLog.stored(app).isEmpty)
        }

        @Test func aMealComesBackWhole() throws {
            let meal = SavedMeal(name: "The usual", from: [Self.soup, Self.eggs], updatedAt: Self.soup.date)
            let app = try HandLog.app(meals: [meal])
            let moment = try HandLog.moment()
            try app.records(at: moment)
            try app.delete(SavedMeal.self, ids: [meal.id], moment)
            let token = app.actions.undoable(.meal(meal, past: MacroActions.past([meal.updatedAt], moment)))
            #expect(try HandLog.undo(app, token, at: HandLog.now - 60_000).kind == "undone")
            var back = try #require(try app.database.all(SavedMeal.self).first)
            #expect(app.records?.savedMeals == [back] && back.updatedAt > meal.updatedAt)
            back.updatedAt = meal.updatedAt
            #expect(back == meal)
        }

        /// A saved meal the store has a later copy of isn't brought back over it, and that's not a food that wasn't saved.
        @Test func aMealTheStorePassedOverCanBeTriedAgain() throws {
            let meal = SavedMeal(name: "The usual", from: [Self.soup, Self.eggs], updatedAt: Self.soup.date)
            let app = try HandLog.app(meals: [meal])
            let moment = try HandLog.moment()
            try app.records(at: moment)
            try app.delete(SavedMeal.self, ids: [meal.id], moment)
            let token = app.actions.undoable(.meal(meal, past: MacroActions.past([meal.updatedAt], moment)))
            var theirs = meal
            theirs.updatedAt = MacroAppTests.date(HandLog.now + 60_000)
            try app.database.save([theirs])
            let early = try HandLog.undo(app, token, at: HandLog.now + 1_000)
            #expect(early.kind == "notUndone" && early.foods == 2 && early.undo == nil)
            #expect(try HandLog.undo(app, token, at: HandLog.now + 120_000).kind == "undone")
        }
    }
}
