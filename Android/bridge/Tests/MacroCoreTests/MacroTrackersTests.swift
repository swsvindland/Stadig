import BridgeSupport
import FoodDatabase
import FoodLogging
import Foundation
import NutritionEngine
import SystemCore
import SystemRecords
import Testing

@testable import MacroCore
@testable import SQLiteStore

/// What's tracked beside the food, for the tests: somebody who has it all on, their stack, and the calls.
enum HandTrackers {
    typealias MacroAppTests = MacroCoreSuites.MacroAppTests

    static let today = MacroAppTests.monday

    static func supplement(
        _ name: String, _ doses: [Dose] = [], serving: Double = 1, unit: String = "capsule", _ ingredients: [(String, Double, String)] = [],
        paused: Bool = false
    ) -> Supplement {
        Supplement(
            facts: SupplementFacts(
                id: "custom:\(name)", name: name, servingCount: serving, unit: unit,
                ingredients: ingredients.map { SupplementIngredient(name: $0.0, amount: $0.1, unit: $0.2) }, source: .custom),
            doses: doses, paused: paused, updatedAt: MacroAppTests.date(HandLog.at(9, daysAgo: 20)))
    }

    /// Fish oil: two softgels each morning and one each evening.
    static let fishOil = supplement(
        "Fish oil", [Dose(time: .morning, count: 2), Dose(time: .evening, count: 1)], serving: 2, unit: "softgel", [("EPA", 650, "mg")])
    /// A gummy with calories in it.
    static let gummy = supplement(
        "Vitamin gummies", [Dose(time: .morning, count: 2)], serving: 2, unit: "gummy", [("Calories", 30, "kcal"), ("Vitamin C", 90, "mg")])

    /// Somebody set up 30 days ago in New York, in kilograms, with everything on unless `change` says otherwise.
    static func app(
        _ stack: [Supplement] = [], entries: [FoodEntry] = [], logs: [SupplementLog] = [], water: [WaterLog] = [], fasts: [Fast] = [],
        complete: [Int] = [], catalog: String = "", path: String? = nil, _ change: (inout MacroSettings) -> Void = { _ in }
    ) throws -> MacroApp {
        let app = try HandLog.app(entries, path: path, catalog: catalog)
        try app.database.save(stack)
        try app.database.save(logs)
        try app.database.save(water)
        try app.database.save(fasts)
        try app.database.save(
            complete.map { DayStatus(day: today.adding(days: -$0), state: .complete, updatedAt: MacroAppTests.date(HandLog.at(20, daysAgo: $0))) })
        try app.records(at: try HandLog.moment(HandLog.at(8, 59)))
        try HandSettings.put(app) {
            ($0.tracksDrinks, $0.tracksSupplements, $0.tracksMealTiming) = (true, true, true)
            change(&$0)
        }
        app.forgetRecords()
        return app
    }

    static func day(_ ago: Int) -> String { today.adding(days: -ago).iso }

    static func page(_ app: MacroApp, on day: String? = nil, at millis: Int64 = HandLog.now, zone: String = HandLog.newYork) throws -> MacroTrackers {
        let request = BridgeJSON.string(MacroTrackersRequest(day: day))
        return try HandLog.decode(app.trackersJSON(requestJSON: request, nowMillis: millis, zoneID: zone))
    }

    static func ids(_ supplement: Supplement, _ doses: Int...) -> [MacroDoseID] {
        (doses.isEmpty ? Array(supplement.doses.indices) : doses).map {
            MacroDoseID(supplement: supplement.id.uuidString, dose: supplement.doses[$0].id.uuidString)
        }
    }

    static func mark(
        _ app: MacroApp, _ doses: [MacroDoseID], _ state: String = "taken", time: String? = nil, on day: String = HandLog.today,
        action: String = UUID().uuidString, at millis: Int64 = HandLog.now, zone: String = HandLog.newYork
    ) throws -> MacroReceipt {
        let request = BridgeJSON.string(MacroDoseMark(action: action, day: day, state: state, doses: doses, time: time))
        return try HandLog.decode(app.markDosesJSON(requestJSON: request, nowMillis: millis, zoneID: zone))
    }

    static func extra(
        _ app: MacroApp, _ supplement: Supplement, on day: String = HandLog.today, action: String = UUID().uuidString,
        at millis: Int64 = HandLog.now
    ) throws -> MacroReceipt {
        let request = BridgeJSON.string(MacroExtraRequest(action: action, day: day, supplement: supplement.id.uuidString))
        return try HandLog.decode(app.takeExtraJSON(requestJSON: request, nowMillis: millis, zoneID: HandLog.newYork))
    }

    static func delete(_ app: MacroApp, _ ids: [String], action: String = UUID().uuidString) throws -> MacroReceipt {
        let request = BridgeJSON.string(MacroDosesRequest(action: action, ids: ids))
        return try HandLog.decode(app.deleteDosesJSON(requestJSON: request, nowMillis: HandLog.now, zoneID: HandLog.newYork))
    }

    static func water(
        _ app: MacroApp, _ ml: Double = 250, on day: String = HandLog.today, action: String = UUID().uuidString, at millis: Int64 = HandLog.now,
        zone: String = HandLog.newYork
    ) throws -> MacroReceipt {
        let request = BridgeJSON.string(MacroWaterRequest(action: action, day: day, ml: ml))
        return try HandLog.decode(app.addWaterJSON(requestJSON: request, nowMillis: millis, zoneID: zone))
    }

    static func drink(
        _ app: MacroApp, quick: String? = nil, usual: String? = nil, on day: String = HandLog.today, action: String = UUID().uuidString,
        at millis: Int64 = HandLog.now
    ) throws -> MacroReceipt {
        let request = BridgeJSON.string(MacroDrinkRequest(action: action, day: day, quick: quick, usual: usual))
        return try HandLog.decode(app.logDrinkJSON(requestJSON: request, nowMillis: millis, zoneID: HandLog.newYork))
    }

    static func logs(_ app: MacroApp) throws -> [SupplementLog] { MacroReading.supplementLogs(try app.database.all(SupplementLog.self)) }
    static func waters(_ app: MacroApp) throws -> [WaterLog] { MacroReading.water(try app.database.all(WaterLog.self)) }

    /// A glass drunk at a time.
    static func glass(_ ml: Double, at millis: Int64) -> WaterLog {
        let date = MacroAppTests.date(millis)
        return WaterLog(date: date, day: Day(date, timeZone: TimeZone(identifier: HandLog.newYork)!), ml: ml, updatedAt: date)
    }

    /// A drink of so many millilitres, with the caffeine it was logged with.
    static func drunk(_ name: String, _ ml: Double, caffeine: Double? = nil, kcal: Double = 2, at millis: Int64) -> FoodEntry {
        var drink = HandLog.food(name, kcal, at: millis)
        (drink.fluid, drink.grams) = (ml, ml)
        drink.micros = caffeine.map { ["caffeine": $0] }
        return drink
    }

    static func fast(from millis: Int64, hours: Double, end: Int64? = nil) -> Fast {
        Fast(start: MacroAppTests.date(millis), goalHours: hours, end: end.map(MacroAppTests.date), updatedAt: MacroAppTests.date(millis))
    }
}

extension MacroCoreSuites {
    /// The page's water, drinks and meal times, and the taps on them. The rules are NutritionEngine's and tested there, so these are about
    /// which records, which day and which zone they get, and what's written.
    @Suite("Macro's drinks and meal times")
    struct MacroTrackersTests {
        typealias Hand = HandTrackers

        // MARK: What's on

        @Test func offIsNil() throws {
            let eggs = HandLog.food("Eggs", 210, at: HandLog.at(8))
            func page(_ change: @escaping (inout MacroSettings) -> Void) throws -> MacroTrackers {
                try Hand.page(try Hand.app([Hand.fishOil], entries: [eggs], change))
            }
            let all = try page { _ in }
            #expect(all.drinks != nil && all.doses != nil && all.lastMeal != nil && all.asksAgainMillis != nil)
            #expect(all.today == HandLog.today && all.day == HandLog.today && !all.past)
            #expect(try page { $0.tracksDrinks = false }.drinks == nil && page { $0.tracksDrinks = nil }.drinks == nil, "off until it's turned on")
            #expect(try page { $0.tracksSupplements = false }.doses == nil)
            #expect(try page { $0.tracksSupplements = nil }.doses != nil, "somebody with a stack has it on until they say")
            let untimed = try page { $0.tracksMealTiming = false }
            #expect(untimed.lastMeal == nil && untimed.overnight == nil && untimed.drinks != nil)
            let none = try page { ($0.tracksDrinks, $0.tracksSupplements, $0.tracksMealTiming) = (false, false, nil) }
            #expect(none.drinks == nil && none.doses == nil && none.lastMeal == nil && none.asksAgainMillis == nil)
        }

        /// No stack, and never said: there are no supplements to show.
        @Test func withoutAStackThereAreNoDosesUntilTurnedOn() throws {
            #expect(try Hand.page(try Hand.app { $0.tracksSupplements = nil }).doses == nil)
            let on = try #require(try Hand.page(try Hand.app()).doses)
            #expect(
                on
                    == MacroDoses(
                        taken: 0, skipped: 0, open: 0, allMarked: false, count: 0, times: [], extras: [], openNames: [], names: [], canTake: []))
        }

        @Test func aDayAheadHasNothing() throws {
            let app = try Hand.app([Hand.fishOil], entries: [HandLog.food("Eggs", 210, at: HandLog.at(8))])
            let ahead = try Hand.page(app, on: Hand.day(-1))
            #expect(ahead.day == Hand.day(-1) && !ahead.past && ahead.asksAgainMillis == nil)
            #expect(ahead.drinks == nil && ahead.doses == nil && ahead.lastMeal == nil && ahead.overnight == nil)
            #expect(throws: MacroCoreError.self) { try Hand.page(app, on: "tomorrow") }
        }

        @Test func nobodySetUpHasNothing() throws {
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            let page = try Hand.page(app)
            #expect(page.drinks == nil && page.doses == nil && page.lastMeal == nil && page.asksAgainMillis == nil)
        }

        // MARK: Water

        @Test func theDaysWaterAndDrinks() throws {
            let app = try Hand.app(
                entries: [Hand.drunk("Orange juice", 330, kcal: 150, at: HandLog.at(8))],
                water: [Hand.glass(250, at: HandLog.at(7)), Hand.glass(500, at: HandLog.at(8)), Hand.glass(500, at: HandLog.at(8, daysAgo: 1))])
            let drinks = try #require(try Hand.page(app).drinks)
            #expect(drinks.total == MacroQuantity(value: 1.1, unit: "L") && drinks.target == MacroQuantity(value: 3, unit: "L"))
            #expect(drinks.fromDrinks == MacroQuantity(value: 330, unit: "ml") && drinks.fraction == 0.36)
            #expect(drinks.tileTotal == 1.08 && drinks.tileTarget == 3 && drinks.tileUnit == "L")
            #expect(
                drinks.glasses == [
                    MacroGlass(ml: 250, name: "Glass", volume: MacroQuantity(value: 250, unit: "ml")),
                    MacroGlass(ml: 500, name: "Bottle", volume: MacroQuantity(value: 500, unit: "ml")),
                ])
            // The day before has its own, without the advice and the tile's caffeine.
            let before = try #require(try Hand.page(app, on: HandLog.yesterday).drinks)
            #expect(before.total == MacroQuantity(value: 500, unit: "ml") && before.fromDrinks == nil && before.glasses == drinks.glasses)
            // Their own target, and past it the ruler is full.
            let little = try Hand.app(water: [Hand.glass(500, at: HandLog.at(7)), Hand.glass(1_000, at: HandLog.at(8))]) { $0.waterTarget = 1_000 }
            let over = try #require(try Hand.page(little).drinks)
            #expect(over.target == MacroQuantity(value: 1, unit: "L") && over.fraction == 1)
        }

        @Test func poundsDrinkInOunces() throws {
            let app = try Hand.app(water: [Hand.glass(236.6, at: HandLog.at(7))])
            var profile = try #require(try app.records(at: try HandLog.moment()).profile)
            profile.units.weight = .lb
            profile.updatedAt = MacroAppTests.date(HandLog.now)
            try app.put([ProfileRecord(profile)], try HandLog.moment())
            let drinks = try #require(try Hand.page(app).drinks)
            #expect(drinks.total == MacroQuantity(value: 8, unit: "fl oz") && drinks.target == MacroQuantity(value: 101, unit: "fl oz"))
            #expect(drinks.tileTotal == 8 && drinks.tileTarget == 101 && drinks.tileUnit == "fl oz")
            #expect(
                drinks.glasses == [
                    MacroGlass(ml: 236.6, size: MacroQuantity(value: 8, unit: "oz"), volume: MacroQuantity(value: 8, unit: "fl oz")),
                    MacroGlass(ml: 500, size: MacroQuantity(value: 16.9, unit: "oz"), volume: MacroQuantity(value: 17, unit: "fl oz")),
                ])
            #expect(try Hand.water(app, 500).tracker?.volume == MacroQuantity(value: 17, unit: "fl oz"))
        }

        /// Food logged for later is drunk from its time on, and the page asks again then.
        @Test func aDrinkForLaterIsntDrunkYet() throws {
            var shake = Hand.drunk("Milk shake", 400, kcal: 300, at: HandLog.at(9, 0) + 30_000)
            shake.updatedAt = MacroAppTests.date(HandLog.at(8))
            let app = try Hand.app(entries: [shake])
            let page = try Hand.page(app)
            #expect(page.drinks?.fromDrinks == nil && page.lastMeal?.kind == "none")
            #expect(page.asksAgainMillis == HandLog.at(9) + 30_000)
            let after = try Hand.page(app, at: HandLog.at(9, 1))
            #expect(after.drinks?.fromDrinks == MacroQuantity(value: 400, unit: "ml") && after.lastMeal?.kind == "since")
        }

        @Test func aGlassIsAddedNowAndTakenBack() throws {
            let app = try Hand.app()
            let action = UUID()
            let added = try Hand.water(app, action: action.uuidString)
            #expect(added.kind == "water" && added.tracker == MacroTrackerNews(volume: MacroQuantity(value: 250, unit: "ml")))
            #expect(added.foods == 0 && added.kcal == 0 && added.name == nil && added.undo != nil && added.canRetry == nil)
            let stored = try #require(try Hand.waters(app).first)
            #expect(stored.id == action && stored.ml == 250 && stored.day == Hand.today && stored.date == MacroAppTests.date(HandLog.now))
            #expect(stored.updatedAt == MacroAppTests.date(HandLog.now))
            // It shows before anything has settled, and an answer that was lost is given again.
            let page = try Hand.page(app)
            #expect(page.drinks?.total == MacroQuantity(value: 250, unit: "ml") && page.revision == added.status.revision)
            let again = try Hand.water(app, action: action.uuidString)
            #expect(again.repeated && again.undo == added.undo)
            #expect(try Hand.waters(app).count == 1)

            #expect(try HandLog.undo(app, added.undo).kind == "undone")
            #expect(try Hand.waters(app).isEmpty && Hand.page(app).drinks?.total == MacroQuantity(value: 0, unit: "ml"))
            #expect(try HandLog.undo(app, added.undo).kind == "nothing")
        }

        /// The app was ended before the answer came, and what was tapped is sent to the next one: a glass more would be one nobody drank.
        @Test func aGlassWhoseAnswerWasLostWithTheAppIsOne() throws {
            try MacroAppTests.withFolder { path in
                let action = UUID().uuidString
                let added = try Hand.water(try Hand.app(path: path), action: action)
                #expect(added.kind == "water")
                let next = try MacroApp(path: path, catalogPath: "", inMemory: false)
                #expect(try Hand.water(next, action: action, at: HandLog.now + 60_000).kind == "nothing")
                #expect(try Hand.waters(next).count == 1)
            }
        }

        @Test func waterOnAPastDayIsAtThisTime() throws {
            let app = try Hand.app()
            #expect(try Hand.water(app, 500, on: Hand.day(3), at: HandLog.at(21, 40)).kind == "water")
            let stored = try #require(try Hand.waters(app).first)
            #expect(stored.day == Hand.today.adding(days: -3) && stored.date == MacroAppTests.date(HandLog.at(21, 40, daysAgo: 3)))
            #expect(stored.updatedAt == MacroAppTests.date(HandLog.at(21, 40)))
            #expect(try Hand.page(app, on: Hand.day(3)).drinks?.total == MacroQuantity(value: 500, unit: "ml"))
            #expect(try Hand.page(app).drinks?.total == MacroQuantity(value: 0, unit: "ml"))
            // Drawn before midnight and tapped after it.
            _ = try Hand.water(app, on: HandLog.today, at: HandLog.at(24, 5))
            #expect(try Hand.waters(app).last?.day == Hand.today)
            #expect(throws: MacroCoreError.self) { try Hand.water(app, on: Hand.day(-1)) }
            #expect(try Hand.waters(app).count == 2)
        }

        @Test func onlyTheTwoSizes() throws {
            let app = try Hand.app()
            for ml in [0, -250, 251, 300, 5_000, 1e9] { #expect(throws: MacroCoreError.self, "\(ml)") { try Hand.water(app, ml) } }
            #expect(try Hand.waters(app).isEmpty)
            // The other unit's too: the page may be from before it was changed.
            for ml in [250, 500, 236.6] { #expect(try Hand.water(app, ml).kind == "water") }
        }

        @Test func waterThatCouldntBeSavedCanBeTriedAgain() throws {
            let app = try Hand.app()
            _ = try Hand.page(app)
            HandLog.failNextSave(app)
            let action = UUID().uuidString
            #expect(throws: MacroCoreError.self) { try Hand.water(app, action: action) }
            #expect(try Hand.water(app, action: action).kind == "water" && Hand.waters(app).count == 1)
            let last = try Hand.water(app)
            HandLog.failNextSave(app)
            #expect(throws: MacroCoreError.self) { try HandLog.undo(app, last.undo) }
            #expect(try HandLog.undo(app, last.undo).kind == "undone" && Hand.waters(app).count == 1)
        }

        // MARK: Drinks

        @Test func theStandardDrinksAreFromTheCatalog() throws {
            let app = try Hand.app(catalog: HandLog.usda)
            let quick = try #require(try Hand.page(app).drinks).quick
            #expect(quick.map(\.kind) == ["coffee", "espresso", "tea", "green-tea"])
            #expect(quick.map(\.name) == ["Coffee", "Espresso", "Tea", "Green tea"])
            let tea = try Hand.drink(app, quick: quick[2].id, on: HandLog.yesterday, at: HandLog.at(16, 20))
            #expect(tea.kind == "logged" && tea.name == "Tea")
            let stored = try #require(try HandLog.stored(app).first)
            #expect(stored.source == .drink && stored.foodID == "usda:173227" && stored.day == Hand.today.adding(days: -1))
            #expect(stored.date == MacroAppTests.date(HandLog.at(16, 20, daysAgo: 1)) && stored.updatedAt == MacroAppTests.date(HandLog.at(16, 20)))
            #expect(try Hand.page(app, on: HandLog.yesterday).drinks?.fromDrinks != nil)
        }

        /// It's the day's before anything has settled, and it ends no fast.
        @Test func aCoffeeSaysItsCaffeine() throws {
            let app = try Hand.app(fasts: [Hand.fast(from: HandLog.at(20, daysAgo: 1), hours: 16)], catalog: HandLog.usda)
            let coffee = try #require(try Hand.page(app).drinks?.quick.first)
            let action = UUID().uuidString
            let logged = try Hand.drink(app, quick: coffee.id, action: action)
            let caffeine = try #require(logged.caffeine)
            #expect(logged.kind == "logged" && logged.name == "Coffee" && (85...105).contains(caffeine) && logged.undo != nil)
            let page = try Hand.page(app)
            #expect(page.drinks?.caffeine?.total == caffeine && page.drinks?.caffeine?.lastMillis == HandLog.now)
            #expect(page.drinks?.fromDrinks == MacroQuantity(value: 237, unit: "ml"))
            #expect(page.lastMeal?.kind == "fasting")
            #expect(try Hand.drink(app, quick: coffee.id, action: action).repeated && HandLog.stored(app).count == 1)
            #expect(try HandLog.undo(app, logged.undo).kind == "undone")
            #expect(try Hand.page(app).drinks?.caffeine?.total == 0)
        }

        @Test func withoutTheCatalogThereAreNoQuickDrinks() throws {
            let app = try Hand.app(entries: [Hand.drunk("Cold brew", 330, caffeine: 200, at: HandLog.at(8, daysAgo: 1))])
            let drinks = try #require(try Hand.page(app).drinks)
            #expect(drinks.quick.isEmpty && drinks.usual.map(\.name) == ["Cold brew"])
            #expect(try Hand.drink(app, quick: "coffee").kind == "tooLate")
            #expect(try HandLog.stored(app).count == 1)
        }

        @Test func theirOwnDrinksMostLoggedFirst() throws {
            let app = try Hand.app(
                entries: [
                    Hand.drunk("Cola, diet", 355, caffeine: 46, at: HandLog.at(12, daysAgo: 1)), HandLog.food("Eggs", 210, at: HandLog.at(7)),
                    Hand.drunk("Cold brew, can", 330, caffeine: 200, at: HandLog.at(8, daysAgo: 2)),
                    Hand.drunk("Cold brew, can", 330, caffeine: 200, at: HandLog.at(8, daysAgo: 3)),
                    Hand.drunk("Kombucha", 330, at: HandLog.at(8, daysAgo: 70)),
                ])
            let usual = try #require(try Hand.page(app).drinks).usual
            #expect(usual.map(\.name) == ["Cold brew, can", "Cola, diet"] && usual.map(\.amount) == ["1 serving", "1 serving"])
            let logged = try Hand.drink(app, usual: usual[0].id)
            #expect(logged.kind == "logged" && logged.caffeine == 200)
            let stored = try #require(try HandLog.stored(app).last)
            #expect(stored.source == .drink && stored.date == MacroAppTests.date(HandLog.now) && stored.fluid == 330)
            #expect(try Hand.page(app, on: HandLog.yesterday).drinks?.usual.count == 2, "a past day's page has them too")
        }

        @Test func aDrinkIsOneOrTheOther() throws {
            let app = try Hand.app(catalog: HandLog.usda)
            _ = try Hand.page(app)
            #expect(throws: MacroCoreError.self) { try Hand.drink(app) }
            #expect(throws: MacroCoreError.self) { try Hand.drink(app, quick: "coffee", usual: "coffee") }
            #expect(throws: MacroCoreError.self) { try Hand.drink(app, quick: "coffee", on: Hand.day(-1)) }
            #expect(try Hand.drink(app, usual: "never offered").kind == "tooLate")
        }

        /// Nobody has read what a tap would log now: the food's numbers aren't the ones they were, or the drink was somebody else's.
        @Test func aDrinkFromBeforeIsTooLate() throws {
            for what in ["a correction", "a restore", "an erase"] {
                let app = try Hand.app(
                    entries: [Hand.drunk("Cold brew", 330, caffeine: 200, at: HandLog.at(8, daysAgo: 1))], catalog: HandLog.usda)
                let before = try #require(try Hand.page(app).drinks)
                let coffee = "usda:171890"
                switch what {
                case "a correction":
                    var food = try #require(app.catalog.food(id: coffee))
                    food.nutrients.kcal = 30
                    try app.put([FoodCorrection(food: food, updatedAt: MacroAppTests.date(HandLog.now))], try HandLog.moment())
                case "a restore": try HandData.restore(app, from: try Hand.app())
                default: _ = try HandData.erase(app)
                }
                #expect(try Hand.drink(app, quick: before.quick[0].id).kind == "tooLate", "\(what)")
                #expect(try Hand.drink(app, usual: before.usual[0].id).kind == "tooLate", "\(what)")
                guard what != "an erase" else { continue }
                let now = try #require(try Hand.page(app).drinks)
                #expect(now.quick.map(\.kind) == before.quick.map(\.kind) && Set(now.quick.map(\.id)).isDisjoint(with: before.quick.map(\.id)))
                let logged = try Hand.drink(app, quick: now.quick[0].id)
                let kcal = try #require(try HandLog.stored(app).last).nutrients.kcal
                #expect(logged.kind == "logged" && (what == "a correction") == (kcal > 50), "\(what)")
            }
        }

        // MARK: Meal times

        @Test func sinceTheLastMeal() throws {
            let lunch = HandLog.food("Soup", 410, at: HandLog.at(12, 30, daysAgo: 1))
            let snack = HandLog.food("Apple", 95, at: HandLog.at(16, daysAgo: 1))
            let app = try Hand.app(entries: [lunch, snack])
            let meal = try #require(try Hand.page(app).lastMeal)
            #expect(meal == MacroLastMeal(kind: "since", lasted: MacroDuration(hours: 17), goalReached: false, meal: "snack", isNamed: false))
            try app.delete(FoodEntry.self, ids: [snack.id], try HandLog.moment())
            let named = try #require(try Hand.page(app).lastMeal)
            #expect(named.meal == "lunch" && named.isNamed && named.lasted == MacroDuration(hours: 20, minutes: 30))
            // Coffee isn't a meal.
            try app.put([Hand.drunk("Coffee", 240, caffeine: 95, at: HandLog.at(8))], try HandLog.moment())
            #expect(try Hand.page(app).lastMeal == named)
            #expect(try Hand.page(app, on: HandLog.yesterday).lastMeal == nil, "it's the clock now")
            // A week later it still says so, and the day after nobody's counting.
            #expect(try Hand.page(app, at: HandLog.at(9, daysAgo: -6)).lastMeal?.kind == "since")
            #expect(try Hand.page(app, at: HandLog.at(9, daysAgo: -7)).lastMeal == MacroLastMeal(kind: "none", goalReached: false, isNamed: false))
        }

        /// The name goes by the clock of the call: 23:00 in New York is noon in Tokyo.
        @Test func aMealsNameIsByTheCallsClock() throws {
            let app = try Hand.app(entries: [HandLog.food("Noodles", 500, at: HandLog.at(23, daysAgo: 1))])
            #expect(try Hand.page(app).lastMeal?.meal == "snack")
            #expect(try Hand.page(app, zone: "Asia/Tokyo").lastMeal?.meal == "lunch")
        }

        @Test func theFastThatRuns() throws {
            let dinner = HandLog.food("Pasta", 700, at: HandLog.at(19, daysAgo: 1))
            let app = try Hand.app(entries: [dinner], fasts: [Hand.fast(from: HandLog.at(20, daysAgo: 1), hours: 16)])
            let running = try #require(try Hand.page(app).lastMeal)
            #expect(running.kind == "fasting" && running.lasted == MacroDuration(hours: 13) && running.fraction == 13 / 16.0)
            #expect(running.goal == MacroGoal(hours: 16) && !running.goalReached && running.meal == nil)
            let reached = try #require(try Hand.page(app, at: HandLog.at(12, 30)).lastMeal)
            #expect(reached.goalReached && reached.fraction == 1 && reached.lasted == MacroDuration(hours: 16, minutes: 30))
            // Twelve hours past its goal nobody is thought to be fasting still.
            #expect(try Hand.page(app, at: HandLog.at(24)).lastMeal?.kind == "fasting")
            #expect(try Hand.page(app, at: HandLog.at(24, 1)).lastMeal?.kind == "since")
            // A meal ends it at once.
            let breakfast = HandLog.food("Eggs", 210, at: HandLog.at(9))
            try app.put([breakfast], try HandLog.moment())
            #expect(try Hand.page(app).lastMeal?.meal == "breakfast")
            try app.delete(FoodEntry.self, ids: [breakfast.id], try HandLog.moment())
            #expect(try Hand.page(app).lastMeal == running)
        }

        @Test func aLongGoalIsInDays() throws {
            for (hours, goal) in [(36.0, MacroGoal(hours: 36)), (48, MacroGoal(hours: 48, days: 2)), (72, MacroGoal(hours: 72, days: 3))] {
                let app = try Hand.app(fasts: [Hand.fast(from: HandLog.at(8, daysAgo: 1), hours: hours)])
                #expect(try Hand.page(app).lastMeal?.goal == goal, "\(hours)")
            }
        }

        @Test func theNightsFast() throws {
            func meal(_ name: String, _ hour: Int, _ minute: Int = 0, daysAgo: Int) -> FoodEntry {
                HandLog.food(name, 500, at: HandLog.at(hour, minute, daysAgo: daysAgo))
            }
            let entries = [
                meal("Dinner", 21, 10, daysAgo: 1), meal("Lunch", 12, daysAgo: 1), meal("Late", 24, 30, daysAgo: 3), meal("Lunch", 13, daysAgo: 2),
                meal("Lunch", 13, daysAgo: 3), meal("Eggs", 8, 40, daysAgo: 0),
            ]
            let app = try Hand.app(entries: entries, complete: [1, 2, 3])
            #expect(
                try Hand.page(app).overnight
                    == MacroOvernight(
                        lasted: MacroDuration(hours: 11, minutes: 30), from: MacroMoment(millis: HandLog.at(21, 10, daysAgo: 1), onToday: false),
                        toMillis: HandLog.at(8, 40)))
            // A meal past midnight is the evening before's, and on the day it's said on.
            #expect(
                try Hand.page(app, on: Hand.day(2)).overnight
                    == MacroOvernight(
                        lasted: MacroDuration(hours: 12, minutes: 30), from: MacroMoment(millis: HandLog.at(0, 30, daysAgo: 2), onToday: true),
                        toMillis: HandLog.at(13, daysAgo: 2)))
            // A day that was a fast until that meal has all of it.
            let fasted = try Hand.app(entries: [meal("Dinner", 19, daysAgo: 3), meal("Late", 24, 30, daysAgo: 2)], complete: [1, 3])
            let aFast = DayStatus(day: Hand.today.adding(days: -2), state: .fasting, updatedAt: MacroAppTests.date(HandLog.at(20, daysAgo: 2)))
            try fasted.database.save([aFast])
            fasted.forgetRecords()
            #expect(try Hand.page(fasted, on: Hand.day(2)).overnight?.lasted == MacroDuration(hours: 29))
            // A day that isn't logged in full could have had a snack in it.
            let unsure = try Hand.app(entries: entries, complete: [2, 3])
            #expect(try Hand.page(unsure).overnight == nil && Hand.page(unsure, on: HandLog.yesterday).overnight == nil)
            #expect(try Hand.page(unsure, on: Hand.day(2)).overnight != nil)
        }

        // MARK: Asking again

        @Test func whenToAskAgain() throws {
            /// How long after `millis` the page asks again.
            func after(
                _ millis: Int64, entries: [FoodEntry] = [], fasts: [Fast] = [], zone: String = HandLog.newYork,
                _ change: (inout MacroSettings) -> Void
            )
                throws -> Int64?
            {
                let app = try Hand.app([Hand.fishOil], entries: entries, fasts: fasts, change)
                return try Hand.page(app, at: millis, zone: zone).asksAgainMillis.map { $0 - millis }
            }
            let minute: Int64 = 60_000
            let drinks: (inout MacroSettings) -> Void = { ($0.tracksSupplements, $0.tracksMealTiming) = (false, false) }
            let doses: (inout MacroSettings) -> Void = { ($0.tracksDrinks, $0.tracksMealTiming) = (false, false) }
            let meals: (inout MacroSettings) -> Void = { ($0.tracksDrinks, $0.tracksSupplements) = (false, false) }
            // Midnight.
            #expect(try after(HandLog.at(9), drinks) == 15 * HandLog.hour)
            #expect(try after(HandLog.at(23, 59), drinks) == minute && after(HandLog.at(24) - 300, drinks) == 1_000, "never under a second")
            #expect(try after(HandLog.at(24), drinks) == 24 * HandLog.hour)
            // From morning to midday, and then nothing more once it's bedtime.
            #expect(try after(HandLog.at(9), doses) == 76 * minute && after(HandLog.at(23), doses) == HandLog.hour)
            // The next whole minute since the meal, and past a day the next hour.
            let eggs = HandLog.food("Eggs", 210, at: HandLog.at(8, 30))
            #expect(try after(HandLog.at(9) + 20_000, entries: [eggs], meals) == 40_000)
            #expect(try after(HandLog.at(9, 20, daysAgo: -1), entries: [eggs], meals) == 10 * minute)
            #expect(try after(HandLog.at(9), meals) == 15 * HandLog.hour, "nothing eaten: midnight")
            // A fast's minutes, its goal, and when it's taken to have been forgotten.
            let fast = Hand.fast(from: HandLog.at(20, daysAgo: 1) + 15_000, hours: 16)
            #expect(try after(HandLog.at(9), fasts: [fast], meals) == 15_000)
            let odd = Hand.fast(from: HandLog.at(9, daysAgo: 2), hours: 48.25)
            #expect(try after(HandLog.at(9, 5), fasts: [odd], meals) == 10 * minute, "the goal, before the hour")
            #expect(try after(HandLog.at(21, 5), fasts: [odd], meals) == 10 * minute + 1, "just past when it's forgotten")
            // Asked at that very moment it still runs, and it isn't left on the page for the hour until its next.
            #expect(try after(HandLog.at(21, 15), fasts: [odd], meals) == 1_000)
            let gone = try Hand.app(fasts: [odd], meals)
            #expect(try Hand.page(gone, at: HandLog.at(21, 15)).lastMeal?.kind == "fasting")
            #expect(try Hand.page(gone, at: HandLog.at(21, 15) + 1_000).lastMeal?.kind == "none")
            // One that was ended by a clock that has been set back since is over at its end.
            var ended = odd
            ended.end = MacroAppTests.date(HandLog.at(9, 12))
            #expect(try after(HandLog.at(9, 5), fasts: [ended], meals) == 7 * minute)
        }

        /// New York's clocks went back on 1 November 2026 and forward on 8 March: a day of 25 hours, and one of 23.
        @Test func askingAgainOverAChangeOfTheClocks() throws {
            let app = try Hand.app([Hand.fishOil]) { $0.tracksMealTiming = false }
            for (day, hours) in [
                (Day(year: 2027, month: 3, day: 14), 23), (Day(year: 2027, month: 11, day: 7), 25), (Day(year: 2027, month: 6, day: 1), 24),
            ] {
                let calendar = try HandLog.moment().calendar
                let midnight = day.date(calendar: calendar).wholeMilliseconds
                let page = try Hand.page(app, at: day.at(hour: 23, minute: 0, calendar: calendar).wholeMilliseconds)
                #expect(page.day == day.iso && page.asksAgainMillis == midnight + Int64(hours) * HandLog.hour, "\(day.iso)")
                // A quarter past ten by the clock is when midday is nearer.
                let morning = try Hand.page(app, at: midnight + HandLog.hour / 2)
                #expect(morning.asksAgainMillis == day.at(hour: 10, minute: 16, calendar: calendar).wholeMilliseconds, "\(day.iso)")
            }
        }

        @Test func aPastDayHasNoAdvice() throws {
            let coffees = (0..<6).map { Hand.drunk("Coffee", 240, caffeine: 95, at: HandLog.at(8 + $0, daysAgo: 1)) }
            let app = try Hand.app(entries: coffees)
            let page = try Hand.page(app, on: HandLog.yesterday)
            #expect(page.past && page.asksAgainMillis == nil)
            let drinks = try #require(page.drinks)
            #expect(drinks.caffeineTaken == 570 && drinks.caffeine == nil && drinks.advice == nil)
            #expect(try Hand.page(app, on: Hand.day(2)).drinks?.caffeineTaken == nil, "none isn't 0 mg")
        }

        /// A tap waits for no analysis and for no reading, and neither does the page after it.
        @Test func aTapAndThePageReadNothingAgain() throws {
            let app = try Hand.app([Hand.fishOil], entries: [Hand.drunk("Cold brew", 330, caffeine: 200, at: HandLog.at(8, daysAgo: 1))])
            let first = try Hand.page(app)
            app.beforeRead = { .storage("read again") }
            _ = try Hand.water(app)
            _ = try Hand.mark(app, Hand.ids(Hand.fishOil, 0))
            _ = try Hand.extra(app, Hand.fishOil)
            _ = try Hand.drink(app, usual: try #require(first.drinks).usual[0].id)
            let page = try Hand.page(app)
            #expect(page.analysis == first.analysis && page.revision == first.revision + 4)
            #expect(page.doses?.taken == 1 && page.doses?.extras.count == 1 && page.drinks?.caffeine?.total == 200)
            #expect(try HandLog.settle(app).analysis == first.analysis + 1)
        }
    }
}
