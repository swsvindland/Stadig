import BridgeSupport
import Foundation
import NutritionEngine
import SystemCore
import SystemRecords
import Testing

@testable import MacroCore
@testable import SQLiteStore

extension HandLog {
    /// The meal so far, which food logged at the time would join.
    static func meal(
        _ app: MacroApp, on day: String? = nil, picked: Int64? = nil, at millis: Int64 = now, zone: String = newYork
    ) throws -> MacroMeal? {
        try mealScreen(app, MacroMealRequest(day: day, pickedMillis: picked, skipping: []), at: millis, zone: zone)
    }

    /// A saved meal's page.
    static func page(
        _ app: MacroApp, _ meal: SavedMeal, without skipping: [FoodEntry] = [], on day: String? = nil, picked: Int64? = nil,
        at millis: Int64 = now, zone: String = newYork
    ) throws -> MacroMeal? {
        let request = MacroMealRequest(saved: meal.id.uuidString, day: day, pickedMillis: picked, skipping: skipping.map(\.id.uuidString))
        return try mealScreen(app, request, at: millis, zone: zone)
    }

    private static func mealScreen(_ app: MacroApp, _ request: MacroMealRequest, at millis: Int64, zone: String) throws -> MacroMeal? {
        let screen: MacroMealScreen = try decode(app.mealJSON(requestJSON: BridgeJSON.string(request), nowMillis: millis, zoneID: zone))
        return screen.meal
    }

    static func change(
        _ app: MacroApp, _ kind: MacroMealChangeKind, _ meal: SavedMeal? = nil, _ foods: [FoodEntry] = [], name: String? = nil,
        record: String? = nil, amount: MacroAmountRequest? = nil, on day: String? = nil, picked: Int64? = nil,
        action: String = UUID().uuidString, at millis: Int64 = now, zone: String = newYork
    ) throws -> MacroReceipt {
        let change = MacroMealChange(
            action: action, kind: kind.rawValue, meal: meal?.id.uuidString, record: record, foods: foods.map(\.id.uuidString), name: name, day: day,
            pickedMillis: picked, amount: amount)
        return try decode(app.changeMealJSON(requestJSON: BridgeJSON.string(change), nowMillis: millis, zoneID: zone))
    }

    static func savedMeals(_ app: MacroApp) throws -> [SavedMeal] { try app.database.all(SavedMeal.self) }
}

extension MacroCoreSuites {
    /// Saved meals. What a change to one comes to is NutritionEngine's and tested there (`SavedMealEdits`), so these are about which meal and
    /// which foods it gets, what's written and what's said.
    @Suite("Macro's saved meals")
    struct MacroMealTests {
        private static let bread = HandLog.food("Bread, rye", 160, at: HandLog.at(12, 30, daysAgo: 1))
        private static let turkey = HandLog.food("Turkey, sliced", 120, at: HandLog.at(12, 31, daysAgo: 1))
        private static let cheese = HandLog.food("Cheese, Swiss", 130, at: HandLog.at(12, 32, daysAgo: 1))
        private static let foods = [bread, turkey, cheese]
        private static let sandwich = SavedMeal(name: "Sandwich", from: foods, updatedAt: foods[2].date)

        private static func same(_ meal: SavedMeal?, _ other: SavedMeal) -> Bool {
            guard var meal else { return false }
            meal.updatedAt = other.updatedAt
            return meal == other
        }

        // MARK: Its page

        @Test func theMealSoFarIsWhatFoodWouldJoin() throws {
            let eggs = HandLog.food("Eggs", 210, at: HandLog.at(8, 30))
            var toast = HandLog.food("Toast", 160, at: HandLog.at(8, 40))
            toast.brand = "Corner Bakery"
            let app = try HandLog.app(Self.foods + [toast, eggs])
            let meal = try #require(try HandLog.meal(app))
            #expect(meal.name == nil && meal.startMillis == HandLog.at(8, 30) && meal.time == nil)
            #expect(meal.foods.map(\.food.name) == ["Eggs", "Toast"] && meal.foods.map(\.food.id) == [eggs, toast].map(\.id.uuidString))
            #expect(meal.foods.map(\.food.caption) == ["1 serving", "Corner Bakery · 1 serving"] && meal.foods.allSatisfy(\.kept))
            #expect(meal.kept == 2 && meal.kcal == 370 && meal.protein == 15 && meal.carbs == 30 && meal.fat == 11)
            #expect(meal.save == MacroMealSave(state: "new", suggestedName: "Eggs and toast"))

            // At a time picked, and on another day at this time.
            let lunch = try #require(try HandLog.meal(app, on: HandLog.yesterday, picked: HandLog.at(12, 45, daysAgo: 1)))
            #expect(lunch.foods.count == 3 && lunch.startMillis == HandLog.at(12, 30, daysAgo: 1))
            #expect(try HandLog.meal(app, on: HandLog.yesterday) == nil && HandLog.meal(app, picked: HandLog.at(3)) == nil)
        }

        @Test func oneFoodIsntAMealToSave() throws {
            let app = try HandLog.app([HandLog.food("Eggs", 210, at: HandLog.at(8, 30))])
            #expect(try HandLog.meal(app)?.save?.state == "alone")
        }

        /// Food planned for a moment from now is with what's just been eaten.
        @Test func foodForLaterIsMarkedSo() throws {
            let app = try HandLog.app([HandLog.food("Eggs", 210, at: HandLog.at(8, 50)), HandLog.food("Toast", 160, at: HandLog.at(9, 10))])
            #expect(try HandLog.meal(app)?.foods.map(\.food.later) == [false, true])
        }

        @Test func aSavedMealsPageHasWhatsLeftIn() throws {
            let app = try HandLog.app(meals: [Self.sandwich])
            let whole = try #require(try HandLog.page(app, Self.sandwich))
            #expect(whole.name == "Sandwich" && whole.startMillis == nil && whole.save == nil)
            #expect(whole.foods.map(\.food.name) == Self.foods.map { FoodLabel.short($0.name) } && whole.foods.allSatisfy { !$0.food.later })
            #expect(whole.kept == 3 && whole.kcal == 410 && whole.time?.kind == "now")
            let some = try #require(try HandLog.page(app, Self.sandwich, without: [Self.cheese], on: HandLog.yesterday))
            #expect(some.foods.map(\.kept) == [true, true, false] && some.kept == 2 && some.kcal == 280)
            #expect(some.time?.kind == "onDay" && some.time?.millis == HandLog.at(9, daysAgo: 1) && some.time?.away == false)
        }

        // MARK: Logging it

        @Test func aMealIsLoggedWholeOrInPart() throws {
            let app = try HandLog.app(meals: [Self.sandwich])
            let whole = try HandLog.change(app, .log, Self.sandwich)
            #expect(whole.kind == "loggedMeal" && whole.name == "Sandwich" && whole.foods == 3 && whole.of == nil && whole.kcal == 410)
            let logged = try HandLog.stored(app)
            // A second apart in their order, the last of them now, and as new food.
            #expect(logged.map(\.name) == Self.foods.map(\.name) && logged.allSatisfy { $0.source == .recipe })
            #expect(logged.map(\.date.wholeMilliseconds) == [HandLog.now - 2_000, HandLog.now - 1_000, HandLog.now])
            #expect(Set(logged.map(\.id)).isDisjoint(with: Self.foods.map(\.id)))
            _ = try HandLog.undo(app, whole.undo)
            #expect(try HandLog.stored(app).isEmpty)

            let some = try HandLog.change(app, .log, Self.sandwich, [Self.turkey], on: HandLog.yesterday, picked: HandLog.at(19, 30, daysAgo: 1))
            #expect(some.kind == "loggedMeal" && some.foods == 2 && some.of == 3 && some.kcal == 290)
            let there = try HandLog.stored(app)
            #expect(there.map(\.name) == ["Bread, rye", "Cheese, Swiss"] && there.allSatisfy { $0.day.iso == HandLog.yesterday })
            #expect(there.first?.date.wholeMilliseconds == HandLog.at(19, 30, daysAgo: 1))
            // With every food left out there's nothing to log.
            #expect(try HandLog.change(app, .log, Self.sandwich, Self.foods).kind == "nothing")
        }

        @Test func aMealIsLoggedOnTheDayTheCallsZoneHas() throws {
            let app = try HandLog.app(meals: [Self.sandwich])
            _ = try HandLog.change(app, .log, Self.sandwich, zone: "Pacific/Auckland")
            #expect(try HandLog.stored(app).allSatisfy { $0.day.iso == HandLog.tomorrow })
        }

        /// The tap failed a minute before midnight. Tried again after it, it logs what it was for, though the meal has been changed since.
        @Test func aLogThatFailedIsTheSameWhenItsTriedAgain() throws {
            let app = try HandLog.app(meals: [Self.sandwich])
            let action = UUID().uuidString
            HandLog.failNextSave(app)
            let late = HandLog.at(23, 59)
            #expect(throws: MacroCoreError.self) { try HandLog.change(app, .log, Self.sandwich, action: action, at: late) }
            _ = try HandLog.change(app, .remove, Self.sandwich, [Self.cheese], at: late + 10_000)
            let again = try HandLog.change(app, .log, Self.sandwich, action: action, at: late + 120_000)
            #expect(again.foods == 3 && again.of == nil)
            #expect(try HandLog.stored(app).allSatisfy { $0.day.iso == HandLog.today })
            #expect(try HandLog.change(app, .log, Self.sandwich, action: action, at: late + 130_000).repeated)
            #expect(try HandLog.stored(app).count == 3)
        }

        // MARK: Saving one

        @Test func aBlankNameTakesTheSuggestedOne() throws {
            let app = try HandLog.app(Self.foods)
            for (typed, name) in [("  \n", "Bread, turkey and cheese"), (" Lunch ", "Lunch")] {
                let record = UUID()
                let saved = try HandLog.change(app, .save, nil, Self.foods, name: typed, record: record.uuidString)
                #expect(saved.kind == "mealSaved" && saved.name == name && saved.foods == 3 && saved.undo == nil && saved.canRetry == nil)
                let meal = try #require(try HandLog.savedMeals(app).first { $0.id == record })
                #expect(meal.name == name && meal.foods == Self.foods && meal.updatedAt.wholeMilliseconds == HandLog.now)
            }
            #expect(try HandLog.stored(app) == Self.foods)
            let meal = try #require(try HandLog.meal(app, on: HandLog.yesterday, picked: HandLog.at(12, 45, daysAgo: 1)))
            #expect(meal.save?.state == "saved" && meal.save?.meal != nil && meal.name == meal.save?.name)
        }

        /// The first answer was lost, and the name has been changed since: it's still one meal. So is one made again after it was deleted.
        @Test func anotherTapSavesTheSameMeal() throws {
            let app = try HandLog.app(Self.foods)
            let record = UUID().uuidString
            _ = try HandLog.change(app, .save, nil, Self.foods, name: "Lunch", record: record)
            _ = try HandLog.change(app, .save, nil, Self.foods, name: "Sandwich", record: record)
            #expect(try HandLog.savedMeals(app).map(\.name) == ["Sandwich"])
            let meal = try #require(try HandLog.savedMeals(app).first)
            _ = try HandLog.change(app, .delete, meal)
            #expect(try HandLog.change(app, .save, nil, Self.foods, name: "Again", record: record).kind == "mealSaved")
            #expect(try HandLog.savedMeals(app).map(\.name) == ["Again"])
        }

        @Test func aMealIsSavedOfTheFoodsThatAreThere() throws {
            let app = try HandLog.app(Self.foods)
            _ = try HandLog.delete(app, [Self.cheese.id.uuidString])
            #expect(try HandLog.change(app, .save, nil, Self.foods, name: "Lunch", record: UUID().uuidString).foods == 2)
            _ = try HandLog.delete(app, [Self.bread.id.uuidString, Self.turkey.id.uuidString])
            #expect(try HandLog.change(app, .save, nil, Self.foods, name: "Lunch", record: UUID().uuidString).kind == "tooLate")
            #expect(try HandLog.savedMeals(app).count == 1)
            #expect(throws: MacroCoreError.self) { try HandLog.change(app, .save, nil, Self.foods, name: "Lunch") }
        }

        // MARK: Changing one

        @Test func aChangedAmountOffersAnUpdate() throws {
            let app = try HandLog.app(Self.foods, meals: [Self.sandwich])
            func lunch() throws -> MacroMeal { try #require(try HandLog.meal(app, on: HandLog.yesterday, picked: HandLog.at(12, 45, daysAgo: 1))) }
            let saved = MacroMealSave(
                state: "saved", meal: Self.sandwich.id.uuidString, name: "Sandwich", suggestedName: "Bread, turkey and cheese")
            #expect(try lunch().save == saved && lunch().name == "Sandwich")
            var turkey = Self.turkey
            turkey.nutrients.kcal = 240
            _ = try app.update([turkey], as: .saved, silently: true, HandLog.moment())
            #expect(try lunch().save?.state == "changed" && lunch().save?.meal == Self.sandwich.id.uuidString && lunch().name == "Sandwich")

            let updated = try HandLog.change(app, .update, Self.sandwich, Self.foods)
            #expect(updated.kind == "mealUpdated" && updated.name == "Sandwich" && updated.foods == 3 && updated.undo == nil)
            #expect(try HandLog.savedMeals(app).map(\.id) == [Self.sandwich.id] && lunch().save == saved)
            #expect(try HandLog.page(app, Self.sandwich)?.kcal == 530)
        }

        /// Renamed from its page, with "Deleted 1 food" still on screen.
        @Test func aRenamedMealKeepsTheUndoOnScreen() throws {
            let app = try HandLog.app(Self.foods, meals: [Self.sandwich])
            let deleted = try HandLog.delete(app, [Self.bread.id.uuidString])
            let renamed = try HandLog.change(app, .rename, Self.sandwich, name: " Turkey sandwich ")
            #expect(renamed.kind == "saved" && renamed.undo == nil && renamed.canRetry == nil)
            #expect(try HandLog.savedMeals(app).map(\.name) == ["Turkey sandwich"] && HandLog.savedMeals(app).first?.foods == Self.foods)
            for name in ["Turkey sandwich", "  ", nil] {
                let revision = app.revision
                #expect(try HandLog.change(app, .rename, Self.sandwich, name: name).kind == "nothing" && app.revision == revision)
            }
            #expect(try HandLog.undo(app, deleted.undo).kind == "undone")
        }

        @Test func theLastFoodOutDeletesTheMealAndUndoBringsItBack() throws {
            let snack = SavedMeal(name: "Snack", from: [Self.bread, Self.cheese], updatedAt: Self.cheese.date)
            let app = try HandLog.app(meals: [snack])
            let one = try HandLog.change(app, .remove, snack, [Self.bread])
            #expect(one.kind == "saved" && one.undo == nil)
            #expect(try HandLog.savedMeals(app).first?.foods == [Self.cheese])
            #expect(try HandLog.change(app, .remove, snack, [Self.bread]).kind == "nothing", "it's out already")
            let left = try #require(try HandLog.savedMeals(app).first)

            let last = try HandLog.change(app, .remove, snack, [Self.cheese])
            #expect(last.kind == "mealDeleted" && last.name == "Snack" && last.foods == 1)
            #expect(try HandLog.savedMeals(app).isEmpty && HandLog.page(app, snack) == nil)
            #expect(try HandLog.undo(app, last.undo).kind == "undone")
            #expect(try Self.same(HandLog.savedMeals(app).first, left))
        }

        @Test func aDeletedMealComesBackWhole() throws {
            let app = try HandLog.app(Self.foods, meals: [Self.sandwich])
            let deleted = try HandLog.change(app, .delete, Self.sandwich)
            #expect(deleted.kind == "mealDeleted" && deleted.name == "Sandwich" && deleted.foods == 3)
            #expect(try HandLog.stored(app) == Self.foods, "what was logged from it stays")
            #expect(try HandLog.change(app, .delete, Self.sandwich).kind == "nothing")
            let undone = try HandLog.undo(app, deleted.undo, at: HandLog.now - 60_000)
            #expect(undone.kind == "undone" && undone.name == "Sandwich")
            #expect(try Self.same(HandLog.savedMeals(app).first, Self.sandwich))
        }

        @Test func aMealThatsGoneIsTooLate() throws {
            let app = try HandLog.app(Self.foods, meals: [Self.sandwich])
            var amount = try #require(try HandLog.amount(app, Self.request(Self.turkey)))
            amount.state.text = "2"
            _ = try HandLog.change(app, .delete, Self.sandwich)
            let revision = app.revision
            for kind in MacroMealChangeKind.allCases where kind != .save && kind != .delete {
                let late = try HandLog.change(
                    app, kind, Self.sandwich, kind == .remove ? [Self.turkey] : Self.foods, name: "Lunch",
                    amount: Self.request(Self.turkey, amount.state))
                #expect(late.kind == "tooLate" && late.canRetry == false, "\(kind)")
            }
            #expect(app.revision == revision)
        }

        /// Changed by something else since the records were read: the change is made to that one, and isn't passed over for being older.
        @Test func theStoresOwnCopyIsChanged() throws {
            let app = try HandLog.app(meals: [Self.sandwich])
            _ = try HandLog.page(app, Self.sandwich)
            var theirs = Self.sandwich
            theirs.foods.removeLast()
            theirs.updatedAt = MacroAppTests.date(HandLog.now + 60_000)
            try app.database.save([theirs])
            #expect(try HandLog.change(app, .rename, Self.sandwich, name: "Lunch").kind == "saved")
            let meal = try #require(try HandLog.savedMeals(app).first)
            #expect(meal.name == "Lunch" && meal.foods == theirs.foods && meal.updatedAt > theirs.updatedAt)
        }

        /// Renamed by something else since the records were read: the update is of that one's foods, and leaves its name.
        @Test func anUpdateIsOfTheStoresOwnCopy() throws {
            let app = try HandLog.app(Self.foods, meals: [Self.sandwich])
            _ = try HandLog.page(app, Self.sandwich)
            var theirs = Self.sandwich
            theirs.name = "Lunch"
            theirs.foods.removeLast()
            theirs.updatedAt = MacroAppTests.date(HandLog.now + 60_000)
            try app.database.save([theirs])
            let updated = try HandLog.change(app, .update, Self.sandwich, Self.foods)
            #expect(updated.kind == "mealUpdated" && updated.name == "Lunch" && updated.foods == 3)
            let meal = try #require(try HandLog.savedMeals(app).first)
            #expect(meal.name == "Lunch" && meal.foods == Self.foods && meal.updatedAt > theirs.updatedAt)
        }

        /// It would have none left, and no meal has none.
        @Test func anUpdateFromFoodsThatAreGoneIsTooLate() throws {
            let app = try HandLog.app(Self.foods, meals: [Self.sandwich])
            _ = try HandLog.delete(app, Self.foods.map(\.id.uuidString))
            let late = try HandLog.change(app, .update, Self.sandwich, Self.foods)
            #expect(late.kind == "tooLate" && late.canRetry == false)
            #expect(try HandLog.savedMeals(app) == [Self.sandwich])
        }

        @Test func aChangeThatFailsChangesNothing() throws {
            let app = try HandLog.app(Self.foods, meals: [Self.sandwich])
            let action = UUID().uuidString
            HandLog.failNextSave(app)
            #expect(throws: MacroCoreError.self) { try HandLog.change(app, .rename, Self.sandwich, name: "Lunch", action: action) }
            #expect(try HandLog.savedMeals(app) == [Self.sandwich])
            #expect(try HandLog.change(app, .rename, Self.sandwich, name: "Lunch", action: action).kind == "saved")
        }

        // MARK: A food's amount in it

        private static func request(_ food: FoodEntry, _ state: MacroAmountState? = nil) -> MacroAmountRequest {
            MacroAmountRequest(entry: food.id.uuidString, meal: sandwich.id.uuidString, state: state)
        }

        /// Its sheet is a logged food's, without a time, and what it sets is for the meal alone.
        @Test func aFoodsAmountIsSetInTheMeal() throws {
            let app = try HandLog.app(Self.foods, meals: [Self.sandwich])
            let opened = try #require(try HandLog.amount(app, Self.request(Self.turkey)))
            #expect(opened.name == "Turkey, sliced" && opened.times == "1 serving" && opened.kcal == 120 && opened.timeMillis == nil)
            var twice = opened.state
            twice.text = "2"
            twice.typed = true
            twice.selected = false
            for _ in 0..<2 {
                // The second time after an answer that was lost: twice what it was when the sheet opened, still.
                let saved = try HandLog.change(app, .replace, Self.sandwich, amount: Self.request(Self.turkey, twice))
                #expect(saved.kind == "saved" && saved.undo == nil)
                let meal = try #require(try HandLog.savedMeals(app).first)
                #expect(meal.foods.map(\.id) == Self.foods.map(\.id) && meal.foods.map(\.nutrients.kcal) == [160, 240, 130])
            }
            #expect(try HandLog.stored(app) == Self.foods)
        }

        /// A saved meal's food keeps the id and the stamp it was logged with, and the iPhone sets its amount without another stamp. With a
        /// sheet open on each, each goes by its own.
        @Test func theSameFoodInTheLogHasItsOwnAmount() throws {
            var meal = Self.sandwich
            meal.foods[1].nutrients.kcal = 60
            let app = try HandLog.app(Self.foods, meals: [meal])
            func twice(_ request: MacroAmountRequest) throws -> MacroAmountRequest {
                var request = request
                var state = try #require(try HandLog.amount(app, request)).state
                state.text = "2"
                state.typed = true
                state.selected = false
                request.state = state
                return request
            }
            var logged = Self.request(Self.turkey)
            logged.meal = nil
            logged = try twice(logged)
            let inTheMeal = try twice(Self.request(Self.turkey))
            for _ in 0..<2 {
                #expect(try HandLog.save(app, MacroAmountSave(action: UUID().uuidString, request: logged)).kind == "saved")
                #expect(try HandLog.change(app, .replace, meal, amount: inTheMeal).kind == "saved")
            }
            #expect(try HandLog.stored(app, Self.turkey)?.nutrients.kcal == 240)
            #expect(try HandLog.savedMeals(app).first?.foods.map(\.nutrients.kcal) == [160, 120, 130])
        }

        /// Another of its foods taken out meanwhile is nothing to this one. This one changed by anything else is.
        @Test func onlyTheFoodItselfMakesItTooLate() throws {
            let app = try HandLog.app(meals: [Self.sandwich])
            let first = try #require(try HandLog.amount(app, Self.request(Self.turkey))).state
            let second = try #require(try HandLog.amount(app, Self.request(Self.turkey))).state
            _ = try HandLog.change(app, .remove, Self.sandwich, [Self.cheese])
            var half = first
            half.text = "0.5"
            #expect(
                try HandLog.change(app, .replace, Self.sandwich, amount: Self.request(Self.turkey, half), at: HandLog.now + 1_000).kind == "saved")
            #expect(try HandLog.savedMeals(app).first?.foods.map(\.nutrients.kcal) == [160, 60])
            // Another sheet's save is somebody else's, and its own isn't.
            let others = try HandLog.change(app, .replace, Self.sandwich, amount: Self.request(Self.turkey, second), at: HandLog.now + 1_000)
            #expect(others.kind == "tooLate")
            #expect(
                try HandLog.change(app, .replace, Self.sandwich, amount: Self.request(Self.turkey, half), at: HandLog.now + 1_000).kind == "saved")
            #expect(try HandLog.savedMeals(app).first?.foods.map(\.nutrients.kcal) == [160, 60])

            var theirs = try #require(try HandLog.savedMeals(app).first)
            theirs.foods[1].nutrients.kcal = 90
            theirs.foods[1].updatedAt = MacroAppTests.date(HandLog.now + 2_000)
            theirs.updatedAt = MacroAppTests.date(HandLog.now + 2_000)
            try app.put([theirs], HandLog.moment(HandLog.now + 2_000))
            let late = try HandLog.change(app, .replace, Self.sandwich, amount: Self.request(Self.turkey, half), at: HandLog.now + 3_000)
            #expect(late.kind == "tooLate")
            _ = try HandLog.change(app, .remove, Self.sandwich, [Self.turkey], at: HandLog.now + 4_000)
            #expect(try HandLog.amount(app, Self.request(Self.turkey)) == nil)
        }

        /// The iPhone sets an amount in a meal without another stamp for the food. The sheet has that amount from then on.
        @Test func anAmountSetElsewhereUnderTheSameStampIsNoticed() throws {
            let app = try HandLog.app(meals: [Self.sandwich])
            var half = try #require(try HandLog.amount(app, Self.request(Self.turkey))).state
            half.text = "0.5"
            half.typed = true
            half.selected = false
            var theirs = Self.sandwich
            theirs.foods[1].nutrients.kcal = 60
            theirs.updatedAt = MacroAppTests.date(HandLog.now + 1_000)
            try app.put([theirs], HandLog.moment(HandLog.now + 1_000))
            let late = try HandLog.change(app, .replace, Self.sandwich, amount: Self.request(Self.turkey, half), at: HandLog.now + 2_000)
            #expect(late.kind == "tooLate")
            #expect(try HandLog.savedMeals(app) == [theirs])
            let now = try #require(try HandLog.amount(app, Self.request(Self.turkey, half)))
            #expect(now.kcal == 60 && now.state.text == "1")
            half.copy = now.state.copy
            let saved = try HandLog.change(app, .replace, Self.sandwich, amount: Self.request(Self.turkey, half), at: HandLog.now + 3_000)
            #expect(saved.kind == "saved")
            #expect(try HandLog.savedMeals(app).first?.foods.map(\.nutrients.kcal) == [160, 30, 130])
        }

        /// So does a backup that comes in while the sheet is open: what was set on the amount from before isn't put over the one it brought.
        @Test func anAmountRestoredUnderTheSameStampIsNoticed() throws {
            let app = try HandLog.app(meals: [Self.sandwich])
            var half = try #require(try HandLog.amount(app, Self.request(Self.turkey))).state
            half.text = "0.5"
            half.typed = true
            half.selected = false
            var theirs = Self.sandwich
            theirs.foods[1].nutrients.kcal = 60
            theirs.updatedAt = MacroAppTests.date(HandLog.now + 1_000)
            try HandData.restore(app, from: HandLog.app(meals: [theirs]), at: HandLog.now + 2_000)
            let late = try HandLog.change(app, .replace, Self.sandwich, amount: Self.request(Self.turkey, half), at: HandLog.now + 3_000)
            #expect(late.kind == "tooLate")
            #expect(try HandLog.savedMeals(app) == [theirs])
        }

        @Test func anAmountIsSavedWhereItsFrom() throws {
            let app = try HandLog.app(Self.foods, meals: [Self.sandwich])
            let state = try #require(try HandLog.amount(app, Self.request(Self.turkey))).state
            let save = MacroAmountSave(action: UUID().uuidString, request: Self.request(Self.turkey, state))
            #expect(throws: MacroCoreError.self) { try HandLog.save(app, save) }
            var logged = Self.request(Self.turkey, state)
            logged.meal = nil
            #expect(throws: MacroCoreError.self) { try HandLog.change(app, .replace, Self.sandwich, amount: logged) }
            #expect(throws: MacroCoreError.self) { try HandLog.change(app, .replace, Self.sandwich) }
            var nothing = state
            nothing.text = ""
            let refused = try HandLog.change(app, .replace, Self.sandwich, amount: Self.request(Self.turkey, nothing))
            #expect(refused.kind == "notSaved" && refused.name == "Turkey, sliced")
            #expect(try HandLog.savedMeals(app) == [Self.sandwich] && HandLog.stored(app) == Self.foods)
        }

        // MARK: On the page

        /// The menu of a card on the Log tab offers to save its foods, or to update the meal they are.
        @Test func aCardSaysWhatItsFoodsAreToTheSavedMeals() throws {
            let eggs = HandLog.food("Eggs", 210, at: HandLog.at(8, daysAgo: 1))
            let app = try HandLog.app(Self.foods + [eggs], meals: [Self.sandwich])
            let cards = try HandLog.day(app, HandLog.yesterday).items.compactMap(\.meal)
            #expect(cards.map(\.save.state) == ["alone", "saved"] && cards.last?.save.meal == Self.sandwich.id.uuidString)
        }

        @Test func anUnknownChangeIsRefused() throws {
            let app = try HandLog.app(meals: [Self.sandwich])
            for (kind, meal) in [("eat", Self.sandwich.id.uuidString), ("rename", "Sandwich"), ("rename", nil)] {
                let change = BridgeJSON.string(MacroMealChange(action: UUID().uuidString, kind: kind, meal: meal, foods: [], name: "Lunch"))
                #expect(throws: MacroCoreError.self) { try app.changeMealJSON(requestJSON: change, nowMillis: HandLog.now, zoneID: HandLog.newYork) }
            }
            #expect(throws: MacroCoreError.self) { try HandLog.change(app, .remove, Self.sandwich, [Self.bread, Self.cheese]) }
        }
    }
}
