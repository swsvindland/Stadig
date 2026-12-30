import BridgeSupport
import Foundation
import NutritionEngine
import SystemCore
import SystemRecords
import Testing

@testable import MacroCore
@testable import SQLiteStore

/// A person's log made by hand, and the calls the Log tab makes of it.
enum HandLog {
    /// Monday, December 14, 2026 at 09:00 in New York.
    static let now = MacroAppTests.now
    static let newYork = MacroAppTests.newYork
    static let hour: Int64 = 3_600_000
    static let today = "2026-12-14"
    static let yesterday = "2026-12-13"

    typealias MacroAppTests = MacroCoreSuites.MacroAppTests

    /// A time on the clock in New York, `daysAgo` days before that Monday.
    static func at(_ hour: Int, _ minute: Int = 0, daysAgo: Int = 0) -> Int64 {
        now + (Int64(hour) - 9) * Self.hour + Int64(minute) * 60_000 - Int64(daysAgo) * MacroAppTests.day
    }

    static func moment(_ millis: Int64 = now, zone: String = newYork) throws -> MacroApp.Moment {
        try MacroApp.Moment(nowMillis: millis, zoneID: zone)
    }

    /// A food logged when it was eaten; its protein, carbs and fat are 4, 8 and 3 in every 100 kcal of it.
    static func food(
        _ name: String, _ kcal: Double, at millis: Int64, id: UUID = UUID(), logged: Int64? = nil, foodID: String? = nil
    ) -> FoodEntry {
        let date = MacroAppTests.date(millis)
        return FoodEntry(
            id: id, date: date, day: Day(date, timeZone: TimeZone(identifier: newYork)!), name: name, foodID: foodID ?? "test:\(name)",
            amountLabel: "1 serving", nutrients: Nutrients(kcal: kcal, protein: kcal * 0.04, carbs: kcal * 0.08, fat: kcal * 0.03),
            source: .search, updatedAt: MacroAppTests.date(logged ?? millis))
    }

    /// A handle over a store with a person in it who has set up, and this food and these meals. It hasn't read the store yet.
    static func app(_ entries: [FoodEntry] = [], meals: [SavedMeal] = [], path: String? = nil, catalog: String = "") throws -> MacroApp {
        let app = try MacroApp(path: path ?? "", catalogPath: catalog, inMemory: path == nil)
        try MacroAppTests.finish(app, MacroAppTests.answers, at(9, daysAgo: 30))
        try app.database.save(entries)
        try app.database.save(meals)
        app.forgetRecords()
        return app
    }

    /// A long meal of 62 foods at a minute to midnight in `zone`, from two to six days before today there, and that minute today. A second
    /// apart they run over into the next day, by more than `LogAgain.settled` closes up.
    static func longLateMeals(zone: String) throws -> (foods: [FoodEntry], late: MacroApp.Moment) {
        let moment = try moment(zone: zone)
        func late(on day: Day) -> Date { day.at(hour: 23, minute: 59, calendar: moment.calendar) }
        let foods = (2...6).flatMap { ago in
            let day = moment.today.adding(days: -ago)
            return (1...62).map { place in
                var food = food("Food \(place)", 10, at: late(on: day).wholeMilliseconds)
                food.day = day
                return food
            }
        }
        return (foods, try self.moment(late(on: moment.today).wholeMilliseconds, zone: zone))
    }

    // MARK: The calls

    static func day(_ app: MacroApp, _ day: String? = nil, visit: Int = 1, at millis: Int64 = now, zone: String = newYork) throws -> MacroLogDay {
        let request = BridgeJSON.string(MacroLogRequest(day: day, visit: visit))
        return try decode(app.logDayJSON(requestJSON: request, nowMillis: millis, zoneID: zone))
    }

    static func again(
        _ app: MacroApp, _ kind: String, _ ids: [String] = [], on day: String? = nil, to: Int64? = nil, visit: Int = 1,
        action: String = UUID().uuidString, at millis: Int64 = now, zone: String = newYork
    ) throws -> MacroReceipt {
        let request = BridgeJSON.string(MacroAgainRequest(action: action, day: day, visit: visit, kind: kind, ids: ids, toMillis: to))
        return try decode(app.logAgainJSON(requestJSON: request, nowMillis: millis, zoneID: zone))
    }

    static func delete(
        _ app: MacroApp, _ ids: [String], action: String = UUID().uuidString, at millis: Int64 = now, zone: String = newYork
    ) throws -> MacroReceipt {
        let request = BridgeJSON.string(MacroFoodsRequest(action: action, ids: ids))
        return try decode(app.deleteFoodsJSON(requestJSON: request, nowMillis: millis, zoneID: zone))
    }

    static func undo(_ app: MacroApp, _ token: Int?, at millis: Int64 = now, zone: String = newYork) throws -> MacroReceipt {
        try decode(app.undoJSON(token: Int32(try #require(token)), nowMillis: millis, zoneID: zone))
    }

    /// The usual meals the page of a day, yesterday's if not said, offers when it's asked for now.
    static func offered(_ app: MacroApp, on day: String = yesterday, at millis: Int64 = now) throws -> [MacroUsualMeal] {
        try self.day(app, day, at: millis).items.flatMap(\.usual)
    }

    /// Has the next write fail, as on a full disk.
    static func failNextSave(_ app: MacroApp) { app.database.nextCommitFailure = .database(code: 13, message: "disk full") }

    static func settle(_ app: MacroApp, at millis: Int64 = now, zone: String = newYork) throws -> MacroAppStatus {
        try decode(app.settleJSON(nowMillis: millis, zoneID: zone))
    }

    static func decode<Value: Decodable>(_ json: String) throws -> Value { try JSONDecoder().decode(Value.self, from: Data(json.utf8)) }

    /// The store's food in date order.
    static func stored(_ app: MacroApp) throws -> [FoodEntry] { MacroReading.entries(try app.database.all(FoodEntry.self)) }
}

extension MacroApp {
    /// Saves a test's records, all of which the store has to take.
    func put<Record: StoredRecord>(_ records: [Record], _ moment: Moment) throws {
        let outcomes = try save(records, moment)
        #expect(outcomes.count == records.count && outcomes.values.allSatisfy { $0 == .written })
    }
}

extension MacroDayItem {
    var foods: [String] { meal?.foods.map(\.name) ?? [] }
}

extension MacroCoreSuites {
    /// The Log tab's day, and logging food again. The rules are NutritionEngine's and tested there, so these are about which
    /// records, which day and which zone they get, and what's written.
    @Suite("Macro's log")
    struct MacroLogTests {
        // MARK: The day

        @Test func aDayIsItsMealsTheHourItIsAndTheOpenHours() throws {
            let eggs = HandLog.food("Eggs", 210, at: HandLog.at(7, 30))
            let toast = HandLog.food("Bread, whole-wheat, toasted", 160, at: HandLog.at(7, 31))
            let app = try HandLog.app([eggs, toast])
            let day = try HandLog.day(app)
            #expect(day.day == HandLog.today && day.today == HandLog.today && !day.past)
            try #require(day.items.map(\.kind) == ["hours", "meal", "hours", "now", "hours"])

            let card = try #require(day.items[1].meal)
            #expect(day.items[1].id == "meal-\(eggs.id)")
            #expect(card.title == "Breakfast" && card.startMillis == HandLog.at(7, 30) && !card.later)
            #expect(card.kcal == 370 && card.protein == 15 && card.carbs == 30 && card.fat == 11)
            try #require(card.foods.map(\.id) == [eggs.id.uuidString, toast.id.uuidString])
            let row = card.foods[1]
            #expect(row.name == FoodLabel.short(toast.name) && row.fullName == toast.name && row.caption == "1 serving")
            #expect(row.marker == FoodMarker.of(toast.name) && row.kcal == 160 && !row.estimate && !row.later)
            #expect(row.leadMacro == "carbs" && row.leadGrams == 13 && row.timeMillis == HandLog.at(7, 31))
            // An hour and a half on it's another meal, so the card's + is a minute after its last food.
            #expect(day.items[1].timeMillis == HandLog.at(7, 32))

            // The Now row logs now; the open hours at their starts.
            #expect(day.items[3].timeMillis == HandLog.now)
            let ahead = try #require(day.items[4].hours)
            #expect(day.items[4].timeMillis == HandLog.at(10))
            #expect(ahead.offered == [10, 11, 12].map { HandLog.at($0) } && ahead.earlier.isEmpty)
            #expect(ahead.shown == (10...20).map { HandLog.at($0) } && ahead.later == (21...23).map { HandLog.at($0) })
            #expect(ahead.more, "beside the three offered")
            let before = try #require(day.items[0].hours)
            #expect(before.earlier == (0...6).map { HandLog.at($0) } && before.shown.isEmpty && before.offered.isEmpty)
        }

        @Test func aMealJustEatenIsAddedToNow() throws {
            let app = try HandLog.app([HandLog.food("Eggs", 210, at: HandLog.at(8, 40))])
            let day = try HandLog.day(app)
            let meal = try #require(day.items.first { $0.kind == "meal" })
            #expect(meal.timeMillis == HandLog.now)
        }

        /// Half eaten, a meal isn't one for later; the food that is says so itself.
        @Test func aMealUnderWayIsntForLater() throws {
            let app = try HandLog.app([
                HandLog.food("Eggs", 210, at: HandLog.at(8, 50)), HandLog.food("Toast", 160, at: HandLog.at(9, 10), logged: HandLog.at(8, 50)),
            ])
            let card = try #require(try HandLog.day(app).items.compactMap(\.meal).first)
            #expect(card.foods.map(\.name) == ["Eggs", "Toast"] && card.foods.map(\.later) == [false, true] && !card.later)
        }

        @Test func aSavedMealGivesItsCardItsName() throws {
            let foods = [HandLog.food("Eggs", 210, at: HandLog.at(7)), HandLog.food("Toast", 160, at: HandLog.at(7, 1))]
            let app = try HandLog.app(foods, meals: [SavedMeal(name: "The usual", from: foods, updatedAt: foods[0].date)])
            #expect(try HandLog.day(app).items.compactMap(\.meal?.title) == ["The usual"])
        }

        @Test func aFoodForLaterIsInItsDayAndNotEatenYet() throws {
            let app = try HandLog.app([
                HandLog.food("Eggs", 210, at: HandLog.at(8)),
                HandLog.food("Salmon and rice", 650, at: HandLog.at(19), logged: HandLog.at(8)),
                HandLog.food("Chicken salad", 480, at: HandLog.at(12, 30, daysAgo: -1), logged: HandLog.at(8)),
            ])
            let day = try HandLog.day(app)
            #expect(day.summary.kcal == 860 && day.summary.reading == "logged" && day.summary.planned == 650)
            let dinner = try #require(day.items.last { $0.kind == "meal" }?.meal)
            #expect(dinner.title == "Dinner" && dinner.later && dinner.foods.allSatisfy(\.later))
            #expect(try #require(day.items.first { $0.kind == "meal" }?.meal).later == false)
            // Food tomorrow is enough for its mark on the strip.
            #expect(day.week.map(\.day) == (9...15).map { "2026-12-\($0 < 10 ? "0" : "")\($0)" })
            #expect(day.week.map(\.logged) == [false, false, false, false, false, true, true])

            // At seven it's eaten, with nothing written since.
            let evening = try HandLog.day(app, at: HandLog.at(19))
            #expect(evening.summary.kcal == 860 && evening.summary.reading == "eaten" && evening.summary.planned == nil)
            #expect(evening.items.compactMap(\.meal).allSatisfy { !$0.later && $0.foods.allSatisfy { !$0.later } })

            // Tomorrow's is planned, whenever today is asked from.
            let tomorrow = try HandLog.day(app, "2026-12-15")
            #expect(tomorrow.summary.kcal == 480 && tomorrow.summary.reading == "planned" && tomorrow.summary.planned == nil)
        }

        /// Breakfast and lunch every day of the week before, with yesterday's left out.
        static func usualWeek(skipping skipped: ClosedRange<Int> = 1...1) -> [FoodEntry] {
            (1...7).filter { !skipped.contains($0) }.flatMap { ago in
                [
                    HandLog.food("Oatmeal", 320, at: HandLog.at(8, daysAgo: ago)),
                    HandLog.food("Chicken, broilers or fryers, breast, meat only", 280, at: HandLog.at(12, 30, daysAgo: ago)),
                    HandLog.food("Rice, white", 270, at: HandLog.at(12, 31, daysAgo: ago)),
                ]
            }
        }

        @Test func yesterdaysUsualMealsAreHeldInTheirHours() throws {
            let app = try HandLog.app(Self.usualWeek())
            let day = try HandLog.day(app, HandLog.yesterday)
            try #require(day.items.map(\.kind) == ["hours", "held", "hours", "held", "hours"])
            #expect(day.items[1].timeMillis == HandLog.at(8, daysAgo: 1) && day.items[3].timeMillis == HandLog.at(12, daysAgo: 1))
            let ids = day.items.flatMap(\.usual).map(\.id)
            try #require(Set(ids).count == 2)
            let oatmeal = MacroUsualMeal(
                id: ids[0], title: "Breakfast", timeMillis: HandLog.at(8, daysAgo: 1), sameAs: MacroRelativeDay(day: "2026-12-12", said: "date"),
                kcal: 320,
                name: "Oatmeal", fullName: "Oatmeal", foods: [FoodMarker.of("Oatmeal")])
            #expect(day.past)
            #expect(day.items[1].usual == [oatmeal])
            let lunch = try #require(day.items[3].usual.first)
            #expect(lunch.title == "Lunch" && lunch.timeMillis == HandLog.at(12, 30, daysAgo: 1) && lunch.kcal == 550)
            #expect(lunch.name == "Chicken and rice" && lunch.fullName == lunch.name && lunch.foods == ["🍗", "🍚"])
            #expect(day.catchUpAll == MacroCatchUpAll(ids: ids, meals: 2, kcal: 870))
            #expect(day.items.allSatisfy { $0.chips.isEmpty })

            // A food alone is called what it's called on a row, not by all of its name.
            let alone = try HandLog.app((2...7).map { HandLog.food("Nuts, almonds", 400, at: HandLog.at(15, daysAgo: $0)) })
            let snack = try HandLog.day(alone, HandLog.yesterday)
            #expect(snack.items.flatMap(\.usual).map(\.name) == ["Almonds"] && snack.catchUpAll == nil)
            #expect(snack.items.flatMap(\.usual).map(\.fullName) == ["Nuts, almonds"])
        }

        @Test func aDayMarkedDoneIsCaughtUp() throws {
            let app = try HandLog.app(Self.usualWeek())
            try app.put([DayStatus(day: MacroAppTests.monday.adding(days: -1), state: .complete)], try HandLog.moment())
            let day = try HandLog.day(app, HandLog.yesterday)
            #expect(day.items.map(\.kind) == ["hours"] && day.catchUpAll == nil)
        }

        @Test func theDayAheadHasNothingToCatchUp() throws {
            let app = try HandLog.app(Self.usualWeek())
            for day in [nil, "2026-12-15"] {
                let ahead = try HandLog.day(app, day)
                #expect(ahead.catchUpAll == nil && ahead.items.allSatisfy { $0.usual.isEmpty && $0.kind != "held" })
            }
            // And no hour it is, nor chips, on another day than today. It isn't over, so it has nothing under it either.
            let tomorrow = try HandLog.day(app, "2026-12-15")
            #expect(tomorrow.items.map(\.kind) == ["hours"] && !tomorrow.past)
        }

        /// "Add food to Tuesday" within six days either side, and "Add food to Dec 7" from there on. Monday is today's too.
        @Test func aDayIsNamedForAddingFoodToIt() throws {
            let app = try HandLog.app()
            func named(_ day: String?) throws -> String { try HandLog.day(app, day).named }
            #expect(try named(nil) == "today" && named(HandLog.today) == "today")
            #expect(try named(HandLog.yesterday) == "weekday" && named("2026-12-08") == "weekday" && named("2026-12-15") == "weekday")
            #expect(try named("2026-12-07") == "date" && named("2026-12-21") == "date")
        }

        @Test func theOpeningItemIsTheHourItIs() throws {
            let app = try HandLog.app([
                HandLog.food("Eggs", 210, at: HandLog.at(7)), HandLog.food("Soup", 310, at: HandLog.at(13, daysAgo: 1)),
            ])
            let today = try HandLog.day(app)
            #expect(today.opening == today.items.first { $0.kind == "now" }?.id && today.opening != nil)
            let yesterday = try HandLog.day(app, HandLog.yesterday)
            #expect(yesterday.opening == yesterday.items.first { $0.kind == "meal" }?.id && yesterday.opening != nil)
        }

        @Test func theHoursAreThePersonsOwn() throws {
            let app = try HandLog.app()
            var settings = try #require(try app.database.all(MacroSettings.self).first)
            settings.logFirstHour = 11
            settings.logLastHour = 14
            settings.updatedAt = MacroAppTests.date(HandLog.now)
            try app.put([settings], try HandLog.moment())
            let hours = try #require(try HandLog.day(app, HandLog.yesterday).items.first?.hours)
            #expect(hours.shown == (11...14).map { HandLog.at($0, daysAgo: 1) } && hours.earlier.count == 11 && hours.later.count == 9)
            #expect(hours.offered == [11, 12, 13].map { HandLog.at($0, daysAgo: 1) })
        }

        /// An hour between two meals has nothing behind it, so More isn't there to show it.
        @Test func moreIsThereForHoursLeftOut() throws {
            let app = try HandLog.app([10, 12, 16].map { HandLog.food("Eggs", 210, at: HandLog.at($0, daysAgo: 1)) })
            let hours = try HandLog.day(app, HandLog.yesterday).items.compactMap(\.hours)
            #expect(hours.map(\.offered.count) == [3, 1, 3, 3] && hours.map(\.more) == [true, false, false, true])
        }

        /// The settings' "Show carbs and fat", which iOS's card reads too.
        @Test func carbsAndFatAreThereWhenThePersonHasThemShown() throws {
            let app = try HandLog.app([HandLog.food("Eggs", 200, at: HandLog.at(7))])
            func card() throws -> MacroMealCard { try #require(try HandLog.day(app).items.compactMap(\.meal).first) }
            #expect(try card().carbs == 16 && card().fat == 6)
            var settings = try #require(try app.database.all(MacroSettings.self).first)
            settings.showAllMacros = false
            settings.updatedAt = MacroAppTests.date(HandLog.now)
            try app.put([settings], try HandLog.moment())
            let plain = try card()
            #expect(plain.carbs == nil && plain.fat == nil && plain.protein == 8)
        }

        @Test func aPastDaysTargetsAreAsTheyStood() throws {
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            try SteadyEater.seed(app.database, today: MacroAppTests.monday)
            // Last Tuesday, under that week's check-in: 2,450 kcal and 165 g.
            let day = try HandLog.day(app, "2026-12-08")
            #expect(day.summary == MacroDaySummary(kcal: 150, reading: "over", protein: 5, proteinOver: false, fraction: 1))
            // Before the plan there's no target to be left of, which the last analysis doesn't hold: it's worked out again.
            let before = try HandLog.day(app, "2026-10-20")
            #expect(before.summary.kcal == 2_600 && before.summary.reading == "eaten" && before.summary.fraction == nil)
        }

        @Test func aDayThatIsntOneIsRefused() throws {
            let app = try HandLog.app()
            #expect(throws: MacroCoreError.invalidRequest("Not a day")) { try HandLog.day(app, "yesterday") }
            #expect(throws: MacroCoreError.self) { try app.logDayJSON(requestJSON: "{}", nowMillis: HandLog.now, zoneID: HandLog.newYork) }
            #expect(throws: MacroCoreError.unknownTimeZone("Mars/Olympus")) { try HandLog.day(app, zone: "Mars/Olympus") }
        }

        // MARK: The Now row's chips

        @Test func theChipsAreWhatsUsualNow() throws {
            let porridge = HandLog.food("Oatmeal", 320, at: HandLog.at(8, 50, daysAgo: 2))
            let berries = HandLog.food("Blueberries, raw", 60, at: HandLog.at(8, 51, daysAgo: 2))
            let wrap = [("Tortilla", 200.0), ("Egg", 140), ("Salsa", 20)].enumerated().map { minute, food in
                HandLog.food(food.0, food.1, at: HandLog.at(9, minute, daysAgo: 4))
            }
            let meal = SavedMeal(name: "Breakfast wrap", from: wrap, updatedAt: wrap[0].date)
            let app = try HandLog.app([porridge, berries] + wrap, meals: [meal])
            let chips = try #require(try HandLog.day(app).items.first { $0.kind == "now" }).chips
            try #require(chips.prefix(2).map(\.kind) == ["sameAs", "meal"] && chips.dropFirst(2).allSatisfy { $0.kind == "food" })
            #expect(chips[0].sameAs == MacroRelativeDay(day: "2026-12-12", said: "date"))
            #expect(chips.dropFirst().allSatisfy { $0.sameAs == nil })
            #expect(chips[0].kcal == 380 && chips[0].detail == "Oatmeal, Blueberries, raw")
            #expect(chips[1].name == "Breakfast wrap" && chips[1].kcal == 360 && chips[1].id == meal.id.uuidString)
            let blueberries = try #require(chips.first { $0.name == "Blueberries" })
            #expect(blueberries.detail == "Blueberries, raw" && blueberries.kcal == 60 && blueberries.id == berries.foodID)
            #expect(chips[0].foods == 2 && chips[1].foods == 3 && blueberries.foods == 1)
        }

        @Test func theChipsHoldStillForAVisit() throws {
            let app = try HandLog.app([
                HandLog.food("Oatmeal", 320, at: HandLog.at(9, daysAgo: 1)), HandLog.food("Coffee", 5, at: HandLog.at(9, 1, daysAgo: 1)),
                HandLog.food("Soup", 310, at: HandLog.at(13, daysAgo: 3)),
            ])
            #expect(try HandLog.day(app).items.flatMap(\.chips).first?.sameAs == MacroRelativeDay(day: HandLog.yesterday, said: "yesterday"))
            func chips(visit: Int, at millis: Int64 = HandLog.now) throws -> [MacroNowChip] {
                try #require(try HandLog.day(app, visit: visit, at: millis).items.first { $0.kind == "now" }).chips
            }
            let first = try chips(visit: 1)
            try #require(first.map(\.kind) == ["sameAs", "food", "food", "food"])
            // One is tapped, and settled: the row stays as it was, so the next is still under the thumb.
            #expect(try HandLog.again(app, "chip", [first[0].id]).foods == 2)
            _ = try HandLog.settle(app)
            #expect(try chips(visit: 1) == first)
            // On the next visit what was just eaten isn't offered as "Same as yesterday".
            #expect(try chips(visit: 2).map(\.kind) == ["food", "food", "food"])
            // A visit hours later is ranked for then, whenever the last analysis was: soup before coffee.
            let noon = try chips(visit: 3, at: HandLog.at(13))
            #expect(noon.first?.name == "Soup")
            // A new day is a new visit.
            #expect(try chips(visit: 3, at: HandLog.at(9, daysAgo: -1)).first?.kind == "sameAs")
        }

        @Test func anEmptyRowTakesTheFirstFoodLogged() throws {
            let app = try HandLog.app()
            func chips() throws -> [MacroNowChip] { try HandLog.day(app).items.flatMap(\.chips) }
            #expect(try chips().isEmpty)
            _ = try app.log([HandLog.food("Eggs", 210, at: HandLog.now)], as: .foods, try HandLog.moment())
            _ = try HandLog.settle(app)
            #expect(try chips().map(\.name) == ["Eggs"])
        }

        // MARK: Logging again

        @Test func aFoodAgainIsOnTheDayOnScreenAtThisTime() throws {
            let soup = HandLog.food("Soup", 310, at: HandLog.at(13, daysAgo: 1))
            let app = try HandLog.app([soup])
            let receipt = try HandLog.again(app, "food", [soup.id.uuidString])
            #expect(receipt.kind == "logged" && receipt.name == "Soup" && receipt.foods == 1 && receipt.kcal == 310 && receipt.undo != nil)
            #expect(receipt.of == nil && receipt.caffeine == nil && receipt.status.revision == app.revision)
            let copy = try #require(try HandLog.stored(app).last)
            #expect(copy.id != soup.id && copy.date == MacroAppTests.date(HandLog.now) && copy.day.iso == HandLog.today)
            #expect(copy.source == .copied && copy.nutrients == soup.nutrients && copy.loggedAt == nil && copy.foodID == soup.foodID)

            _ = try HandLog.again(app, "food", [soup.id.uuidString], on: "2026-12-11")
            try #require(try HandLog.stored(app).first?.date == MacroAppTests.date(HandLog.at(9, daysAgo: 3)))
            _ = try HandLog.again(app, "food", [soup.id.uuidString], on: "2026-12-11", to: HandLog.at(18, daysAgo: 3))
            #expect(try HandLog.stored(app)[1].date == MacroAppTests.date(HandLog.at(18, daysAgo: 3)))
        }

        @Test func aMealRepeatedIsLoggedNow() throws {
            let foods = [
                HandLog.food("Eggs", 210, at: HandLog.at(7, daysAgo: 1)), HandLog.food("Toast", 160, at: HandLog.at(7, 1, daysAgo: 1)),
                HandLog.food("Coffee", 5, at: HandLog.at(7, 2, daysAgo: 1)),
            ]
            let app = try HandLog.app(foods)
            let receipt = try HandLog.again(app, "meal", foods.map(\.id.uuidString), on: HandLog.yesterday)
            #expect(receipt.kind == "loggedAgain" && receipt.name == nil && receipt.foods == 3 && receipt.kcal == 375)
            let copies = try HandLog.stored(app).suffix(3)
            // A second apart so they keep their order, and the last of them is now.
            #expect(copies.map(\.name) == ["Eggs", "Toast", "Coffee"])
            #expect(copies.map { $0.date.wholeMilliseconds } == [HandLog.now - 2_000, HandLog.now - 1_000, HandLog.now])
            // One food alone is a food logged.
            let one = try HandLog.again(app, "meal", [foods[0].id.uuidString])
            #expect(one.kind == "logged" && one.name == "Eggs")
        }

        /// By the phone's clock, whichever zone this process is in.
        @Test(arguments: [HandLog.newYork, "Pacific/Auckland"], ["meal", "chip", "usual"])
        func aLongMealAsTheDayEndsIsAllThatDays(zone: String, kind: String) throws {
            let (foods, late) = try HandLog.longLateMeals(zone: zone)
            let app = try HandLog.app(foods)
            let millis = late.now.wholeMilliseconds
            let day = kind == "usual" ? late.today.adding(days: -1) : late.today
            let page = try HandLog.day(app, day.iso, at: millis, zone: zone)
            let ids =
                switch kind {
                case "chip": try [#require(page.items.flatMap(\.chips).first { $0.kind == "sameAs" }).id]
                case "usual": try [#require(page.items.flatMap(\.usual).first).id]
                default: foods.prefix(62).map(\.id.uuidString)
                }
            #expect(try HandLog.again(app, kind, ids, on: day.iso, at: millis, zone: zone).foods == 62)
            let known = Set(foods.map(\.id))
            let logged = try HandLog.stored(app).filter { !known.contains($0.id) }
            #expect(logged.allSatisfy { $0.day == day } && Set(logged.map(\.date)).count == 62)
        }

        @Test func eachChipLogsWhatItSays() throws {
            let foods = [HandLog.food("Oatmeal", 320, at: HandLog.at(9, daysAgo: 1)), HandLog.food("Milk", 120, at: HandLog.at(9, 1, daysAgo: 1))]
            let wrap = [HandLog.food("Tortilla", 220, at: HandLog.at(9, daysAgo: 4)), HandLog.food("Egg", 140, at: HandLog.at(9, 1, daysAgo: 4))]
            let app = try HandLog.app(foods + wrap, meals: [SavedMeal(name: "Breakfast wrap", from: wrap, updatedAt: wrap[0].date)])
            let chips = try #require(try HandLog.day(app).items.first { $0.kind == "now" }).chips
            func tap(_ chip: MacroNowChip?) throws -> (MacroReceipt, [FoodEntry]) {
                let before = Set(try HandLog.stored(app).map(\.id))
                let receipt = try HandLog.again(app, "chip", [try #require(chip).id])
                return (receipt, try HandLog.stored(app).filter { !before.contains($0.id) })
            }
            let (same, copied) = try tap(chips.first { $0.kind == "sameAs" })
            #expect(same.kind == "loggedAgain" && same.foods == 2 && same.kcal == 440 && copied.allSatisfy { $0.source == .copied })
            let (meal, dish) = try tap(chips.first { $0.kind == "meal" })
            #expect(meal.kind == "loggedMeal" && meal.name == "Breakfast wrap" && meal.foods == 2 && meal.kcal == 360)
            #expect(dish.map(\.name) == ["Tortilla", "Egg"] && dish.allSatisfy { $0.source == .recipe })
            let (food, single) = try tap(chips.first { $0.name == "Milk" })
            #expect(food.kind == "logged" && food.name == "Milk" && food.kcal == 120 && single.map(\.source) == [.recent])
        }

        @Test func aDrinkIsSaidByItsCaffeine() throws {
            var espresso = HandLog.food("Espresso", 3, at: HandLog.at(8, daysAgo: 1))
            espresso.micros = ["caffeine": 63]
            let app = try HandLog.app([espresso])
            let receipt = try HandLog.again(app, "food", [espresso.id.uuidString])
            #expect(receipt.caffeine == 63 && receipt.kcal == 3)
        }

        @Test func aUsualMealGoesInAtItsTime() throws {
            let app = try HandLog.app(Self.usualWeek())
            let offered = try HandLog.offered(app).map(\.id)
            try #require(offered.count == 2)
            let receipt = try HandLog.again(app, "usual", [offered[1]], on: HandLog.yesterday)
            #expect(receipt.kind == "loggedMeal" && receipt.name == "Chicken and rice" && receipt.foods == 2 && receipt.kcal == 550)
            let lunch = try HandLog.stored(app).filter { $0.day.iso == HandLog.yesterday }
            #expect(lunch.map { $0.date.wholeMilliseconds } == [HandLog.at(12, 30, daysAgo: 1), HandLog.at(12, 30, daysAgo: 1) + 1_000])
            #expect(try HandLog.offered(app).map(\.title) == ["Breakfast"], "logged at once")
            // The one left, alone, is a food.
            let rest = try HandLog.again(app, "allUsual", offered, on: HandLog.yesterday)
            #expect(rest.kind == "logged" && rest.name == "Oatmeal")
            // And one that's in isn't logged twice.
            let none = try HandLog.again(app, "usual", [offered[1]], on: HandLog.yesterday)
            #expect(none.kind == "nothing" && none.undo == nil)
        }

        @Test func aWholeDayIsCaughtUpInOneTap() throws {
            let app = try HandLog.app(Self.usualWeek())
            let revision = app.revision
            let all = try #require(try HandLog.day(app, HandLog.yesterday).catchUpAll)
            let receipt = try HandLog.again(app, "allUsual", all.ids, on: HandLog.yesterday)
            #expect(receipt.kind == "loggedMeals" && receipt.meals == 2 && receipt.foods == 3 && receipt.kcal == 870)
            #expect(receipt.status.revision == revision + 1, "one write")
            #expect(try HandLog.day(app, HandLog.yesterday).summary.kcal == 870)
            #expect(try HandLog.undo(app, receipt.undo).foods == 3)
            #expect(try HandLog.day(app, HandLog.yesterday).summary.kcal == 0)
        }

        /// It's as the tap would have it already: the day is caught up, and the food is gone.
        @Test func whatIsAlreadySoIsNothing() throws {
            let app = try HandLog.app(Self.usualWeek())
            let offered = try HandLog.offered(app).map(\.id)
            _ = try HandLog.again(app, "allUsual", offered, on: HandLog.yesterday)
            let revision = app.revision
            for receipt in [
                try HandLog.again(app, "allUsual", offered, on: HandLog.yesterday),
                try HandLog.again(app, "usual", [offered[0]], on: HandLog.yesterday),
                try HandLog.delete(app, [UUID().uuidString]),
            ] {
                #expect(receipt.kind == "nothing" && receipt.foods == 0 && receipt.undo == nil && receipt.canRetry == nil)
            }
            #expect(app.revision == revision)
        }

        /// The usual lunch couldn't be saved, and another lunch has been logged by the time it's tried again. The page has no more to
        /// offer then, and the person pressed Try again for the one it did: iOS's button holds the meal, and logs it whatever has gone in.
        @Test func aFailedUsualMealIsLoggedWhateverElseHasGoneIn() throws {
            let soup = HandLog.food("Soup", 310, at: HandLog.at(13, daysAgo: 40))
            let app = try HandLog.app(Self.usualWeek() + [soup])
            let lunch = try #require(try HandLog.offered(app).last)
            let action = UUID().uuidString
            HandLog.failNextSave(app)
            #expect(throws: MacroCoreError.self) { try HandLog.again(app, "usual", [lunch.id], on: HandLog.yesterday, action: action) }
            _ = try HandLog.again(app, "food", [soup.id.uuidString], on: HandLog.yesterday, to: HandLog.at(12, 50, daysAgo: 1))
            try #require(try HandLog.offered(app).map(\.title) == ["Breakfast"])

            let late = try HandLog.again(app, "usual", [lunch.id], on: HandLog.yesterday, action: action)
            #expect(late.kind == "loggedMeal" && late.name == "Chicken and rice" && late.foods == 2 && late.canRetry == nil && !late.repeated)
            let day = try HandLog.stored(app).filter { $0.day.iso == HandLog.yesterday }
            #expect(day.map(\.nutrients.kcal) == [280, 270, 310])
            // It's in now.
            #expect(try HandLog.again(app, "usual", [lunch.id], on: HandLog.yesterday).kind == "nothing")
        }

        /// Nothing is left to learn the day from, and what was offered was offered.
        @Test func aFailedDayIsCaughtUpWithoutTheFoodItWasLearnedFrom() throws {
            let app = try HandLog.app(Self.usualWeek())
            let all = try #require(try HandLog.day(app, HandLog.yesterday).catchUpAll).ids
            let action = UUID().uuidString
            HandLog.failNextSave(app)
            #expect(throws: MacroCoreError.self) { try HandLog.again(app, "allUsual", all, on: HandLog.yesterday, action: action) }
            _ = try HandLog.delete(app, try HandLog.stored(app).map(\.id.uuidString))
            let left = try HandLog.stored(app)
            try #require(left.isEmpty)
            #expect(try HandLog.offered(app).isEmpty)
            let late = try HandLog.again(app, "allUsual", all, on: HandLog.yesterday, action: action)
            #expect(late.kind == "loggedMeals" && late.meals == 2 && late.foods == 3 && late.kcal == 870)
            #expect(try HandLog.stored(app).map(\.nutrients.kcal) == [320, 280, 270])
        }

        /// Breakfast went in by itself meanwhile, and lunch has another beside it.
        @Test func aFailedDayTriedAgainLeavesWhatIsInAlone() throws {
            let soup = HandLog.food("Soup", 310, at: HandLog.at(13, daysAgo: 40))
            let app = try HandLog.app(Self.usualWeek() + [soup])
            let all = try #require(try HandLog.day(app, HandLog.yesterday).catchUpAll).ids
            let action = UUID().uuidString
            HandLog.failNextSave(app)
            #expect(throws: MacroCoreError.self) { try HandLog.again(app, "allUsual", all, on: HandLog.yesterday, action: action) }
            #expect(try HandLog.again(app, "usual", [all[0]], on: HandLog.yesterday).name == "Oatmeal")
            _ = try HandLog.again(app, "food", [soup.id.uuidString], on: HandLog.yesterday, to: HandLog.at(12, 50, daysAgo: 1))
            let late = try HandLog.again(app, "allUsual", all, on: HandLog.yesterday, action: action)
            #expect(late.kind == "loggedMeal" && late.name == "Chicken and rice" && late.foods == 2)
            #expect(try HandLog.stored(app).filter { $0.day.iso == HandLog.yesterday }.map(\.nutrients.kcal) == [320, 280, 270, 310])
            #expect(try HandLog.again(app, "allUsual", all, on: HandLog.yesterday).kind == "nothing")
        }

        /// Two days are missing. Logging the first fails, and by the time it's logged again the other has been caught up, so that the
        /// first is learned from that one now. It's the same meals as before, and what failed has nothing left to log.
        @Test(arguments: [false, true]) func aMealLearnedFromAnotherDaySinceIsTheSameOffer(whole: Bool) throws {
            let app = try HandLog.app(Self.usualWeek(skipping: 1...2))
            let saturday = "2026-12-12"
            func tap(_ offered: [String], action: String = UUID().uuidString) throws -> MacroReceipt {
                try HandLog.again(app, whole ? "allUsual" : "usual", whole ? offered : [offered[1]], on: saturday, action: action)
            }
            let first = try HandLog.offered(app, on: saturday)
            try #require(first.count == 2 && first.allSatisfy { $0.sameAs.day == "2026-12-11" })
            let action = UUID().uuidString
            HandLog.failNextSave(app)
            #expect(throws: MacroCoreError.self) { try tap(first.map(\.id), action: action) }
            _ = try HandLog.again(app, "allUsual", try HandLog.offered(app).map(\.id), on: HandLog.yesterday)

            let second = try HandLog.offered(app, on: saturday)
            #expect(second.map(\.id) == first.map(\.id))
            #expect(second.allSatisfy { $0.sameAs.day == HandLog.yesterday }, "and the page says where it's from now")
            #expect(try tap(second.map(\.id)).foods == (whole ? 3 : 2))
            #expect(try tap(first.map(\.id), action: action).kind == "nothing")
            #expect(try HandLog.stored(app).filter { $0.day.iso == saturday }.map(\.nutrients.kcal) == (whole ? [320, 280, 270] : [280, 270]))
        }

        /// The same, but with less rice on the day that was caught up. The first day's lunch is another offer for it, and still the
        /// same lunch: logged by itself or with the whole day, it's in, and what failed for either of them isn't logged beside it.
        @Test(arguments: [false, true], [false, true]) func aMealIsInWithAnotherAmountToo(wholeFailed: Bool, wholeLogged: Bool) throws {
            let app = try HandLog.app(Self.usualWeek(skipping: 1...2))
            let saturday = "2026-12-12"
            let first = try HandLog.offered(app, on: saturday).map(\.id)
            func tryFirst(_ action: String) throws -> MacroReceipt {
                try HandLog.again(app, wholeFailed ? "allUsual" : "usual", wholeFailed ? first : [first[1]], on: saturday, action: action)
            }
            let action = UUID().uuidString
            HandLog.failNextSave(app)
            #expect(throws: MacroCoreError.self) { try tryFirst(action) }
            _ = try HandLog.again(app, "allUsual", try HandLog.offered(app).map(\.id), on: HandLog.yesterday)
            var rice = try #require(try HandLog.stored(app).last)
            rice.nutrients.kcal = 135
            #expect(try app.update([rice], as: .saved, try HandLog.moment()).foods == 1)

            let second = try HandLog.offered(app, on: saturday)
            try #require(second.map(\.kcal) == [320, 415])
            #expect(second[0].id == first[0] && second[1].id != first[1])
            if wholeLogged {
                _ = try HandLog.again(app, "allUsual", second.map(\.id), on: saturday)
            } else {
                for meal in second { _ = try HandLog.again(app, "usual", [meal.id], on: saturday) }
            }
            #expect(try tryFirst(action).kind == "nothing")
            #expect(try HandLog.stored(app).filter { $0.day.iso == saturday }.map(\.nutrients.kcal) == [320, 280, 135])
        }

        /// Another brand at the same time is another meal: one that's in doesn't stand for the other, which was to be logged too.
        @Test func aMealOfAnotherBrandIsAnotherMeal() throws {
            let app = try HandLog.app(Self.usualWeek())
            let plain = try HandLog.offered(app)[0]
            HandLog.failNextSave(app)
            #expect(throws: MacroCoreError.self) { try HandLog.again(app, "usual", [plain.id], on: HandLog.yesterday) }
            var branded = HandLog.food("Oatmeal", 320, at: HandLog.at(8))
            branded.brand = "Mill"
            _ = try app.log([branded], as: .foods, try HandLog.moment())
            let other = try HandLog.offered(app)[0]
            try #require(other.timeMillis == plain.timeMillis && other.id != plain.id)
            #expect(try HandLog.again(app, "usual", [other.id], on: HandLog.yesterday).kind == "logged")
            #expect(try HandLog.again(app, "usual", [plain.id], on: HandLog.yesterday).kind == "logged")
            // Both at eight, so in either order.
            let brands = try HandLog.stored(app).filter { $0.day.iso == HandLog.yesterday }.map(\.brand)
            #expect(brands.count == 2 && Set(brands) == ["Mill", nil])
        }

        /// The day failed, lunch went in by itself and was deleted, so the page offered it again, and then the delete was taken back.
        /// It's in, though it wasn't when it was last offered.
        @Test func aMealBroughtBackIsInThoughItWasOfferedAgain() throws {
            let app = try HandLog.app(Self.usualWeek())
            let all = try HandLog.offered(app).map(\.id)
            let action = UUID().uuidString
            HandLog.failNextSave(app)
            #expect(throws: MacroCoreError.self) { try HandLog.again(app, "allUsual", all, on: HandLog.yesterday, action: action) }
            func yesterday() throws -> [FoodEntry] { try HandLog.stored(app).filter { $0.day.iso == HandLog.yesterday } }
            _ = try HandLog.again(app, "usual", [all[1]], on: HandLog.yesterday)
            let deleted = try HandLog.delete(app, try yesterday().map(\.id.uuidString))
            #expect(try HandLog.offered(app).map(\.id) == all)
            #expect(try HandLog.undo(app, deleted.undo).kind == "undone")
            #expect(try HandLog.again(app, "allUsual", all, on: HandLog.yesterday, action: action).name == "Oatmeal")
            #expect(try yesterday().map(\.nutrients.kcal) == [320, 280, 270])
        }

        /// The same, with less rice on the day before by the time lunch is offered again: it's another offer, and the day fails with it.
        @Test func aMealBroughtBackIsInWithAnotherAmountToo() throws {
            let app = try HandLog.app(Self.usualWeek())
            let lunch = try HandLog.offered(app)[1].id
            func yesterday() throws -> [FoodEntry] { try HandLog.stored(app).filter { $0.day.iso == HandLog.yesterday } }
            _ = try HandLog.again(app, "usual", [lunch], on: HandLog.yesterday)
            var rice = try #require(try HandLog.stored(app).last { $0.day.iso == "2026-12-12" })
            rice.nutrients.kcal = 135
            #expect(try app.update([rice], as: .saved, try HandLog.moment()).foods == 1)
            let deleted = try HandLog.delete(app, try yesterday().map(\.id.uuidString))
            let all = try HandLog.offered(app).map(\.id)
            try #require(all.count == 2 && all[1] != lunch)
            HandLog.failNextSave(app)
            #expect(throws: MacroCoreError.self) { try HandLog.again(app, "allUsual", all, on: HandLog.yesterday) }
            #expect(try HandLog.undo(app, deleted.undo).kind == "undone")
            #expect(try HandLog.again(app, "allUsual", all, on: HandLog.yesterday).name == "Oatmeal")
            #expect(try yesterday().map(\.nutrients.kcal) == [320, 280, 270])
        }

        /// The page is asked for again once its day is marked, and offers nothing then. A tap on it as it stood before is still logged,
        /// and the day stays marked.
        @Test(arguments: [DayState.complete, .fasting]) func aDayMarkedMeanwhileTakesWhatItWasOffered(state: DayState) throws {
            let app = try HandLog.app(Self.usualWeek())
            let offered = try HandLog.offered(app).map(\.id)
            try #require(offered.count == 2)
            let moment = try HandLog.moment()
            try app.put([DayStatus(day: MacroAppTests.monday.adding(days: -1), state: state, updatedAt: moment.now)], moment)
            #expect(try HandLog.offered(app).isEmpty)
            #expect(try HandLog.again(app, "usual", [offered[0]], on: HandLog.yesterday).kind == "logged")
            #expect(try HandLog.again(app, "allUsual", offered, on: HandLog.yesterday).name == "Chicken and rice")
            #expect(try HandLog.stored(app).filter { $0.day.iso == HandLog.yesterday }.map(\.nutrients.kcal) == [320, 280, 270])
            #expect(try app.database.all(DayStatus.self).map(\.state) == [state] && app.records?.dayStatus.map(\.state) == [state])
        }

        /// Logged from the page as it stood, taken back, and logged from it again.
        @Test func aUsualMealTakenBackCanBeLoggedAgain() throws {
            let app = try HandLog.app(Self.usualWeek())
            let lunch = try #require(try HandLog.offered(app).last)
            let logged = try HandLog.again(app, "usual", [lunch.id], on: HandLog.yesterday)
            #expect(try HandLog.undo(app, logged.undo).kind == "undone")
            #expect(try HandLog.again(app, "usual", [lunch.id], on: HandLog.yesterday).kind == "loggedMeal")
            #expect(try HandLog.stored(app).filter { $0.day.iso == HandLog.yesterday }.count == 2)
        }

        /// What was deleted isn't in, so a tap on the meal as it was offered logs it as it was, and says so.
        @Test func aUsualMealWithAFoodDeletedIsLoggedAgain() throws {
            let app = try HandLog.app(Self.usualWeek())
            let lunch = try #require(try HandLog.offered(app).last)
            _ = try HandLog.again(app, "usual", [lunch.id], on: HandLog.yesterday)
            let foods = try HandLog.stored(app).filter { $0.day.iso == HandLog.yesterday }.map(\.id.uuidString)
            let deleted = try HandLog.delete(app, [foods[1]])
            let again = try HandLog.again(app, "usual", [lunch.id], on: HandLog.yesterday)
            #expect(again.kind == "loggedMeal" && again.name == "Chicken and rice" && again.undo != nil)
            #expect(try HandLog.undo(app, again.undo).kind == "undone" && deleted.kind == "deleted")
        }

        /// Two meals went in with one write, and one of them has been deleted since. It's that one that goes in again.
        @Test(arguments: [["Oatmeal"], ["Chicken, broilers or fryers, breast, meat only", "Rice, white"]])
        func eachMealOfADayIsInByItsOwnFoods(deleted: [String]) throws {
            let app = try HandLog.app(Self.usualWeek())
            let offered = try HandLog.offered(app).map(\.id)
            func yesterday() throws -> [FoodEntry] { try HandLog.stored(app).filter { $0.day.iso == HandLog.yesterday } }
            _ = try HandLog.again(app, "allUsual", offered, on: HandLog.yesterday)
            _ = try HandLog.delete(app, try yesterday().filter { deleted.contains($0.name) }.map(\.id.uuidString))
            #expect(try HandLog.again(app, "allUsual", offered, on: HandLog.yesterday).foods == deleted.count)
            #expect(try yesterday().map(\.nutrients.kcal) == [320, 280, 270])
        }

        /// As the days are looked through, those that were looked at longest ago go. The one on screen never does.
        @Test func theOffersOfTheLastDaysAreKept() throws {
            let usual = try #require(
                UsualMeals.on(
                    MacroAppTests.monday.adding(days: -1), entries: Self.usualWeek(), today: MacroAppTests.monday,
                    calendar: try HandLog.moment().calendar
                ).first)
            func meal(_ minute: Int) -> UsualMeal {
                var meal = usual
                meal.time += Double(minute) * 60
                return meal
            }
            let records = try HandLog.app().records(at: try HandLog.moment())
            var offers = UsualOffers()
            let first = offers.offer([meal(0)], records)[0].id
            let second = offers.offer([meal(1)], records)[0].id
            for minute in 2..<UsualOffers.kept { _ = offers.offer([meal(minute)], records) }
            #expect(offers.offers([first, second])?.map(\.meal) == [meal(0), meal(1)])
            // Looked at again, it's the newest there is.
            #expect(offers.offer([meal(0)], records)[0].id == first)
            _ = offers.offer([meal(UsualOffers.kept)], records)
            #expect(offers.offers([first]) != nil && offers.offers([second]) == nil)
        }

        /// It was logged and then moved to the afternoon, so the page offers lunch again, and means it. Moved away it isn't lunch any
        /// more, so a tap on the offer it was logged from logs it too. Moved by less than an hour, it still is.
        @Test func aUsualMealMovedAwayIsOfferedAgain() throws {
            let app = try HandLog.app(Self.usualWeek())
            let lunch = try #require(try HandLog.offered(app).last)
            _ = try HandLog.again(app, "usual", [lunch.id], on: HandLog.yesterday)
            let moved = try HandLog.stored(app).filter { $0.day.iso == HandLog.yesterday }.map { food in
                var food = food
                food.date += 5 * 3_600
                return food
            }
            #expect(try app.update(moved, as: .saved, try HandLog.moment()).foods == 2)
            let again = try #require(try HandLog.offered(app).last)
            #expect(again.title == "Lunch" && again.id != lunch.id)
            #expect(try HandLog.offered(app).last?.id == again.id, "and stays that one")
            for offer in [again.id, lunch.id] {
                let second = try HandLog.again(app, "usual", [offer], on: HandLog.yesterday)
                #expect(second.kind == "loggedMeal")
                #expect(try HandLog.stored(app).filter { $0.day.iso == HandLog.yesterday }.count == 4)
                #expect(try HandLog.undo(app, second.undo).kind == "undone")
            }
        }

        @Test(arguments: [59, 60]) func aUsualMealIsInWithinTheHour(minutes: Int) throws {
            let app = try HandLog.app(Self.usualWeek())
            let lunch = try #require(try HandLog.offered(app).last)
            _ = try HandLog.again(app, "usual", [lunch.id], on: HandLog.yesterday)
            try Self.move(app, by: minutes)
            let stillOffered = try HandLog.offered(app).contains { $0.title == "Lunch" }
            let again = try HandLog.again(app, "usual", [lunch.id], on: HandLog.yesterday)
            #expect(stillOffered == (minutes == 60) && again.kind == (minutes == 60 ? "loggedMeal" : "nothing"))
        }

        /// Moves everything yesterday has by so many minutes, as the food's sheet does.
        private static func move(_ app: MacroApp, by minutes: Int) throws {
            let moved = try HandLog.stored(app).filter { $0.day.iso == HandLog.yesterday }.map { food in
                var food = food
                food.date += Double(minutes) * 60
                return food
            }
            try #require(try app.update(moved, as: .saved, try HandLog.moment()).foods == moved.count)
        }

        /// Lunch was moved away and offered again, and that couldn't be saved. The one that was moved goes and comes back meanwhile, and
        /// even goes back to its time: it was never this one, which the person was told isn't in.
        @Test(arguments: [false, true]) func aSecondHelpingHasNoneOfTheFirst(movedBack: Bool) throws {
            let app = try HandLog.app(Self.usualWeek())
            let lunch = try #require(try HandLog.offered(app).last)
            _ = try HandLog.again(app, "usual", [lunch.id], on: HandLog.yesterday)
            try Self.move(app, by: 300)
            let second = try #require(try HandLog.offered(app).last)
            let action = UUID().uuidString
            HandLog.failNextSave(app)
            #expect(throws: MacroCoreError.self) { try HandLog.again(app, "usual", [second.id], on: HandLog.yesterday, action: action) }
            let first = try HandLog.stored(app).filter { $0.day.iso == HandLog.yesterday }.map(\.id.uuidString)
            let deleted = try HandLog.delete(app, first)
            #expect(try HandLog.offered(app).last?.id == second.id)
            #expect(try HandLog.undo(app, deleted.undo).kind == "undone")
            if movedBack { try Self.move(app, by: -300) }
            let late = try HandLog.again(app, "usual", [second.id], on: HandLog.yesterday, action: action)
            #expect(late.kind == "loggedMeal" && late.undo != nil)
            #expect(try HandLog.stored(app).filter { $0.day.iso == HandLog.yesterday }.count == 4)
            // And that one is in.
            #expect(try HandLog.again(app, "usual", [second.id], on: HandLog.yesterday).kind == "nothing")
        }

        // MARK: Which foods of a usual time are in

        /// Lunch as it was the day before yesterday, and as it is there by the time it's offered again; what's asked for by the first
        /// offer once all of the second has gone in.
        private static func lunches(
            _ first: [(String, Double)], then second: [(String, Double)], whole: Bool
        ) throws -> (late: MacroReceipt, kcal: [Double]) {
            func lunch(_ foods: [(String, Double)], ago: Int) -> [FoodEntry] {
                foods.map { HandLog.food($0.0, $0.1, at: HandLog.at(12, 30, daysAgo: ago)) }
            }
            let app = try HandLog.app((2...7).flatMap { lunch(first, ago: $0) })
            func log(_ ids: [String], _ action: String = UUID().uuidString) throws -> MacroReceipt {
                try HandLog.again(app, whole ? "allUsual" : "usual", ids, on: HandLog.yesterday, action: action)
            }
            let offered = try HandLog.offered(app).map(\.id)
            let action = UUID().uuidString
            HandLog.failNextSave(app)
            #expect(throws: MacroCoreError.self) { try log(offered, action) }
            let learned = try HandLog.stored(app).filter { $0.day.iso == "2026-12-12" }
            _ = try HandLog.delete(app, learned.map(\.id.uuidString))
            try app.put(lunch(second, ago: 2), try HandLog.moment())
            let since = try HandLog.offered(app)
            try #require(since.count == 1 && since.map(\.id) != offered)
            #expect(try log(since.map(\.id)).foods == second.count)
            let late = try log(offered, action)
            return (late, try HandLog.stored(app).filter { $0.day.iso == HandLog.yesterday }.map(\.nutrients.kcal).sorted())
        }

        /// In any order and any amount, and whatever else went in with them.
        @Test(arguments: [false, true]) func aMealWhoseFoodsAreAllInIsLeftAlone(whole: Bool) throws {
            let amount = try Self.lunches([("Chicken", 280), ("Rice", 270)], then: [("Rice", 135), ("Chicken", 280)], whole: whole)
            #expect(amount.late.kind == "nothing" && amount.kcal == [135, 280])
            let more = try Self.lunches(
                [("Chicken", 280), ("Rice", 270)], then: [("Broccoli", 40), ("Chicken", 280), ("Rice", 270)], whole: whole)
            #expect(more.late.kind == "nothing" && more.kcal == [40, 270, 280])
            let eggs = try Self.lunches([("Egg", 70), ("Egg", 70)], then: [("Egg", 80), ("Egg", 80), ("Egg", 80)], whole: whole)
            #expect(eggs.late.kind == "nothing" && eggs.kcal == [80, 80, 80])
        }

        /// One that isn't in is one the person was told couldn't be saved. The meal is logged as it was offered, which can be undone.
        @Test(arguments: [false, true]) func aMealWithAFoodThatIsntInIsLoggedAsItWasOffered(whole: Bool) throws {
            let other = try Self.lunches([("Chicken", 280)], then: [("Pasta", 600)], whole: whole)
            #expect(other.late.name == "Chicken" && other.late.undo != nil && other.kcal == [280, 600])
            let fewer = try Self.lunches(
                [("Chicken", 280), ("Rice", 270), ("Broccoli", 40)], then: [("Chicken", 280), ("Rice", 270)], whole: whole)
            #expect(fewer.late.foods == 3 && fewer.late.undo != nil && fewer.kcal == [40, 270, 270, 280, 280])
            let eggs = try Self.lunches([("Egg", 70), ("Egg", 70)], then: [("Egg", 80)], whole: whole)
            #expect(eggs.late.foods == 2 && eggs.late.undo != nil && eggs.kcal == [70, 70, 80])
        }

        /// What was logged by hand at that time was no offer's, and stops nothing.
        @Test func aFoodLoggedByHandIsNoOffers() throws {
            let app = try HandLog.app(Self.usualWeek())
            let lunch = try #require(try HandLog.offered(app).last)
            let byHand = [
                HandLog.food("Chicken, broilers or fryers, breast, meat only", 280, at: HandLog.at(12, 30, daysAgo: 1)),
                HandLog.food("Rice, white", 270, at: HandLog.at(12, 31, daysAgo: 1)),
            ]
            _ = try app.log(byHand, as: .foods, try HandLog.moment())
            #expect(try HandLog.again(app, "usual", [lunch.id], on: HandLog.yesterday).kind == "loggedMeal")
        }

        /// Today's lunch has been logged since, and is what the usual time goes by now. The person was told that chicken couldn't be
        /// saved.
        @Test func aUsualMealIsLoggedAsItWasOffered() throws {
            let app = try HandLog.app(Self.usualWeek())
            let chicken = try #require(try HandLog.offered(app).last)
            HandLog.failNextSave(app)
            #expect(throws: MacroCoreError.self) { try HandLog.again(app, "usual", [chicken.id], on: HandLog.yesterday) }
            let one = HandLog.at(13)
            _ = try app.log([HandLog.food("Pasta", 600, at: HandLog.at(12, 30))], as: .foods, try HandLog.moment(one))
            let pasta = try #require(try HandLog.offered(app, at: one).last)
            try #require(pasta.name == "Pasta" && pasta.timeMillis == chicken.timeMillis)
            #expect(pasta.id != chicken.id)
            #expect(try HandLog.again(app, "usual", [chicken.id], on: HandLog.yesterday, at: one).name == "Chicken and rice")
            #expect(try HandLog.again(app, "usual", [pasta.id], on: HandLog.yesterday, at: one).name == "Pasta")
        }

        /// Not done, and said so: whoever tapped it would otherwise take it for logged. Trying again wouldn't change it.
        @Test func whatCantBeDoneAnyMoreIsRefused() throws {
            let app = try HandLog.app(Self.usualWeek())
            let known = try HandLog.offered(app).map(\.id)
            let revision = app.revision
            for receipt in [
                try HandLog.again(app, "food", [UUID().uuidString]),
                try HandLog.again(app, "meal", [UUID().uuidString, UUID().uuidString]),
                try HandLog.again(app, "chip", ["test:Bread"]),
                // Usual meals that no page has offered, one among others too, and none at all.
                try HandLog.again(app, "usual", ["7"], on: HandLog.yesterday),
                try HandLog.again(app, "allUsual", known + ["7"], on: HandLog.yesterday),
                try HandLog.again(app, "allUsual", on: HandLog.yesterday),
            ] {
                #expect(receipt.kind == "tooLate" && receipt.foods == 0 && receipt.undo == nil && receipt.canRetry == false)
            }
            #expect(app.revision == revision)
        }

        @Test func aRequestThatSaysNothingSwiftKnowsThrows() throws {
            let app = try HandLog.app()
            #expect(throws: MacroCoreError.self) { try HandLog.again(app, "leftovers") }
            #expect(throws: MacroCoreError.self) { try HandLog.again(app, "food", ["soup"]) }
        }

        /// Each couldn't be saved, and by the time it's tried again it can't be: that's what it answers, and not that there was nothing
        /// to do, after which nobody would be told.
        @Test func aFailedTapWhoseFoodHasGoneIsRefused() throws {
            let soup = HandLog.food("Soup", 310, at: HandLog.at(13, daysAgo: 1))
            let app = try HandLog.app([soup])
            let action = UUID().uuidString
            app.database.nextCommitFailure = .database(code: 13, message: "disk full")
            #expect(throws: MacroCoreError.self) { try HandLog.again(app, "food", [soup.id.uuidString], action: action) }
            _ = try HandLog.delete(app, [soup.id.uuidString])
            let late = try HandLog.again(app, "food", [soup.id.uuidString], action: action)
            #expect(late.kind == "tooLate" && late.canRetry == false && !late.repeated)
            #expect(try HandLog.stored(app).isEmpty)
        }

        /// The row has been taken for another visit, hours later, and doesn't have the chip any more. What was offered is still
        /// logged, now, and once however often it's sent.
        @Test func aChipIsTriedAgainAcrossAVisit() throws {
            let app = try HandLog.app([
                HandLog.food("Oatmeal", 320, at: HandLog.at(9, daysAgo: 1)), HandLog.food("Coffee", 5, at: HandLog.at(9, 1, daysAgo: 1)),
            ])
            func chips(visit: Int, at millis: Int64) throws -> [MacroNowChip] {
                try HandLog.day(app, visit: visit, at: millis).items.flatMap(\.chips)
            }
            let same = try #require(try chips(visit: 1, at: HandLog.now).first)
            try #require(same.kind == "sameAs")
            let action = UUID().uuidString
            app.database.nextCommitFailure = .database(code: 13, message: "disk full")
            #expect(throws: MacroCoreError.self) { try HandLog.again(app, "chip", [same.id], action: action) }

            let noon = HandLog.at(13)
            let second = try chips(visit: 2, at: noon)
            try #require(!second.isEmpty && !second.map(\.id).contains(same.id))
            let logged = try HandLog.again(app, "chip", [same.id], action: action, at: noon)
            #expect(logged.kind == "loggedAgain" && logged.foods == 2 && logged.kcal == 325)
            #expect(try HandLog.again(app, "chip", [same.id], action: action, at: noon).repeated)
            let copies = try HandLog.stored(app).filter { $0.source == .copied }
            #expect(copies.map(\.name) == ["Oatmeal", "Coffee"] && copies.last?.date == MacroAppTests.date(noon))
            // It was looked up, and the row on screen is as it was.
            #expect(try chips(visit: 2, at: noon) == second)
            // A chip is its visit's: the second never offered this one.
            #expect(try HandLog.again(app, "chip", [same.id], visit: 2, at: noon).kind == "tooLate")
        }

        /// The app stays open over midnight, which ends the visit, and the row is taken again for the new day. Both rows were offered.
        @Test func aChipFromBeforeMidnightIsStillLogged() throws {
            let app = try HandLog.app([
                HandLog.food("Soup", 310, at: HandLog.at(22, daysAgo: 1)), HandLog.food("Bread", 90, at: HandLog.at(22, 1, daysAgo: 1)),
            ])
            func chips(visit: Int, at millis: Int64) throws -> [MacroNowChip] {
                try HandLog.day(app, visit: visit, at: millis).items.flatMap(\.chips)
            }
            let before = try #require(try chips(visit: 1, at: HandLog.at(22)).first)
            let after = HandLog.at(0, 5, daysAgo: -1)
            let next = try chips(visit: 2, at: after)
            try #require(before.kind == "sameAs" && next.map(\.kind) == ["food", "food"])
            let logged = try HandLog.again(app, "chip", [before.id], at: after)
            #expect(logged.kind == "loggedAgain" && logged.foods == 2)
            #expect(try HandLog.stored(app).suffix(2).map(\.day.iso) == ["2026-12-15", "2026-12-15"])
        }

        /// As offered: the food has been logged with another amount since, and the chip said what it said.
        @Test func aChipLogsWhatItWasOfferedAs() throws {
            let app = try HandLog.app([HandLog.food("Milk", 120, at: HandLog.at(9, daysAgo: 4))])
            let milk = try #require(try HandLog.day(app).items.flatMap(\.chips).first)
            _ = try app.log([HandLog.food("Milk", 240, at: HandLog.now)], as: .foods, try HandLog.moment())
            _ = try HandLog.settle(app)
            let newer = try #require(try HandLog.day(app, visit: 2).items.flatMap(\.chips).first { $0.id == milk.id })
            try #require(milk.kcal == 120 && newer.kcal == 240)
            #expect(try HandLog.again(app, "chip", [milk.id]).kcal == 120)
            #expect(try HandLog.again(app, "chip", [milk.id], visit: 2).kcal == 240)
        }

        /// Midnight takes the row again, under a visit of its own, so a chip that's in both rows is each row's. Until Kotlin has heard
        /// that it's another day it asks with the old number, and then the chip is the one on screen.
        @Test func aChipInTheRowsOnBothSidesOfMidnightIsEachRows() throws {
            let app = try HandLog.app([HandLog.food("Milk", 120, at: HandLog.at(9, daysAgo: 4))])
            func milk(visit: Int, at millis: Int64) throws -> MacroNowChip {
                try #require(try HandLog.day(app, visit: visit, at: millis).items.flatMap(\.chips).first)
            }
            let before = try milk(visit: 1, at: HandLog.now)
            _ = try app.log([HandLog.food("Milk", 240, at: HandLog.now)], as: .foods, try HandLog.moment())
            let midnight = HandLog.at(0, 5, daysAgo: -1)
            let after = try milk(visit: 2, at: midnight)
            try #require(before.id == after.id && before.kcal == 120 && after.kcal == 240)
            #expect(try HandLog.again(app, "chip", [before.id], visit: 1, at: midnight).kcal == 120)
            #expect(try HandLog.again(app, "chip", [after.id], visit: 2, at: midnight).kcal == 240)
            let unheard = try milk(visit: 1, at: midnight)
            try #require(unheard.id == before.id && unheard.kcal == 240)
            #expect(try HandLog.again(app, "chip", [unheard.id], visit: 1, at: midnight).kcal == 240)
        }

        /// The rows of the last visits are kept, which is days of them, and one from before those is refused like any it doesn't know.
        @Test func theRowsOfTheLastVisitsAreKept() throws {
            let app = try HandLog.app([HandLog.food("Milk", 120, at: HandLog.at(9, daysAgo: 4))])
            let milk = try #require(try HandLog.day(app).items.flatMap(\.chips).first)
            for visit in 2...(NowChips.kept + 1) { _ = try HandLog.day(app, visit: visit) }
            #expect(try HandLog.again(app, "chip", [milk.id]).kind == "tooLate")
            #expect(try HandLog.again(app, "chip", [milk.id], visit: 2).kind == "logged")
        }

        // MARK: The new entry's day and stamp

        /// Whatever zone the process is in, a food belongs to the day it is where the person is, and is stamped by the call.
        @Test(arguments: ["America/New_York", "Pacific/Pago_Pago", "Pacific/Kiritimati"])
        func aTapAtOneInTheMorningIsTodays(processZone: String) throws {
            try MacroCoreSuites.preservingTZ {
                MacroCoreSuites.set(processZone)
                let soup = HandLog.food("Soup", 310, at: HandLog.at(13))
                let app = try HandLog.app([soup])
                // Tuesday at 01:00 in New York: Monday evening in Pago Pago, Tuesday evening on Kiritimati.
                let one = HandLog.at(1, daysAgo: -1)
                _ = try HandLog.again(app, "food", [soup.id.uuidString], at: one)
                let copy = try #require(try HandLog.stored(app).last)
                #expect(copy.day.iso == "2026-12-15" && copy.date.wholeMilliseconds == one)
                #expect(copy.updatedAt.wholeMilliseconds == one && copy.loggedAt == nil)
                #expect(try HandLog.day(app, at: one).items.contains { $0.foods == ["Soup"] })

                // And at 14:00, which is Tuesday already on Kiritimati, it's Monday's.
                _ = try HandLog.again(app, "food", [soup.id.uuidString], at: HandLog.at(14))
                #expect(try HandLog.stored(app).filter { $0.day.iso == HandLog.today }.count == 2)
            }
        }

        /// What makes food for the log (the composer, the logger, a quick add) reads the process's clock and zone, and may be given
        /// the same food twice. None of that reaches the store.
        @Test func everyNewEntryIsMadeForTheCall() throws {
            var made = HandLog.food("Soup", 310, at: HandLog.at(23, 30))
            made.day = MacroAppTests.monday.adding(days: 1)
            made.updatedAt = MacroAppTests.date(HandLog.at(9, daysAgo: 400))
            made.loggedAt = made.updatedAt
            let app = try HandLog.app()
            let moment = try HandLog.moment(HandLog.at(23, 45))
            #expect(try app.log([made, made], as: .foods, moment).foods == 2)
            #expect(try app.log([made], as: .foods, moment).foods == 1)
            let stored = try HandLog.stored(app)
            #expect(stored.count == 3 && !stored.contains { $0.id == made.id })
            #expect(stored.allSatisfy { $0.day.iso == HandLog.today && $0.updatedAt == moment.now && $0.loggedAt == nil })
        }

        /// Just after midnight a meal's foods close up, rather than run back into yesterday.
        @Test func aMealAtMidnightStaysOnItsDay() throws {
            let foods = [HandLog.food("Eggs", 210, at: HandLog.at(7)), HandLog.food("Toast", 160, at: HandLog.at(7, 1))]
            let app = try HandLog.app(foods)
            _ = try HandLog.again(app, "meal", foods.map(\.id.uuidString), at: HandLog.at(0, daysAgo: -1))
            #expect(try HandLog.stored(app).suffix(2).map(\.day.iso) == ["2026-12-15", "2026-12-15"])
        }

        // MARK: Actions

        @Test func theSameActionTwiceLogsOnce() throws {
            let soup = HandLog.food("Soup", 310, at: HandLog.at(13, daysAgo: 1))
            let app = try HandLog.app([soup])
            let action = UUID().uuidString
            let first = try HandLog.again(app, "food", [soup.id.uuidString], action: action)
            #expect(try HandLog.stored(app).count == 2)
            // The status is the one now, or a retry after another tap would take the app back a write.
            _ = try HandLog.settle(app)
            var second = try HandLog.again(app, "food", [soup.id.uuidString], action: action.lowercased(), at: HandLog.now + 5_000)
            #expect(
                second.status
                    == MacroAppStatus(onboarded: true, revision: app.revision, analysis: app.analyses, today: HandLog.today, supplements: false))
            #expect(second.status != first.status)
            // It says that it's the answer given before: a line that said it then doesn't say it again.
            #expect(second.repeated && !first.repeated)
            second.status = first.status
            second.repeated = false
            #expect(second == first)
            #expect(try HandLog.stored(app).count == 2)
        }

        @Test func twoTapsLogTwice() throws {
            let soup = HandLog.food("Soup", 310, at: HandLog.at(13, daysAgo: 1))
            let app = try HandLog.app([soup])
            _ = try HandLog.again(app, "food", [soup.id.uuidString])
            _ = try HandLog.again(app, "food", [soup.id.uuidString])
            #expect(try HandLog.stored(app).count == 3)
        }

        @Test func theLast32AnswersAreKept() throws {
            let soup = HandLog.food("Soup", 310, at: HandLog.at(13, daysAgo: 1))
            let app = try HandLog.app([soup])
            let actions = (0...32).map { _ in UUID().uuidString }
            for action in actions { _ = try HandLog.again(app, "food", [soup.id.uuidString], action: action) }
            #expect(try HandLog.stored(app).count == 34)
            _ = try HandLog.again(app, "food", [soup.id.uuidString], action: actions[1])
            #expect(try HandLog.stored(app).count == 34)
            _ = try HandLog.again(app, "food", [soup.id.uuidString], action: actions[0])
            #expect(try HandLog.stored(app).count == 35)
        }

        /// Whatever an action answers is kept the same way, and is never given as another call's.
        @Test func anActionIsOneCallsAction() throws {
            struct Noted: MacroAnswer {
                var status: MacroAppStatus?
                var wrote: Bool { true }
                func again(with status: MacroAppStatus) -> Noted { Noted(status: status) }
            }
            let soup = HandLog.food("Soup", 310, at: HandLog.at(13, daysAgo: 1))
            let app = try HandLog.app([soup])
            let action = UUID().uuidString
            var times = 0
            func note() throws -> Noted {
                try app.once(action, try HandLog.moment()) { _ in
                    times += 1
                    return Noted()
                }
            }
            #expect(try note().status == nil)
            #expect(try note().status == app.status(try HandLog.moment()) && times == 1)
            #expect(throws: MacroCoreError.self) { try HandLog.again(app, "food", [soup.id.uuidString], action: action) }
            #expect(try HandLog.stored(app) == [soup])
        }

        /// Both answer with a receipt. A delete sent with a log's id is refused, and isn't told that the food was logged.
        @Test func aLogAndADeleteDontShareAnId() throws {
            let soup = HandLog.food("Soup", 310, at: HandLog.at(13, daysAgo: 1))
            let app = try HandLog.app([soup])
            let action = UUID().uuidString
            _ = try HandLog.again(app, "food", [soup.id.uuidString], action: action)
            #expect(throws: MacroCoreError.self) { try HandLog.delete(app, [soup.id.uuidString], action: action) }
            #expect(try HandLog.stored(app).count == 2)
            // The log's own answer is still there.
            #expect(try HandLog.again(app, "food", [soup.id.uuidString], action: action).repeated)

            let deleting = UUID().uuidString
            #expect(try HandLog.delete(app, [soup.id.uuidString], action: deleting).kind == "deleted")
            #expect(throws: MacroCoreError.self) { try HandLog.again(app, "food", [soup.id.uuidString], action: deleting) }
        }

        /// An answer that nothing was written isn't kept: the same id, sent again with what was wrong put right, is done.
        @Test func anActionThatWroteNothingCanBeSentAgain() throws {
            let soup = HandLog.food("Soup", 310, at: HandLog.at(13, daysAgo: 1))
            let app = try HandLog.app([soup])
            let action = UUID().uuidString
            #expect(try HandLog.delete(app, [UUID().uuidString], action: action).kind == "nothing")
            #expect(try HandLog.delete(app, [soup.id.uuidString], action: action).kind == "deleted")
            #expect(try HandLog.stored(app).isEmpty)

            var yogurt = HandLog.food("Yogurt", 100, at: HandLog.now)
            yogurt.nutrients.kcal = .infinity
            let save = UUID().uuidString
            func saved() throws -> MacroReceipt {
                let moment = try HandLog.moment()
                return try app.once(save, moment) { _ throws(MacroCoreError) in try app.log([yogurt], as: .foods, moment) }
            }
            #expect(try saved().kind == "notSaved")
            yogurt.nutrients.kcal = 100
            #expect(try saved().kind == "logged")
            #expect(try saved().repeated)
            #expect(try HandLog.stored(app).map(\.name) == ["Yogurt"])
        }

        /// The person is told that nothing was done, so nothing may have been: a call that wrote and then threw is a mistake in the
        /// call, and stops a debug build.
        @Test func workThatThrowsHasWrittenNothing() async {
            await #expect(processExitsWith: .failure) {
                let app = try HandLog.app()
                let moment = try HandLog.moment()
                // An error let out of here would be a failure of its own.
                _ = try? app.once(UUID().uuidString, moment) { _ throws(MacroCoreError) -> MacroReceipt in
                    _ = try app.log([HandLog.food("Eggs", 210, at: HandLog.now)], as: .foods, moment)
                    throw .storage("after the write")
                }
            }
        }

        @Test func anActionNeedsAnIdOfItsOwn() throws {
            let soup = HandLog.food("Soup", 310, at: HandLog.at(13, daysAgo: 1))
            let app = try HandLog.app([soup])
            #expect(throws: MacroCoreError.self) { try HandLog.again(app, "food", [soup.id.uuidString], action: "") }
            #expect(throws: MacroCoreError.self) { try HandLog.delete(app, [soup.id.uuidString], action: "delete") }
            #expect(try HandLog.stored(app) == [soup])
        }

        // MARK: What isn't saved

        @Test func aFailedSaveAnswersWithAProblemAndLeavesTheDay() throws {
            let soup = HandLog.food("Soup", 310, at: HandLog.at(13, daysAgo: 1))
            let app = try HandLog.app([soup])
            let before = try HandLog.day(app)
            let action = UUID().uuidString
            app.database.nextCommitFailure = .database(code: 13, message: "disk full")
            let error = #expect(throws: MacroCoreError.self) { try HandLog.again(app, "food", [soup.id.uuidString], action: action) }
            guard case .storage = error else {
                Issue.record("Expected .storage, got \(String(describing: error))")
                return
            }
            #expect(try HandLog.day(app) == before)
            // Try again sends the same action, which has no answer yet.
            #expect(try HandLog.again(app, "food", [soup.id.uuidString], action: action).kind == "logged")
            #expect(try HandLog.stored(app).count == 2)

            app.database.nextCommitFailure = .database(code: 13, message: "disk full")
            #expect(throws: MacroCoreError.self) { try HandLog.delete(app, [soup.id.uuidString]) }
            #expect(try HandLog.day(app, HandLog.yesterday).summary.kcal == 310)
        }

        @Test func aSkippedRowSaysNotSaved() throws {
            let app = try HandLog.app()
            var endless = HandLog.food("Yogurt, Greek, plain, nonfat", 100, at: HandLog.now)
            endless.nutrients.kcal = .infinity
            let one = try app.log([endless], as: .foods, try HandLog.moment())
            #expect(one.kind == "notSaved" && one.name == "Yogurt, Greek, plain, nonfat" && one.foods == 1 && one.kcal == 0 && one.undo == nil)
            #expect(one.canRetry == false, "it would be the same food")
            let all = try app.log([endless, endless], as: .meal("Lunch"), try HandLog.moment())
            #expect(all.kind == "notSaved" && all.name == nil && all.foods == 2)

            // Some of them: what was stored is counted, and out of how many.
            let some = try app.log([endless, HandLog.food("Eggs", 210, at: HandLog.now)], as: .foods, try HandLog.moment())
            #expect(some.kind == "logged" && some.name == "Eggs" && some.foods == 1 && some.unsaved == 1 && some.kcal == 210)
            #expect(some.canRetry == nil, "it was done")
            #expect(try HandLog.stored(app).map(\.name) == ["Eggs"])
            #expect(try HandLog.day(app).summary.kcal == 210)
        }

        /// Foods left out of a meal on purpose and those the store passed over are two things to say.
        @Test func whatWasLeftOutIsntWhatWasntSaved() throws {
            let app = try HandLog.app()
            let moment = try HandLog.moment()
            let eggs = HandLog.food("Eggs", 210, at: HandLog.now)
            let toast = HandLog.food("Toast", 160, at: HandLog.now)
            var endless = HandLog.food("Jam", 50, at: HandLog.now)
            endless.nutrients.kcal = .infinity
            func logged(_ foods: [FoodEntry], of: Int?) throws -> [Int?] {
                let receipt = try app.log(foods, as: .meal("Breakfast", of: of), moment)
                #expect(receipt.kind == "loggedMeal" && receipt.name == "Breakfast")
                return [receipt.foods, receipt.of, receipt.unsaved]
            }
            #expect(try logged([eggs, toast], of: nil) == [2, nil, nil])
            #expect(try logged([eggs, toast], of: 2) == [2, nil, nil], "all of it")
            #expect(try logged([eggs, toast], of: 3) == [2, 3, nil])
            #expect(try logged([eggs, endless], of: 2) == [1, nil, 1])
            #expect(try logged([eggs, endless], of: 3) == [1, 3, 1])
        }

        /// A label read wrong is held to a million of each when it's read back (`Nutrients.held`), and it has to be there to be deleted.
        @Test func aNumberNoPhoneHoldsIsStillAFood() throws {
            var label = HandLog.food("Label", 3e9, at: HandLog.at(12, 30, daysAgo: 1))
            label.micros = ["caffeine": 5e9]
            let app = try HandLog.app((2...7).map { HandLog.food("Feast", 3e9, at: HandLog.at(8, daysAgo: $0)) } + [label])
            let most = 1_000_000
            let logged = try HandLog.again(app, "food", [label.id.uuidString])
            #expect(logged.kcal == most)
            let today = try HandLog.day(app)
            #expect(today.summary.kcal == most && today.items.compactMap(\.meal).map(\.kcal) == [most])
            #expect(today.items.compactMap(\.meal).flatMap(\.foods).map(\.kcal) == [most])
            #expect(today.items.flatMap(\.chips).allSatisfy { $0.kcal == most })
            #expect(try HandLog.day(app, HandLog.yesterday).items.flatMap(\.usual).map(\.kcal) == [most])
            #expect(try app.todayJSON(nowMillis: HandLog.now, zoneID: HandLog.newYork).contains("3000000000") == false)
            #expect(try HandLog.delete(app, [today.items.compactMap(\.meal)[0].foods[0].id]).kcal == most)
        }

        /// Enough of them come to more than Kotlin's `Int` and a 32-bit phone's hold, and are said as the most they do.
        @Test func aDayPastAnyWholeNumberIsStillADay() throws {
            let app = try HandLog.app((0..<2_200).map { _ in HandLog.food("Label", 3e9, at: HandLog.at(8)) })
            let day = try HandLog.day(app)
            #expect(day.summary.kcal == 2_147_483_647 && day.items.compactMap(\.meal).map(\.kcal) == [2_147_483_647])
        }

        /// The clock was an hour fast and has been put right. What was logged by it is for later until its time comes, what's logged
        /// now is now's, and neither is lost.
        @Test func foodLoggedAfterTheClockWasSetBackIsKept() throws {
            let soup = HandLog.food("Soup", 310, at: HandLog.at(13, daysAgo: 1))
            let app = try HandLog.app([soup])
            let first = try HandLog.again(app, "food", [soup.id.uuidString])
            #expect(try HandLog.day(app).summary.planned == nil)

            // Set back, the clock has the food still to come, before anything else is written.
            let right = HandLog.now - HandLog.hour
            #expect(try HandLog.day(app, at: right).items.compactMap(\.meal).flatMap(\.foods).map(\.later) == [true])
            let second = try HandLog.again(app, "food", [soup.id.uuidString], at: right)
            #expect(second.kind == "logged" && second.status.revision == first.status.revision + 1)
            #expect(try HandLog.stored(app).dropFirst().map { $0.date.wholeMilliseconds } == [right, HandLog.now])
            let day = try HandLog.day(app, at: right)
            #expect(day.summary.kcal == 620 && day.summary.planned == 310)
            #expect(day.items.compactMap(\.meal).flatMap(\.foods).map(\.later) == [false, true])
            #expect(try HandLog.settle(app, at: right).analysis > day.analysis - 1)
            // Its Undo works by the clock as it is.
            #expect(try HandLog.undo(app, second.undo, at: right).kind == "undone")
            #expect(try HandLog.day(app, at: HandLog.now).summary.kcal == 310)
        }

        /// An edit made here loses to a later one that came from elsewhere, and says so.
        @Test func anEditOlderThanTheStoresSaysNotSaved() throws {
            let soup = HandLog.food("Soup", 310, at: HandLog.at(8))
            let app = try HandLog.app([soup])
            _ = try HandLog.day(app)
            var theirs = soup
            theirs.name = "Stew"
            theirs.updatedAt = MacroAppTests.date(HandLog.at(9, daysAgo: -1))
            try app.database.save([theirs])
            var mine = soup
            mine.nutrients.kcal = 400
            let receipt = try app.update([mine], as: .saved, try HandLog.moment())
            #expect(receipt.kind == "notSaved" && receipt.name == "Soup" && receipt.undo == nil)
            #expect(try HandLog.stored(app) == [theirs])
        }

        // MARK: The analysis

        @Test func settleFollowsTheWrites() throws {
            let soup = HandLog.food("Soup", 310, at: HandLog.at(13, daysAgo: 1))
            let app = try HandLog.app([soup])
            let before = try HandLog.settle(app)
            for _ in 1...3 { _ = try HandLog.again(app, "food", [soup.id.uuidString]) }
            let day = try HandLog.day(app)
            #expect(day.revision == before.revision + 3 && day.analysis == before.analysis, "the food shows before the analysis")
            #expect(day.summary.kcal == 930)

            let settled = try HandLog.settle(app)
            #expect(settled.analysis == before.analysis + 1 && settled.revision == before.revision + 3)
            #expect(app.analysed?.ranking.logAgain.first?.timesLogged == 4)
            #expect(try HandLog.settle(app) == settled, "nothing since")
            // One that was lost is made up for by the next status.
            _ = try HandLog.again(app, "food", [soup.id.uuidString])
            #expect(try MacroAppTests.status(app).analysis == before.analysis + 2)
        }

        /// What there is to log again is ranked for the time of day, and a visit within ten minutes of that is answered from it.
        @Test func aRankingLastsTenMinutes() throws {
            let app = try HandLog.app([HandLog.food("Soup", 310, at: HandLog.at(13, daysAgo: 1))])
            _ = try HandLog.settle(app)
            func ranked(visit: Int, at millis: Int64) throws -> Int64? {
                _ = try HandLog.day(app, visit: visit, at: millis)
                return app.analysed?.ranking.at.wholeMilliseconds
            }
            #expect(try ranked(visit: 1, at: HandLog.now) == HandLog.now)
            #expect(try ranked(visit: 2, at: HandLog.at(9, 10) - 1) == HandLog.now)
            #expect(try ranked(visit: 3, at: HandLog.at(9, 10)) == HandLog.at(9, 10))
            // A clock set back is as far off.
            #expect(try ranked(visit: 4, at: HandLog.at(8)) == HandLog.at(8))
        }

        /// The check-in a week has due is saved by `settle` as by a status, in one step.
        @Test func settleSavesWhatsDue() throws {
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            try SteadyEater.seed(app.database, today: MacroAppTests.monday.adding(days: 1))
            let tuesday = HandLog.now + MacroAppTests.day
            #expect(
                try HandLog.settle(app, at: tuesday)
                    == MacroAppStatus(onboarded: true, revision: 1, analysis: 1, today: "2026-12-15", supplements: false))
            #expect(try app.database.get(CheckIn.self, id: SteadyEater.thisWeek.id) == SteadyEater.thisWeek)
        }

        @Test func aNewDayIsAnalysedBeforeItsShown() throws {
            let soup = HandLog.food("Soup", 310, at: HandLog.at(13))
            let app = try HandLog.app([soup])
            let first = try HandLog.settle(app).analysis
            // Past midnight a tap still doesn't wait for one,
            let midnight = HandLog.at(0, 1, daysAgo: -1)
            #expect(try HandLog.again(app, "food", [soup.id.uuidString], at: midnight).status.analysis == first)
            #expect(app.analysed?.day == MacroAppTests.monday)
            // but the day it's shown on has its own targets.
            #expect(try HandLog.day(app, at: midnight).analysis == first + 1)
            #expect(app.analysed?.day == MacroAppTests.monday.adding(days: 1))
            #expect(try HandLog.settle(app, at: midnight).analysis == first + 1)
        }

        /// Food logged for later comes due with nothing written, so the screens can only tell by `analysis`.
        @Test func foodComingDueMovesTheAnalysisAlone() throws {
            let app = try HandLog.app([HandLog.food("Salmon and rice", 650, at: HandLog.at(19), logged: HandLog.at(8))])
            // From three on: then it's made again by the hour (`MacroTodayMoreTests`).
            let afternoon = try MacroAppTests.status(app, HandLog.at(15))
            #expect(try MacroAppTests.status(app, HandLog.at(18, 59)) == afternoon)
            let evening = try MacroAppTests.status(app, HandLog.at(19))
            #expect(evening.analysis == afternoon.analysis + 1 && evening.revision == afternoon.revision && evening.today == afternoon.today)
            #expect(try MacroAppTests.status(app, HandLog.at(19, 1)) == evening)
        }
    }
}
