import BridgeSupport
import Foundation
import NutritionEngine
import SystemCore
import SystemRecords
import Testing

@testable import MacroCore

extension HandLog {
    /// The logger, as Kotlin asks for it.
    static func logger(
        _ app: MacroApp, _ text: String = "", on day: String? = nil, picked: Int64? = nil, search: Bool = true, at millis: Int64 = now,
        zone: String = newYork
    ) throws -> MacroLoggerScreen {
        let request = BridgeJSON.string(MacroLoggerRequest(text: text, day: day, pickedMillis: picked, search: search))
        return try decode(app.loggerJSON(requestJSON: request, nowMillis: millis, zoneID: zone))
    }

    /// Return in the logger, or a tap on a row's +.
    static func loggerAdd(
        _ app: MacroApp, _ text: String? = nil, row: MacroLoggerRow? = nil, on day: String? = nil, picked: Int64? = nil,
        action: String = UUID().uuidString, at millis: Int64 = now, zone: String = newYork
    ) throws -> MacroReceipt {
        let request = BridgeJSON.string(MacroLoggerAdd(action: action, text: text, row: row?.id, day: day, pickedMillis: picked))
        return try decode(app.loggerAddJSON(requestJSON: request, nowMillis: millis, zoneID: zone))
    }

    static func pick(_ app: MacroApp, _ time: MacroPickedTime, at millis: Int64 = now, zone: String = newYork) throws -> MacroLoggerTime {
        try decode(app.loggerTimeJSON(requestJSON: BridgeJSON.string(time), nowMillis: millis, zoneID: zone))
    }

    /// A food at the same time on each of the days from two to six days ago.
    static func usually(_ name: String, _ kcal: Double, _ hour: Int, _ minute: Int = 0, foodID: String? = nil) -> [FoodEntry] {
        (2...6).map { food(name, kcal, at: at(hour, minute, daysAgo: $0), foodID: foodID) }
    }
}

extension MacroLoggerScreen {
    fileprivate func rows(_ kind: MacroLoggerGroupKind?) -> [MacroLoggerRow] { groups.first { $0.kind == kind?.rawValue }?.rows ?? [] }
    fileprivate var rows: [MacroLoggerRow] { groups.flatMap(\.rows) }
}

extension MacroCoreSuites {
    /// The logger's calls. What's listed for what's typed is FoodLogging's and what's usual at a time NutritionEngine's, both tested there,
    /// so these are about the day, the time, the zone and what's written.
    @Suite("Macro's logger")
    struct MacroLoggerTests {
        // MARK: Nothing typed

        @Test func nothingTypedListsTheGroupsInOrder() throws {
            let porridge = SavedMeal(
                name: "Porridge", foods: [HandLog.food("Oatmeal", 300, at: HandLog.at(8)), HandLog.food("Milk", 60, at: HandLog.at(8))])
            let eggs = HandLog.food("Eggs", 210, at: HandLog.at(9, 5, daysAgo: 1))
            let yesterday = [eggs, HandLog.food("Toast", 160, at: HandLog.at(9, 6, daysAgo: 1))]
            let app = try HandLog.app(HandLog.usually("Banana", 100, 9) + yesterday, meals: [porridge])
            let screen = try HandLog.logger(app)
            #expect(screen.groups.map(\.kind) == ["sameAs", "myMeals", "logAgain"])
            #expect(screen.groups[0].day == MacroRelativeDay(day: HandLog.yesterday, said: "yesterday") && screen.groups[1].day == nil)
            #expect(!screen.searching && !screen.noMatches && screen.completions.isEmpty && screen.quickAdd == nil && screen.tray == nil)

            let same = try #require(screen.rows(.sameAs).first)
            #expect(same.kind == "usual" && same.foods == 2 && same.kcal == 370 && same.protein == nil)
            #expect(same.timeMillis == HandLog.at(9, 5, daysAgo: 1) && same.name == SavedMeals.suggestedName(yesterday) && same.food == nil)
            let meal = try #require(screen.rows(.myMeals).first)
            #expect(meal.kind == "meal" && meal.name == "Porridge" && meal.foods == 2 && meal.kcal == 360 && meal.protein == 14)
            #expect(screen.rows.compactMap(\.meal) == [porridge.id.uuidString] && meal.meal != nil, "it opens that one's page")
            let again = try #require(screen.rows(.logAgain).first { $0.name == "Banana" })
            #expect(again.kind == "again" && again.amount == "1 serving" && again.kcal == 100 && again.protein == 4 && again.foods == nil)
            #expect(again.marker == FoodMarker.of("Banana"))
            #expect(screen.rows.allSatisfy { !$0.best } && Set(screen.rows.map(\.key)).count == screen.rows.count)
        }

        /// Favourites and own foods come from records that nothing on Android writes yet.
        @Test func anOwnFoodsGroupIsntThereWithoutOne() throws {
            let kinds = try HandLog.logger(try HandLog.app(HandLog.usually("Banana", 100, 9))).groups.map(\.kind)
            #expect(!kinds.contains("myFoods") && !kinds.contains("favorites") && !kinds.isEmpty)
            #expect(try HandLog.logger(try HandLog.app()).groups.isEmpty)
        }

        private static let breakfast = HandLog.usually("Oatmeal", 300, 8) + HandLog.usually("Raisins", 50, 8)
        private static let lunch = HandLog.usually("Burrito", 700, 12) + HandLog.usually("Salsa", 20, 12)
        private static let dinner = HandLog.usually("Salmon", 500, 21) + HandLog.usually("Yams", 180, 21)

        /// Lunch for noon, even when it's caught up at nine in the evening.
        @Test func theSuggestionsFollowTheTime() throws {
            let app = try HandLog.app(Self.breakfast + Self.lunch + Self.dinner)
            let evening = HandLog.at(21)
            let now = try HandLog.logger(app, at: evening)
            #expect(now.groups.map(\.kind) == ["sameAs", "logAgain"] && now.rows(.logAgain).first?.name == "Salmon")
            #expect(now.time.kind == "now" && now.time.millis == evening)

            let noon = try HandLog.logger(app, picked: HandLog.at(12), at: evening)
            #expect(noon.groups.map(\.kind) == ["sameAs", "logAgainFor"] && noon.rows(.logAgainFor).first?.name == "Burrito")
            #expect(noon.rows(.sameAs).map(\.kcal) == [720] && noon.time.millis == HandLog.at(12))

            // On another day it's this time of day there.
            let there = try HandLog.logger(app, on: HandLog.yesterday, at: HandLog.at(8, 10))
            #expect(there.rows(.logAgainFor).first?.name == "Oatmeal" && there.time.millis == HandLog.at(8, 10, daysAgo: 1))
            #expect(there.day == MacroRelativeDay(day: HandLog.yesterday, said: "yesterday"))
        }

        /// What was usual then has gone in, so it isn't offered any more.
        @Test func aLogIsFollowedAtOnce() throws {
            let app = try HandLog.app(Self.lunch)
            for picked in [nil, HandLog.at(12, 5)] {
                let usual = try #require(try HandLog.logger(app, picked: picked, at: HandLog.at(12, 10)).rows(.sameAs).first)
                let receipt = try HandLog.loggerAdd(app, row: usual, picked: picked, at: HandLog.at(12, 10))
                #expect(receipt.kind == "loggedAgain" && receipt.kcal == 720)
                #expect(try HandLog.logger(app, picked: picked, at: HandLog.at(12, 10)).rows(.sameAs).isEmpty)
                _ = try HandLog.undo(app, receipt.undo, at: HandLog.at(12, 10))
                #expect(try HandLog.logger(app, picked: picked, at: HandLog.at(12, 10)).rows(.sameAs).count == 1)
            }
        }

        /// What's worth logging again is the last analysis's. The screen asks right after a write, and once more when `settle` has made
        /// the next one, with nothing written since.
        @Test func aSettledWriteIsOffered() throws {
            let app = try HandLog.app(HandLog.usually("Oatmeal", 300, 9))
            let names = { try HandLog.logger(app).rows(.logAgain).map(\.name) }
            #expect(try names() == ["Oatmeal"])
            try app.put([HandLog.food("Kiwi", 60, at: HandLog.now)], try HandLog.moment())
            _ = try names()
            _ = try HandLog.settle(app)
            #expect(try names().contains("Kiwi"))
        }

        /// New, by another name and deleted, with nothing typed and found by its name.
        @Test func aSettledMealIsOffered() throws {
            let app = try HandLog.app()
            let foods = [HandLog.food("Oatmeal", 300, at: HandLog.at(8))]
            var meal = SavedMeal(name: "Porridge", foods: foods, updatedAt: HandLog.MacroAppTests.date(HandLog.now))
            let rows = { try [HandLog.logger(app), HandLog.logger(app, "porridge", search: false), HandLog.logger(app, "oats", search: false)] }
            let names = { try rows().map { $0.rows.filter { $0.kind == "meal" }.map(\.name) } }
            #expect(try names() == [[], [], []])

            try app.put([meal], try HandLog.moment())
            _ = try names()
            _ = try HandLog.settle(app)
            #expect(try names() == [["Porridge"], ["Porridge"], []])

            (meal.name, meal.updatedAt) = ("Overnight oats", HandLog.MacroAppTests.date(HandLog.at(9, 1)))
            try app.put([meal], try HandLog.moment(HandLog.at(9, 1)))
            _ = try names()
            _ = try HandLog.settle(app)
            #expect(try names() == [["Overnight oats"], [], ["Overnight oats"]])

            _ = try app.delete(SavedMeal.self, ids: [meal.id], try HandLog.moment(HandLog.at(9, 2)))
            _ = try names()
            _ = try HandLog.settle(app)
            #expect(try names() == [[], [], []])
        }

        /// The same day on screen, with nothing written and the clock hardly moved: once it's yesterday, and once the phone is in Los Angeles.
        @Test func whatsOfferedIsForTheDayAndTheZoneItIs() throws {
            let night = try HandLog.app(HandLog.usually("Salad", 300, 23, 55))
            let before = try HandLog.logger(night, on: HandLog.today, at: HandLog.at(23, 58))
            let after = try HandLog.logger(night, on: HandLog.today, at: HandLog.at(24, 3))
            let other = try HandLog.logger(try HandLog.app(HandLog.usually("Salad", 300, 23, 55)), on: HandLog.today, at: HandLog.at(24, 3))
            #expect(before.groups.map(\.kind) != after.groups.map(\.kind) && after.groups.map(\.kind) == other.groups.map(\.kind))

            let west = "America/Los_Angeles"
            let early = try HandLog.app(HandLog.usually("Toast", 300, 1))
            let here = try HandLog.logger(early, on: HandLog.yesterday).usualTimes
            let there = try HandLog.logger(early, on: HandLog.yesterday, zone: west).usualTimes
            let asked = try HandLog.logger(try HandLog.app(HandLog.usually("Toast", 300, 1)), on: HandLog.yesterday, zone: west).usualTimes
            #expect(!there.isEmpty && here != there && there == asked)
        }

        /// The logger stays open from breakfast to lunch.
        @Test func anHourLaterTheSuggestionsAreOthers() throws {
            let app = try HandLog.app(Self.breakfast + Self.lunch)
            for (day, kind) in [(nil, MacroLoggerGroupKind.logAgain), (HandLog.yesterday, .logAgainFor)] {
                #expect(try HandLog.logger(app, on: day, at: HandLog.at(8)).rows(kind).first?.name == "Oatmeal")
                #expect(try HandLog.logger(app, on: day, at: HandLog.at(12)).rows(kind).first?.name == "Burrito")
            }
        }

        /// They're as old as the ranking they're made of, which was the analysis's at nine and not the logger's as it opened.
        @Test func whatsWorthLoggingAgainIsNeverOverTenMinutesOld() throws {
            let app = try HandLog.app(HandLog.usually("Oatmeal", 300, 8, 45) + HandLog.usually("Banana", 105, 9, 45))
            _ = try HandLog.settle(app)
            let first = { try HandLog.logger(app, at: HandLog.at(9, $0)).rows(.logAgain).first?.name }
            #expect(try first(9) == "Oatmeal" && first(18) == "Banana")
        }

        /// With nothing picked on either and nothing written in between.
        @Test func anotherDaysSuggestionsAreItsOwn() throws {
            let app = try HandLog.app(Self.breakfast + Self.lunch)
            for (day, kind) in [(nil, "logAgain"), (HandLog.yesterday, "logAgainFor"), (nil, "logAgain")] {
                #expect(try HandLog.logger(app, on: day).groups.last?.kind == kind)
            }
        }

        /// A row opens the amount of a food the catalog has. Another is logged as it was, or not at all.
        @Test func onlyACatalogsFoodOpens() throws {
            let app = try HandLog.app([HandLog.yogurt(170, at: HandLog.at(9, daysAgo: 1))] + HandLog.usually("Banana", 100, 9), catalog: HandLog.usda)
            let again = try HandLog.logger(app).rows(.logAgain)
            #expect(again.first { $0.name != "Banana" }?.food == "usda:170903")
            #expect(try #require(again.first { $0.name == "Banana" }).food == nil)
            #expect(try HandLog.logger(app, "greek yog").rows(nil).first?.food == "usda:170903")
        }

        // MARK: Something typed

        @Test func theAmountTypedIsLogged() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            let screen = try HandLog.logger(app, "chick breast 200")
            let best = try #require(screen.groups.first?.rows.first)
            #expect(screen.groups.map(\.kind) == [nil] && best.kind == "food" && best.best && best.amount == "200 g")
            #expect(screen.rows.count > 3 && screen.rows.count <= 60 && screen.rows.count { $0.best } == 1)
            #expect(best.name == FoodLabel.spoken(best.fullName).short && best.rest == FoodLabel.spoken(best.fullName).rest)
            #expect(screen.header.after == screen.header.now + best.kcal, "without a calorie target it says what's logged")

            let receipt = try HandLog.loggerAdd(app, row: best)
            let food = try #require(try HandLog.stored(app).first)
            #expect(receipt.kind == "logged" && receipt.kcal == best.kcal && receipt.undo != nil)
            #expect(food.name == best.fullName && food.foodID == best.food && food.grams == 200 && food.source == .search)
            #expect(food.date.wholeMilliseconds == HandLog.now && food.day.iso == HandLog.today)
        }

        /// The row says what its + logs, whatever has been logged since.
        @Test func aRowLogsWhatItSaid() throws {
            let app = try HandLog.app([HandLog.yogurt(170, at: HandLog.at(8, daysAgo: 1))], catalog: HandLog.usda)
            let row = try #require(try HandLog.logger(app, "greek yog").rows.first)
            #expect(row.amount == "170 g" && row.kcal == 124)
            let again = try #require(try HandLog.logger(app).rows(.logAgain).first)
            _ = try HandLog.loggerAdd(app, "greek yog 300")
            #expect(try HandLog.logger(app, "greek yog").rows.first?.amount == "300 g")
            #expect(try HandLog.loggerAdd(app, row: row).kcal == 124 && HandLog.loggerAdd(app, row: again).kcal == 124)
        }

        @Test func returnLogsTheBestMatch() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            let searches = Searches(of: app)
            // Pressed before the search has answered: it's searched for then.
            let receipt = try HandLog.loggerAdd(app, "2 eggs")
            #expect(receipt.kind == "logged" && receipt.kcal > 0 && searches.words == ["eggs"])
            let egg = try #require(try HandLog.stored(app).first)
            #expect(try HandLog.logger(app, "2 eggs", search: false).rows.first?.fullName == egg.name && searches.words == ["eggs"])
            #expect(egg.count == 2 && egg.source == .search)
        }

        @Test func returnOnCaloriesIsAQuickAdd() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            let screen = try HandLog.logger(app, "coffee 120 cal")
            let row = try #require(screen.rows.first)
            #expect(row.kind == "quickAdd" && row.best && row.kcal == 120 && row.amount == nil && row.food == nil && row.marker == nil)
            #expect(screen.quickAdd == MacroQuickAddDraft(name: "Coffee", kcal: "120") && screen.completions.isEmpty)
            #expect(screen.rows.dropFirst().allSatisfy { !$0.best } && screen.header.after == 120)
            #expect(row.name == "Quick add" && row.fullName == "Coffee", "the name it has in the log")
            let alone = try HandLog.logger(app, "1200.5 kcal")
            #expect(alone.quickAdd == MacroQuickAddDraft(name: "", kcal: "1200.5") && alone.rows.first?.fullName == "Quick add")

            #expect(try HandLog.loggerAdd(app, "coffee 120 cal").kcal == 120 && HandLog.loggerAdd(app, row: row).kcal == 120)
            let foods = try HandLog.stored(app)
            #expect(foods.map(\.name) == ["Coffee", "Coffee"] && foods.map(\.source) == [.quickAdd, .quickAdd])
        }

        /// As the iPhone's logger reads it, a food's picture is its name.
        @Test(arguments: ["\u{1F34C}": "banana", "\u{1F95A}": "egg", "\u{2615}": "coffee", "\u{2615}\u{FE0F}": "coffee"])
        func aFoodsPictureAloneIsItsName(_ picture: String, _ name: String) throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            #expect(try HandLog.logger(app, picture, search: false).searching)
            let screen = try HandLog.logger(app, picture)
            let best = try #require(screen.rows.first)
            let named = try HandLog.logger(app, name)
            #expect(best.best && !screen.noMatches && screen.rows.map(\.key) == named.rows.map(\.key))
            #expect(try HandLog.loggerAdd(app, picture).kcal == best.kcal && HandLog.stored(app).map(\.name) == [best.fullName])
        }

        /// A chair's is no food's, and it isn't searched for.
        @Test func anotherPictureFindsNothing() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            let searches = Searches(of: app)
            let screen = try HandLog.logger(app, "\u{1FA91}", search: false)
            #expect(screen.noMatches && !screen.searching && searches.words.isEmpty)
        }

        @Test func returnWithNoMatchLogsNothing() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            #expect(try HandLog.logger(app, "flurbx", search: false).noMatches == false, "not until it's been searched for")
            let screen = try HandLog.logger(app, "flurbx")
            #expect(screen.noMatches && screen.groups.isEmpty && !screen.searching && screen.header.after == nil)
            for typed in ["flurbx", "", "  "] { #expect(try HandLog.loggerAdd(app, typed).kind == "nothing") }
            #expect(try HandLog.stored(app).isEmpty)
        }

        @Test func aSavedMealIsFoundByItsName() throws {
            let bread = HandLog.food("Bread", 160, at: HandLog.at(8))
            let toast = SavedMeal(name: "Toast and eggs", foods: [bread, HandLog.food("Egg", 90, at: HandLog.at(8))])
            let app = try HandLog.app(meals: [toast], catalog: HandLog.usda)
            #expect(try HandLog.logger(app, "toast").groups.map(\.kind) == ["foods", "myMeals"], "the foods next to the field")
            let first = try HandLog.logger(app, "toast and", search: false)
            let row = try #require(first.rows(.myMeals).first)
            #expect(first.searching && !row.best && row.key == "meal.\(toast.id)")
            let receipt = try HandLog.loggerAdd(app, row: row, picked: HandLog.at(7, 30))
            #expect(receipt.kind == "loggedMeal" && receipt.name == "Toast and eggs" && receipt.foods == 2)
            let foods = try HandLog.stored(app)
            #expect(foods.map(\.name) == ["Bread", "Egg"] && foods.map(\.source) == [.recipe, .recipe])
            #expect(foods.map { $0.date.wholeMilliseconds } == [HandLog.at(7, 30), HandLog.at(7, 30) + 1_000])
        }

        // MARK: The search

        /// At once with the person's own foods, in the order they have once the catalog has answered, so that a row doesn't move when it does.
        @Test func theirOwnFoodsAnswerFirst() throws {
            let greek = (1...3).map { HandLog.yogurt(170, at: HandLog.at(8, daysAgo: $0)) }
            let whole = HandLog.food("Yogurt, plain, whole milk", 60, at: HandLog.at(8, daysAgo: 4), foodID: "usda:171284")
            let app = try HandLog.app(greek + [whole], catalog: HandLog.usda)
            let searches = Searches(of: app)
            let first = try HandLog.logger(app, "yogurt", search: false)
            #expect(first.searching && searches.words.isEmpty && !first.rows.isEmpty)
            let second = try HandLog.logger(app, "yogurt")
            #expect(!second.searching && searches.words == ["yogurt"] && second.rows.count > first.rows.count)
            #expect(second.rows.map(\.key).starts(with: first.rows.map(\.key)) && second.rows.map(\.id) != first.rows.map(\.id))

            // Typed on and gone back, it's known. Released, it's found again.
            _ = try HandLog.logger(app, "yogurt 200", search: false)
            #expect(try !HandLog.logger(app, "yogurt", search: false).searching && searches.words == ["yogurt"])
            app.releaseMemory()
            #expect(try HandLog.logger(app, "yogurt", search: false).searching)
            #expect(try HandLog.logger(app, "yogurt").rows.map(\.key) == second.rows.map(\.key) && searches.words.count == 2)
        }

        /// From further down the list, it's one of their own from then on.
        @Test func aFoodLoggedIsFirstTheNextTime() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            let before = try HandLog.logger(app, "yogurt").rows
            let other = try #require(before.last)
            #expect(other.food != before.first?.food)
            _ = try HandLog.loggerAdd(app, row: other)
            #expect(try HandLog.logger(app, "yogurt").rows.first?.food == other.food)
        }

        /// The composer has a few foods for the same words, in an order of its own.
        @Test func theComposersAnswersAreItsOwn() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            let searches = Searches(of: app)
            _ = try HandLog.compose(app, "chicken")
            #expect(try HandLog.logger(app, "chicken", search: false).searching)
            #expect(try HandLog.logger(app, "chicken").rows.count > 12 && HandLog.compose(app, "chicken").matches.count == 3)
            #expect(searches.words == ["chicken", "chicken"])
        }

        @Test func whatsTypedMayGoOnToAFoodsName() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            let words = try HandLog.logger(app, "chick").completions
            // As many as iOS has room for, of all there are.
            #expect(words.count == 5 && words.allSatisfy { $0.lowercased().contains("chick") })
        }

        /// A page pasted into the field is no food's name.
        @Test func aPageOfTextIsntSearchedFor() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            let searches = Searches(of: app)
            let page = String(repeating: "eggs and toast ", count: 200)
            let screen = try HandLog.logger(app, page)
            #expect(screen.noMatches && !screen.searching && screen.text == page && screen.completions.isEmpty)
            #expect(try HandLog.loggerAdd(app, page).kind == "nothing" && searches.words.isEmpty)
        }

        /// A line pasted without its spaces. Looking for a word that long would take the better part of a minute of the one thread.
        @Test(.timeLimit(.minutes(1))) func anEndlessWordIsntSearchedFor() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            let searches = Searches(of: app)
            let endless = String(repeating: "\u{9BAD}\u{9C7C}\u{7096}\u{8C46}", count: 100)
            let screen = try HandLog.logger(app, endless, search: false)
            #expect(screen.noMatches && !screen.searching && screen.groups.isEmpty)
            #expect(try HandLog.loggerAdd(app, endless).kind == "nothing" && searches.words.isEmpty)
        }

        // MARK: The time

        @Test func theTimeSaysWhatItIs() throws {
            let app = try HandLog.app()
            let now = try HandLog.logger(app)
            #expect(now.time == MacroLoggerTime(kind: "now", millis: HandLog.now, day: .init(day: HandLog.today, said: "today"), away: false))
            #expect(now.recent == [30, 60, 120] && !now.clockShows && now.usualTimes.isEmpty)

            let ago = try HandLog.pick(app, MacroPickedTime(ago: 60))
            #expect(ago.kind == "ago" && ago.minutes == 60 && ago.millis == HandLog.at(8))
            #expect(try HandLog.pick(app, MacroPickedTime(day: HandLog.today, ago: 60)) == ago)
            let screen = try HandLog.logger(app, picked: ago.millis)
            #expect(screen.time == ago && !screen.clockShows)
            // Left open, it's that time still, and no longer an hour ago.
            let later = try HandLog.logger(app, picked: ago.millis, at: HandLog.at(9, 20))
            #expect(later.time.kind == "at" && later.time.minutes == nil && later.time.millis == HandLog.at(8) && later.clockShows)

            // Later today is later today.
            #expect(try HandLog.pick(app, MacroPickedTime(hour: 19, minute: 30)).millis == HandLog.at(19, 30))
            // The words go into the log, which has nothing in it of what was picked.
            for (time, words) in [
                (MacroPickedTime(ago: 45), "That long ago isn't offered for that day"),
                (MacroPickedTime(day: HandLog.yesterday, ago: 30), "That long ago isn't offered for that day"),
                (MacroPickedTime(hour: 24, minute: 0), "Not a time of day"), (MacroPickedTime(hour: 9, minute: 60), "Not a time of day"),
                (MacroPickedTime(hour: 9), "A time picked is one on the clock or a while ago"),
                (MacroPickedTime(), "A time picked is one on the clock or a while ago"),
                (MacroPickedTime(hour: 9, minute: 0, ago: 30), "A time picked is one on the clock or a while ago"),
            ] { #expect(throws: MacroCoreError.invalidRequest(words)) { try HandLog.pick(app, time) } }
        }

        @Test func halfPastElevenPickedAfterMidnightIsLastNight() throws {
            let app = try HandLog.app()
            let night = HandLog.at(24, 10)
            let picked = try HandLog.pick(app, MacroPickedTime(hour: 23, minute: 30), at: night)
            #expect(picked.kind == "onDay" && picked.away && picked.millis == HandLog.at(23, 30))
            #expect(picked.day == MacroRelativeDay(day: HandLog.today, said: "yesterday"))
            #expect(try HandLog.logger(app, picked: picked.millis, at: night).clockShows)
            _ = try HandLog.loggerAdd(app, "300 kcal", picked: picked.millis, at: night)
            #expect(try HandLog.stored(app).map(\.day.iso) == [HandLog.today])

            // On that day's own page it's that day's, whatever the clock says.
            let there = try HandLog.pick(app, MacroPickedTime(day: HandLog.today, hour: 23, minute: 30), at: night)
            #expect(there.millis == HandLog.at(23, 30) && !there.away && there.kind == "onDay")
            // So it is on a day still to come, as the one on screen is once the phone's clock has been set back.
            let ahead = try HandLog.pick(app, MacroPickedTime(day: "2026-12-15", hour: 9, minute: 30))
            #expect(ahead.millis == HandLog.at(33, 30) && !ahead.away)
        }

        /// The day and the time are the phone's, whichever zone this process is in.
        @Test(arguments: [HandLog.newYork, "Pacific/Auckland"]) func theClockIsThePhones(_ zone: String) throws {
            let app = try HandLog.app()
            let moment = try HandLog.moment(zone: zone)
            let there = moment.today.adding(days: -2)
            let picked = try HandLog.pick(app, MacroPickedTime(day: there.iso, hour: 0, minute: 5), zone: zone)
            #expect(picked.millis == there.at(hour: 0, minute: 5, calendar: moment.calendar).wholeMilliseconds && picked.day.day == there.iso)
            _ = try HandLog.loggerAdd(app, "300 kcal", on: there.iso, picked: picked.millis, zone: zone)
            _ = try HandLog.loggerAdd(app, "200 kcal", on: there.iso, zone: zone)
            #expect(try HandLog.stored(app).map(\.day) == [there, there])
        }

        /// Sixty-two foods a second apart from a minute to midnight, by the phone's clock too.
        @Test(arguments: [HandLog.newYork, "Pacific/Auckland"], ["usual", "meal"])
        func aLongMealAsTheDayEndsIsAllThatDays(zone: String, kind: String) throws {
            let (foods, late) = try HandLog.longLateMeals(zone: zone)
            // Saved, it's among the meals and not offered as the same as another day's.
            let app = try HandLog.app(foods, meals: kind == "meal" ? [SavedMeal(name: "Feast", foods: Array(foods.prefix(62)))] : [])
            let screen = try HandLog.logger(app, at: late.now.wholeMilliseconds, zone: zone)
            let row = try #require(screen.groups.flatMap(\.rows).first { $0.kind == kind })
            #expect(try HandLog.loggerAdd(app, row: row, at: late.now.wholeMilliseconds, zone: zone).foods == 62)
            let known = Set(foods.map(\.id))
            let logged = try HandLog.stored(app).filter { !known.contains($0.id) }
            #expect(logged.allSatisfy { $0.day == late.today } && Set(logged.map(\.date)).count == 62)
        }

        @Test func anotherDaysUsualTimesAreOffered() throws {
            let app = try HandLog.app(HandLog.usually("Oatmeal", 300, 8) + HandLog.usually("Burrito", 700, 12) + HandLog.usually("Salmon", 500, 19))
            let there = try HandLog.logger(app, on: HandLog.yesterday)
            #expect(there.usualTimes == [8, 12, 19].map { HandLog.at($0, daysAgo: 1) } && there.recent.isEmpty)
            #expect(there.time.kind == "onDay" && !there.time.away && there.clockShows, "this time of day there, which no chip says")
            #expect(try !HandLog.logger(app, on: HandLog.yesterday, picked: there.usualTimes[1]).clockShows)
            // Today's are up to now, for the clock's page alone.
            let today = try HandLog.logger(app, at: HandLog.at(12, 30))
            #expect(today.usualTimes == [HandLog.at(8), HandLog.at(12)])
            #expect(try HandLog.logger(app, picked: today.usualTimes[0], at: HandLog.at(12, 30)).clockShows)
        }

        // MARK: The meal so far

        @Test func aFoodAddedJoinsTheTray() throws {
            let app = try HandLog.app()
            #expect(try HandLog.logger(app).tray == nil)
            _ = try HandLog.loggerAdd(app, "eggs 210 kcal")
            _ = try HandLog.loggerAdd(app, "toast 160 kcal", at: HandLog.at(9, 5))
            let tray = try #require(try HandLog.logger(app, at: HandLog.at(9, 6)).tray)
            #expect(tray.name == nil && tray.startMillis == HandLog.now && tray.names == ["Eggs", "Toast"] && tray.kcal == 370)
            // At another time it's another meal's.
            #expect(try HandLog.logger(app, picked: HandLog.at(7), at: HandLog.at(9, 6)).tray == nil)
            #expect(try HandLog.logger(app, on: HandLog.yesterday, at: HandLog.at(9, 6)).tray == nil)
        }

        /// Last night's, on that day's page and on today's.
        @Test func theTrayIsOfTheDayItLogsOn() throws {
            let app = try HandLog.app([HandLog.food("Pizza", 900, at: HandLog.at(23, 20))])
            let (late, night) = (HandLog.at(23, 30), HandLog.at(24, 10))
            for day in [nil, HandLog.today] { #expect(try HandLog.logger(app, on: day, picked: late, at: night).tray?.names == ["Pizza"]) }
            #expect(try HandLog.logger(app, at: night).tray == nil)
        }

        @Test func aSavedMealsTrayHasItsName() throws {
            let bread = HandLog.food("Bread, whole-wheat, toasted", 160, at: HandLog.at(8, 50))
            let eggs = HandLog.food("Eggs", 210, at: HandLog.at(8, 55))
            let app = try HandLog.app([bread, eggs], meals: [SavedMeal(name: "Toast and eggs", foods: [bread, eggs])])
            let tray = try #require(try HandLog.logger(app).tray)
            #expect(tray.name == "Toast and eggs" && tray.names == ["Bread", "Eggs"] && tray.fullNames == [bread.name, eggs.name])
        }

        // MARK: A tap

        @Test func theHeaderIsForTheDayOnScreen() throws {
            let app = try HandLog.app([HandLog.food("Eggs", 210, at: HandLog.at(8)), HandLog.food("Pizza", 900, at: HandLog.at(19, daysAgo: 1))])
            #expect(try HandLog.logger(app, "90 kcal").header.after == 300)
            #expect(try HandLog.logger(app, "90 kcal", on: HandLog.yesterday).header.after == 990)
        }

        /// The day it was, eaten again whole, at the time picked.
        @Test func aUsualMomentIsLoggedWhole() throws {
            let app = try HandLog.app([
                HandLog.food("Eggs", 210, at: HandLog.at(12, 5, daysAgo: 1)), HandLog.food("Toast", 160, at: HandLog.at(12, 6, daysAgo: 1)),
            ])
            let row = try #require(try HandLog.logger(app, picked: HandLog.at(12)).rows(.sameAs).first)
            let receipt = try HandLog.loggerAdd(app, row: row, picked: HandLog.at(12), at: HandLog.at(13))
            #expect(receipt.kind == "loggedAgain" && receipt.foods == 2 && receipt.kcal == 370)
            let foods = try HandLog.stored(app).suffix(2)
            #expect(foods.map(\.name) == ["Eggs", "Toast"] && foods.map(\.source) == [.copied, .copied])
            #expect(foods.map { $0.date.wholeMilliseconds } == [HandLog.at(12), HandLog.at(12) + 1_000])
        }

        @Test func whatsGoneIsTooLate() throws {
            let toast = SavedMeal(name: "Toast", foods: [HandLog.food("Bread", 160, at: HandLog.at(8))])
            let app = try HandLog.app(meals: [toast])
            let meal = try #require(try HandLog.logger(app).rows(.myMeals).first)
            _ = try app.delete(SavedMeal.self, ids: [toast.id], try HandLog.moment())
            #expect(try HandLog.loggerAdd(app, row: meal).kind == "tooLate")

            // A row of sixteen answers ago is still on hand; one before that isn't, and no other answer's row is taken for it.
            let row = try #require(try HandLog.logger(app, "300 kcal").rows.first)
            for _ in 1...15 { _ = try HandLog.logger(app, "200 kcal") }
            #expect(try HandLog.loggerAdd(app, row: row).kcal == 300)
            _ = try HandLog.logger(app, "200 kcal")
            #expect(try HandLog.loggerAdd(app, row: row).kind == "tooLate")
            for id in ["", "row", "/0", String(row.id.dropLast()) + "9"] {
                var other = row
                other.id = id
                #expect(try HandLog.loggerAdd(app, row: other).kind == "tooLate")
            }
            #expect(try HandLog.stored(app).count == 1)
        }

        /// The same foods at the same time on the same day, though it's another day by then and the amount usually eaten is another.
        @Test func aTapThatFailedIsLoggedAsItWas() throws {
            let app = try HandLog.app([HandLog.yogurt(170, at: HandLog.at(8, daysAgo: 1))], catalog: HandLog.usda)
            let action = UUID().uuidString
            HandLog.failNextSave(app)
            #expect(throws: MacroCoreError.self) { try HandLog.loggerAdd(app, "greek yog", action: action) }
            _ = try HandLog.loggerAdd(app, "greek yog 300")
            // It's one tap's: for anything else it's refused, whichever call it's sent to.
            #expect(throws: MacroCoreError.self) { try HandLog.loggerAdd(app, "toast", action: action) }
            #expect(throws: MacroCoreError.self) { try HandLog.send(app, "greek yog", action: action) }
            let receipt = try HandLog.loggerAdd(app, "greek yog", action: action, at: HandLog.at(24, 30))
            #expect(receipt.kcal == 124 && !receipt.repeated)
            #expect(try HandLog.loggerAdd(app, "greek yog", action: action, at: HandLog.at(24, 30)).repeated)
            let foods = try HandLog.stored(app).filter { $0.day.iso == HandLog.today }
            #expect(foods.count == 2 && foods.allSatisfy { $0.date.wholeMilliseconds == HandLog.now } && app.failedTaps[action] == nil)
        }

        /// Return and a row are two taps, and one is always one of them.
        @Test func aTapIsReturnsOrARows() throws {
            let app = try HandLog.app()
            let row = try #require(try HandLog.logger(app, "300 kcal").rows.first)
            #expect(throws: MacroCoreError.self) { try HandLog.loggerAdd(app, "300 kcal", row: row) }
            #expect(throws: MacroCoreError.self) { try HandLog.loggerAdd(app) }
            #expect(throws: MacroCoreError.self) { try HandLog.loggerAdd(app, "300 kcal", on: "yesterday") }
            #expect(throws: MacroCoreError.self) { try HandLog.loggerAdd(app, "300 kcal", action: "return") }
            #expect(try HandLog.stored(app).isEmpty)
        }
    }
}
