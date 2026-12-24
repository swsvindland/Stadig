import BridgeSupport
import Foundation
import NutritionEngine
import SystemCore
import SystemRecords
import Testing

@testable import MacroCore

extension MacroCoreSuites {
    /// The composer's calls: what's typed as it would be logged, and logging it. How words are read is NutritionEngine's and what they
    /// come to FoodLogging's, both tested there, so these are about the day, the zone, what's written and what stays in the field.
    @Suite("Macro's composer")
    struct MacroComposerTests {
        /// A coach's 2,100 kcal, with 180 g protein, 210 g carbs and 60 g fat.
        private func coach(_ app: MacroApp) throws {
            let moment = try HandLog.moment()
            let analysis = try #require(app.analysed(at: moment).analysed.analysis)
            var own = OwnTargets.record(MacroTargets.grams(protein: 180, carbs: 210, fat: 60), analysis, today: moment.today)
            own.updatedAt = moment.now
            try app.put([own], moment)
        }

        // MARK: What's typed

        @Test func theHeaderSaysWhatsLeftNowAndAfterIt() throws {
            // 500 kcal eaten and 400 for later: 36 g protein, 72 g carbs and 27 g fat.
            let app = try HandLog.app([
                HandLog.food("Oatmeal", 500, at: HandLog.at(8)), HandLog.food("Soup", 400, at: HandLog.at(19), logged: HandLog.at(8)),
            ])
            try coach(app)
            let idle = try HandLog.compose(app, "").header
            #expect(idle == MacroTypingHeader(reading: "left", now: 1_200, fraction: 900.0 / 2_100, protein: 144, carbs: 138, fat: 33))
            let typing = try HandLog.compose(app, "300 kcal, 200 kcal").header
            #expect(typing.now == 1_200 && typing.after == 700 && typing.fraction == 1_400.0 / 2_100)
            #expect(typing.protein == 144, "calories typed have no macros")
            let over = try HandLog.compose(app, "5000 kcal").header
            #expect(over.after == -3_800 && over.fraction == 1)
        }

        @Test func aMacroIsNeverLeftBelowNothing() throws {
            let app = try HandLog.app([HandLog.food("Chicken", 5_000, at: HandLog.at(8))])
            try coach(app)
            let header = try HandLog.compose(app, "").header
            #expect(header.now == -2_900 && header.protein == 0 && header.carbs == 0 && header.fat == 0 && header.fraction == 1)
        }

        /// The assessment has no calorie target, and its protein one is said.
        @Test func withNoCalorieTargetItSaysWhatsLogged() throws {
            let app = try HandLog.app([HandLog.food("Oatmeal", 500, at: HandLog.at(8))])
            let header = try HandLog.compose(app, "90 kcal").header
            #expect(header.reading == "logged" && header.now == 500 && header.after == 590 && header.fraction == nil)
            #expect(header.protein != nil && header.carbs == nil && header.fat == nil)
        }

        @Test func theHeaderIsForTheDayItLogsTo() throws {
            let app = try HandLog.app([
                HandLog.food("Oatmeal", 500, at: HandLog.at(8)), HandLog.food("Soup", 310, at: HandLog.at(13, daysAgo: 1)),
            ])
            #expect(try HandLog.compose(app, "").header.now == 500)
            #expect(try HandLog.compose(app, "", on: HandLog.yesterday).header.now == 310)
            #expect(throws: MacroCoreError.self) { try HandLog.compose(app, "", on: "yesterday") }
        }

        @Test func theFoodsBeforeAreSaidAsTheyllBeLogged() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            let screen = try HandLog.compose(app, "2 eggs, flurbx, 300 kcal, toast")
            try #require(screen.earlier.count == 3)
            let eggs = screen.earlier[0]
            #expect(eggs.text == "2 eggs" && eggs.name == FoodLabel.title("Egg, whole, cooked, fried") && eggs.amount == "2 large · 92 g")
            #expect(eggs.marker == FoodMarker.of("Egg, whole, cooked, fried") && eggs.kcal == 180 && !eggs.unmatched)
            #expect(screen.earlier[1] == MacroComposerPart(text: "flurbx", unmatched: true))
            #expect(screen.earlier[2] == MacroComposerPart(text: "300 kcal", kcal: 300, unmatched: false))
            #expect(screen.matches[0].id == "usda:172687" && screen.foods == 3, "the words nothing was found for aren't logged")
            #expect(screen.header.after == 569)

            // Not searched for yet, they're only words.
            let first = try HandLog.compose(try HandLog.app(catalog: HandLog.usda), "2 eggs, 300 kcal", search: false)
            #expect(first.searching && first.earlier == [MacroComposerPart(text: "2 eggs", unmatched: false)] && first.foods == 1)
        }

        @Test func wordsNothingIsFoundForSaySo() throws {
            let screen = try HandLog.compose(try HandLog.app(catalog: HandLog.usda), "flurbx")
            #expect(screen.matches == [MacroMatch(id: "unmatched", kind: "unmatched", name: "flurbx", kcal: 0, protein: 0)])
            #expect(screen.foods == 0 && screen.header.after == nil && !screen.searching)
        }

        @Test func theNextFoodStillToComeLogsTheOnesBefore() throws {
            let screen = try HandLog.compose(try HandLog.app(), "300 kcal, ")
            #expect(screen.matches.isEmpty && screen.earlier.map(\.kcal) == [300] && screen.foods == 1)
        }

        // MARK: Return

        @Test func returnLogsEveryPart() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            let logged = try HandLog.send(app, "2 eggs, toast, 300 kcal")
            let receipt = try #require(logged.receipt)
            #expect(receipt.kind == "logged" && receipt.foods == 3 && receipt.name == nil && receipt.kcal == 569)
            #expect(logged.keeping.isEmpty && logged.find == nil)

            // A second apart in the order typed, and closed up to now so that none of them is food for later.
            let foods = try HandLog.stored(app)
            #expect(foods.map(\.name) == ["Egg, whole, cooked, fried", "Bread, wheat, toasted", "Quick add"])
            #expect(foods.map(\.source) == [.search, .search, .quickAdd])
            #expect(foods.map { $0.date.wholeMilliseconds } == [2_000, 1_000, 0].map { HandLog.now - $0 })
            #expect(foods.allSatisfy { $0.day.iso == HandLog.today && $0.updatedAt.wholeMilliseconds == HandLog.now && $0.loggedAt == nil })
            #expect(foods[0].foodID == "usda:173423" && foods[0].count == 2 && foods[0].grams == 92)

            #expect(try HandLog.undo(app, receipt.undo).kind == "undone")
            #expect(try HandLog.stored(app).isEmpty, "one Undo takes back all of it")
        }

        @Test func onAnotherDayTheyLandOnIt() throws {
            let app = try HandLog.app()
            #expect(try HandLog.send(app, "300 kcal, 200 kcal", on: HandLog.yesterday).receipt?.foods == 2)
            #expect(try HandLog.send(app, "100 kcal", on: "2026-12-15").receipt?.kcal == 100)
            let foods = try HandLog.stored(app)
            #expect(foods.map(\.day.iso) == [HandLog.yesterday, HandLog.yesterday, "2026-12-15"])
            // At this time of day, a second apart.
            let there = HandLog.at(9, daysAgo: 1)
            #expect(foods.map { $0.date.wholeMilliseconds } == [there, there + 1_000, HandLog.at(9, daysAgo: -1)])
        }

        /// The day and the clock are the call's, whatever the process has for its own.
        @Test func theDayIsTheCallsZones() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            try MacroCoreSuites.preservingTZ {
                MacroCoreSuites.set("Pacific/Auckland")
                // It's 01:00 on Tuesday in Tokyo as it's 11:00 on Monday in New York.
                _ = try HandLog.send(app, "2 eggs", at: HandLog.at(11), zone: "Asia/Tokyo")
            }
            let food = try #require(try HandLog.stored(app).first)
            #expect(food.day.iso == "2026-12-15" && food.date.wholeMilliseconds == HandLog.at(11))
            #expect(food.updatedAt.wholeMilliseconds == HandLog.at(11))
        }

        /// It stays in the field, for the person to put right or find.
        @Test func returnWithAStrangeWordKeepsIt() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            let logged = try HandLog.send(app, "2 eggs, flurbx, toast")
            #expect(logged.receipt?.foods == 2 && logged.keeping == "flurbx" && logged.find == "flurbx")
            #expect(try HandLog.stored(app).count == 2)

            // By itself it logs nothing, and the field is as it was typed.
            let alone = try HandLog.send(app, " Flurbx,quxx ")
            #expect(alone.receipt == nil && alone.keeping == " Flurbx,quxx " && alone.find == "Flurbx, quxx")
            #expect(try HandLog.stored(app).count == 2)
        }

        @Test func aLetterStaysAsAFoodStillBeingTyped() throws {
            let logged = try HandLog.send(try HandLog.app(catalog: HandLog.usda), "flurbx, 300 kcal, t")
            #expect(logged.receipt?.kcal == 300 && logged.keeping == "flurbx, t" && logged.find == "flurbx")
        }

        @Test(arguments: ["", "  ", ", ", "200"]) func nothingToLogLeavesTheField(text: String) throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            #expect(try HandLog.send(app, text) == MacroComposerLogged(keeping: text))
            #expect(try HandLog.stored(app).isEmpty)
        }

        @Test func aSecondReturnDoesntLogTwice() throws {
            let app = try HandLog.app()
            let action = UUID().uuidString
            let first = try HandLog.send(app, "300 kcal", action: action)
            let again = try HandLog.send(app, "300 kcal", action: action)
            #expect(first.receipt?.repeated == false && again.receipt?.repeated == true)
            #expect(again.keeping == first.keeping && again.receipt?.undo == first.receipt?.undo)
            #expect(again.receipt?.status.revision == first.receipt?.status.revision)
            #expect(try HandLog.stored(app).count == 1)
            // The id is this call's own.
            #expect(throws: MacroCoreError.self) { try HandLog.delete(app, [UUID().uuidString], action: action) }
        }

        @Test func aFailedReturnCanBeSentAgain() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            let action = UUID().uuidString
            HandLog.failNextSave(app)
            #expect(throws: MacroCoreError.self) { try HandLog.send(app, "2 eggs, flurbx", action: action) }
            #expect(try HandLog.stored(app).isEmpty)
            let logged = try HandLog.send(app, "2 eggs, flurbx", action: action)
            #expect(logged.receipt?.kcal == 180 && logged.receipt?.repeated == false && logged.keeping == "flurbx")
            #expect(try HandLog.stored(app).count == 1)
        }

        /// What the store wouldn't take was typed all the same: the field keeps it.
        @Test func whatIsRefusedStaysInTheField() throws {
            let app = try HandLog.app()
            var endless = HandLog.food("Pizza", 800, at: HandLog.now)
            endless.nutrients.kcal = .infinity
            let refused = try app.log([endless], as: .foods, try HandLog.moment())
            try #require(refused.kind == "notSaved")
            let typed = TypedFoods(entries: [endless], unmatched: ["flurbx"], left: ["flurbx"])
            #expect(typed.logged(refused, from: "pizza, flurbx") == MacroComposerLogged(receipt: refused, keeping: "pizza, flurbx"))
        }

        @Test func anotherRequestIsRefused() throws {
            let app = try HandLog.app()
            #expect(throws: MacroCoreError.self) { try HandLog.send(app, "300 kcal", action: "return") }
            #expect(throws: MacroCoreError.self) { try HandLog.send(app, "300 kcal", on: "tomorrow") }
            #expect(throws: MacroCoreError.self) { try HandLog.send(app, "300 kcal", pick: "usda:0") }
            #expect(throws: MacroCoreError.self) { try HandLog.send(app, "300 kcal", pick: "usda:173423") }
            #expect(try HandLog.stored(app).isEmpty)
        }

        // MARK: A match

        @Test func aMatchIsLoggedWithTheFoodsBeforeIt() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            let text = "flurbx, 300 kcal, t, 2 eggs"
            let second = try HandLog.compose(app, text).matches[2]
            let logged = try HandLog.send(app, text, pick: second.id)
            #expect(logged.receipt?.foods == 2 && logged.receipt?.kcal == 300 + second.kcal)
            #expect(logged.keeping == "flurbx, t" && logged.find == "flurbx")
            let foods = try HandLog.stored(app)
            #expect(foods.map(\.foodID) == [nil, second.id] && foods[1].amountLabel == second.amount)

            let quick = try HandLog.send(try HandLog.app(catalog: HandLog.usda), "2 eggs, 90 kcal", pick: "quickAdd")
            #expect(quick.receipt?.foods == 2 && quick.receipt?.kcal == 270)
        }

        /// The first answer offers their own foods, and the search may have better ones by the time of the tap. It's still what was
        /// tapped that's logged, and the food before it is found though that answer hadn't searched for it.
        @Test func aMatchOfTheFirstAnswerIsTheOneLogged() throws {
            let eaten = (1...3).map { HandLog.yogurt(170, at: HandLog.at(8, daysAgo: $0)) }
            var rare = HandLog.food("Yogurt, Greek, nonfat, vanilla, CHOBANI", 120, at: HandLog.at(8, daysAgo: 90), foodID: "usda:171309")
            (rare.grams, rare.count, rare.unitID) = (150, 150, "g")
            let app = try HandLog.app(eaten + [rare], catalog: HandLog.usda)
            let text = "2 eggs, greek"
            let shown = try HandLog.compose(app, text, search: false)
            try #require(shown.matches.map(\.id) == ["usda:170903", "usda:171309"] && shown.earlier[0].kcal == nil)
            let logged = try HandLog.send(app, text, pick: "usda:171309")
            #expect(logged.receipt?.foods == 2 && logged.receipt?.kcal == 180 + shown.matches[1].kcal)
            #expect(try HandLog.stored(app).last?.foodID == "usda:171309")
        }

        /// The same word twice: a tap on another food for the second leaves the first as it was shown.
        @Test func aMatchIsOnlyForTheFoodBeingTyped() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            let screen = try HandLog.compose(app, "toast, toast")
            _ = try HandLog.send(app, "toast, toast", pick: screen.matches[1].id)
            #expect(try HandLog.stored(app).map(\.foodID) == ["usda:172687", screen.matches[1].id])
            // One that the search has in no place of the three is that food too.
            let other = try HandLog.app(catalog: HandLog.usda)
            _ = try HandLog.send(other, "toast, toast", pick: "usda:173423")
            #expect(try HandLog.stored(other).map(\.foodID) == ["usda:172687", "usda:173423"])
        }

        // MARK: What's left of what was typed on

        @Test func typedOnWhileItWasLoggedKeepsTheRest() throws {
            let app = try HandLog.app()
            let left = try HandLog.compose(app, "300 kcal, 200 kcal, ", submitted: "300 kcal", keeping: "")
            #expect(left.text == "200 kcal, " && left.foods == 1)
            #expect(try HandLog.compose(app, "flurbx, 300 kcal, 90 kcal", submitted: "flurbx, 300 kcal", keeping: "flurbx").text == "flurbx, 90 kcal")
            #expect(try HandLog.compose(app, "100 kcal", submitted: "300 kcal", keeping: "").text == "100 kcal", "typed over")
            #expect(try HandLog.compose(app, "300 kcal", submitted: "300 kcal", keeping: "").text.isEmpty)
        }

        // MARK: The tiles

        /// Oatmeal at nine for a week, and an apple once.
        private func usual() -> [FoodEntry] {
            (1...7).map { HandLog.food("Oatmeal", 320, at: HandLog.at(9, daysAgo: $0)) }
                + [HandLog.food("Apples, raw", 95, at: HandLog.at(9, 5, daysAgo: 6))]
        }

        @Test func aTileLogsItsUsualAmount() throws {
            let app = try HandLog.app(usual())
            let screen = try HandLog.compose(app, " ")
            #expect(screen.goesWith == nil && screen.tiles.map(\.name) == ["Oatmeal", "Apples"])
            let tile = screen.tiles[1]
            #expect(tile.spokenName == FoodLabel.short("Apples, raw") && tile.amount == "1 serving" && tile.kcal == 95)
            #expect(tile.marker == FoodMarker.of("Apples, raw"))

            let logged = try HandLog.send(app, " ", tile: tile.id)
            #expect(logged.receipt?.kind == "logged" && logged.receipt?.kcal == 95 && logged.keeping == " ")
            let apple = try #require(try HandLog.stored(app).last)
            #expect(apple.name == "Apples, raw" && apple.date.wholeMilliseconds == HandLog.now && apple.day.iso == HandLog.today)
            #expect(try HandLog.undo(app, logged.receipt?.undo).kind == "undone")
        }

        @Test func theTilesGoWithTheMealBeingEaten() throws {
            let meals = (1...5).flatMap { ago in
                [
                    HandLog.food("Chicken breast, cooked", 280, at: HandLog.at(12, daysAgo: ago)),
                    HandLog.food("Rice, white, cooked", 200, at: HandLog.at(12, 1, daysAgo: ago)),
                ]
            }
            let app = try HandLog.app(meals + [HandLog.food("Chicken breast, cooked", 280, at: HandLog.at(8, 50))])
            let screen = try HandLog.compose(app, "")
            #expect(screen.goesWith == "chicken breast" && screen.tiles.map(\.name) == ["White rice"])
        }

        @Test func thereAreTilesOnlyForAnEmptyFieldThatLogsToToday() throws {
            let app = try HandLog.app(usual())
            #expect(try HandLog.compose(app, "", on: HandLog.today).tiles.count == 2)
            #expect(try HandLog.compose(app, "", on: HandLog.yesterday).tiles.isEmpty)
            #expect(try HandLog.compose(app, "o", search: false).tiles.isEmpty)
            // Midnight has passed since the field was made.
            #expect(try HandLog.compose(app, "", on: HandLog.today, at: HandLog.at(9, daysAgo: -1)).tiles.isEmpty)
        }

        /// On iOS the button holds the food itself: a tap logs what the tile said, though the food it came from is another by now, or gone.
        @Test func aTileLogsWhatItSaid() throws {
            let app = try HandLog.app(usual())
            let tile = try HandLog.compose(app, "").tiles[1]
            var apple = try #require(try HandLog.stored(app).first { $0.name == "Apples, raw" })
            apple.nutrients.kcal = 190
            #expect(try app.update([apple], as: .saved, try HandLog.moment()).foods == 1)
            _ = try HandLog.settle(app)
            let now = try HandLog.compose(app, "").tiles[1]
            #expect(now.kcal == 190 && now.id != tile.id)
            #expect(try HandLog.send(app, "", tile: tile.id).receipt?.kcal == 95)
            _ = try HandLog.delete(app, [apple.id.uuidString])
            #expect(try HandLog.send(app, "", tile: now.id).receipt?.kcal == 190)
        }

        @Test func aTileNeverOfferedIsTooLate() throws {
            let app = try HandLog.app(usual())
            let logged = try HandLog.send(app, "300 kcal", tile: "tile")
            #expect(logged.receipt?.kind == "tooLate" && logged.keeping == "300 kcal")
        }

        /// A page that stays open for days offers more than are worth holding. One that's offered again is new again.
        @Test func theLastTilesOfferedAreKept() {
            var offers = TileOffers()
            let foods = (1...65).map { HandLog.food("Soup \($0)", Double($0), at: HandLog.at(9)) }
            let ids = foods.prefix(64).map { offers.offer($0) }
            #expect(offers.offer(foods[0]) == ids[0])
            let last = offers.offer(foods[64])
            #expect(offers.food(ids[1]) == nil && offers.food(ids[0]) == foods[0] && offers.food(ids[2]) == foods[2])
            #expect(offers.food(last) == foods[64])
        }

        /// The same foods for the ten minutes a ranking lasts, as the Now row has.
        @Test func theTilesAreRankedForTheHour() throws {
            let lunch = (1...7).map { HandLog.food("Soup", 310, at: HandLog.at(13, daysAgo: $0)) }
            let app = try HandLog.app(usual() + lunch)
            #expect(try HandLog.compose(app, "").tiles.first?.name == "Oatmeal")
            #expect(try HandLog.compose(app, "", at: HandLog.at(13)).tiles.first?.name == "Soup")
        }
    }
}
