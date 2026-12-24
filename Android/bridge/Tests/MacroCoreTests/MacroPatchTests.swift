import Foundation
import NutritionEngine
import SystemCore
import SystemRecords
import Testing

@testable import MacroCore
@testable import SQLiteStore

extension MacroCoreSuites {
    /// The held records after a write are what reading the store again would give, without reading it.
    @Suite("Macro's records")
    struct MacroPatchTests {
        /// `body` with a handle on a store on disk, which another handle can read beside it.
        private func onDisk(
            _ entries: [FoodEntry], meals: [SavedMeal] = [], _ body: (MacroApp, _ fresh: (Int64) throws -> MacroRecords) throws -> Void
        ) throws {
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent("MacroPatchTests-\(UUID().uuidString)")
            defer { try? FileManager.default.removeItem(at: folder) }
            let path = folder.appendingPathComponent("macro.sqlite").path
            try body(try HandLog.app(entries, meals: meals, path: path)) { millis in
                try MacroApp(path: path, catalogPath: "", inMemory: false).records(at: try HandLog.moment(millis))
            }
        }

        @Test func aWriteReadsNothingAgain() throws {
            let soup = HandLog.food("Soup", 310, at: HandLog.at(13, daysAgo: 1))
            let app = try HandLog.app([soup])
            _ = try HandLog.day(app)
            app.beforeRead = { .storage("read again") }
            let logged = try HandLog.again(app, "food", [soup.id.uuidString])
            #expect(try HandLog.day(app).summary.kcal == 310)
            _ = try HandLog.undo(app, logged.undo)
            #expect(try HandLog.day(app).summary.kcal == 0)
            let deleted = try HandLog.delete(app, [soup.id.uuidString])
            _ = try HandLog.undo(app, deleted.undo)
            _ = try app.update([soup], as: "saved", try HandLog.moment())
            _ = try HandLog.settle(app)
            #expect(try HandLog.day(app, HandLog.yesterday).summary.kcal == 310)
        }

        @Test func aPatchedReadEqualsAFreshOne() throws {
            let zone = try HandLog.moment().calendar
            var log = MacroLogTests.usualWeek()
            // One logged by a clock with a fraction of a millisecond, and three at one moment with one stamp.
            log.append(HandLog.food("Tea", 2, at: HandLog.at(8)))
            try onDisk(log) { app, fresh in
                var now = HandLog.now
                /// The next write's moment, a little later, after which the two are compared.
                func step(_ what: String, _ write: (Int64) throws -> Void) throws {
                    now += 61_000
                    try write(now)
                    let held = try app.records(at: try HandLog.moment(now))
                    let read = try fresh(now)
                    #expect(held.foodLog.all.map(\.id) == read.foodLog.all.map(\.id), "the order after \(what)")
                    #expect(held.foodLog.eaten == read.foodLog.eaten && held.foodLog.upcoming == read.foodLog.upcoming, "the split after \(what)")
                    #expect(held.foodLog.all == read.foodLog.all && held.savedMeals == read.savedMeals, "\(what)")
                }
                func food(_ name: String) throws -> FoodEntry { try #require(app.records?.foodLog.all.last { $0.name == name }) }
                _ = try HandLog.day(app)

                var undo: Int?
                try step("a log") { _ = try HandLog.again(app, "food", [try food("Oatmeal").id.uuidString], at: $0) }
                try step("a meal") { _ = try HandLog.again(app, "allUsual", on: HandLog.yesterday, at: $0) }
                try step("three at one moment") { now in
                    let made = (0...2).map { HandLog.food("Berry \($0)", 20, at: HandLog.at(8)) }
                    _ = try app.log(made, as: .foods, try HandLog.moment(now))
                }
                try step("food for later") { now in
                    _ = try app.log([HandLog.food("Dinner", 700, at: HandLog.at(19))], as: .foods, try HandLog.moment(now))
                }
                try step("a time with a fraction of a millisecond") { now in
                    var odd = HandLog.food("Odd", 30, at: HandLog.at(8))
                    odd.date = odd.date.addingTimeInterval(0.000_4)
                    odd.micros = ["caffeine": 1.0 / 3]
                    _ = try app.log([odd], as: .foods, try HandLog.moment(now))
                }
                try step("an edit") { now in
                    var tea = try food("Tea")
                    tea.nutrients.kcal = 40.1
                    undo = try app.update([tea], as: "saved", try HandLog.moment(now)).undo
                }
                try step("the edit's Undo") { undo = try HandLog.undo(app, undo, at: $0).undo }
                try step("a move past midnight") { now in
                    var berry = try food("Berry 1")
                    berry.date = berry.date.addingTimeInterval(-9 * 3_600)
                    let receipt = try app.update([berry], as: "moved", try HandLog.moment(now))
                    #expect(try food("Berry 1").day == Day(berry.date, calendar: zone) && receipt.kind == "moved")
                }
                try step("a delete") {
                    undo = try HandLog.delete(app, [try food("Berry 0").id.uuidString, try food("Dinner").id.uuidString], at: $0).undo
                }
                try step("the delete's Undo") { _ = try HandLog.undo(app, undo, at: $0) }
                now = HandLog.at(19)
                try step("dinner's time") { _ in }
            }
        }

        @Test func savedMealsAreKeptInStepToo() throws {
            func meal(_ name: String, at hour: Int) -> SavedMeal {
                let food = HandLog.food(name, 100, at: HandLog.at(hour, daysAgo: 1))
                return SavedMeal(name: name, from: [food], updatedAt: food.date)
            }
            let meals = [meal("Oats", at: 7), meal("Wrap", at: 8), meal("Bowl", at: 9)]
            try onDisk([], meals: meals) { app, fresh in
                let moment = try HandLog.moment()
                try app.records(at: moment)
                #expect(app.records?.savedMeals.map(\.name) == ["Bowl", "Wrap", "Oats"])
                var renamed = meals[0]
                renamed.name = "Porridge"
                try app.save([SavedMealEdits.stamped(renamed, at: moment.now)], moment)
                #expect(app.records?.savedMeals.map(\.name) == ["Porridge", "Bowl", "Wrap"])
                #expect(try app.records == fresh(HandLog.now))
                try app.delete(SavedMeal.self, ids: [meals[1].id], moment)
                #expect(app.records?.savedMeals.map(\.name) == ["Porridge", "Bowl"])
                #expect(try app.records == fresh(HandLog.now))
            }
        }

        /// A save the store passed over changes nothing here either.
        @Test func whatWasntWrittenIsntTakenIn() throws {
            let soup = HandLog.food("Soup", 310, at: HandLog.at(8))
            try onDisk([soup]) { app, fresh in
                let moment = try HandLog.moment()
                try app.records(at: moment)
                var older = soup
                older.name = "Stew"
                older.updatedAt = soup.updatedAt.addingTimeInterval(-1)
                #expect(try app.save([older], moment)[soup.id] == .notNewer)
                #expect(app.records?.foodLog.all == [soup])
                #expect(try app.records == fresh(HandLog.now))
            }
        }

        /// A kind that isn't kept in step is read again, once, by the next call that needs the records, and is analysed for.
        @Test func anyOtherKindIsReadAgain() throws {
            try onDisk([]) { app, fresh in
                let before = try HandLog.settle(app)
                var reads = 0
                app.beforeRead = {
                    reads += 1
                    return nil
                }
                let weighed = WeighIn(date: MacroAppTests.date(HandLog.at(7)), kg: 81.4, updatedAt: MacroAppTests.date(HandLog.now))
                try app.save([weighed], try HandLog.moment())
                #expect(reads == 0 && app.records?.weighIns.contains(weighed) == false)
                #expect(try HandLog.day(app).analysis == before.analysis + 1)
                #expect(reads == 1 && app.records?.weighIns.contains(weighed) == true)
                _ = try HandLog.day(app)
                #expect(try reads == 1 && app.records == fresh(HandLog.now))
            }
        }
    }
}
