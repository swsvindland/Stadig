import BridgeSupport
import FoodDatabase
import Foundation
import NutritionEngine
import SystemCore
import SystemRecords
import Testing

@testable import FoodLogging
@testable import MacroCore
@testable import SQLiteStore

extension HandLog {
    static let bananaID = "usda:173944"

    /// USDA's banana, as so many grams of it were logged: 89 kcal and 1.09 g of protein in 100 g.
    static func banana(_ grams: Double = 150, at millis: Int64) -> FoodEntry {
        var food = food("Bananas, raw", grams * 0.89, at: millis, foodID: bananaID)
        food.nutrients.protein = grams * 0.0109
        food.amountLabel = "\(Int(grams)) g"
        food.grams = grams
        food.count = grams
        food.unitID = "g"
        return food
    }

    /// That banana at what a package says: 120 kcal and 2 g of protein in 100 g.
    static func packaged(_ app: MacroApp, kcal: Double = 120) throws -> Food {
        let banana = try #require(app.catalog.food(id: bananaID))
        let grams = try #require(FoodUnits.units(for: banana).first { $0.id == "g" })
        return try #require(banana.correcting(kcal: kcal, protein: 2, carbs: 25, fat: 0.5, count: 100, unit: grams))
    }

    static func correct(_ app: MacroApp, kcal: Double = 120, at millis: Int64 = now) throws {
        try app.put([FoodCorrection(food: try packaged(app, kcal: kcal), updatedAt: MacroAppTests.date(millis))], try moment(millis))
    }

    static func star(_ app: MacroApp, _ food: String = bananaID, at millis: Int64 = now) throws {
        try app.put([FavoriteRecord(foodID: food, updatedAt: MacroAppTests.date(millis))], try moment(millis))
    }

    /// Granola from its label, 450 kcal in 100 g, which no catalog has.
    static func granola(_ kcal: Double = 450, id: UUID = UUID(), at millis: Int64 = now) -> CustomFoodRecord {
        CustomFoodRecord(
            id: id,
            food: Food(
                id: "", name: "Granola", barcode: "00012345678905", basis: .g, nutrients: Nutrients(kcal: kcal, protein: 10, carbs: 60, fat: 18),
                source: .label), updatedAt: MacroAppTests.date(millis))
    }

    static func chips(_ app: MacroApp, visit: Int = 1, at millis: Int64 = now) throws -> [MacroNowChip] {
        try day(app, visit: visit, at: millis).items.flatMap(\.chips)
    }
}

extension MacroCoreSuites {
    /// The person's own foods, stars and corrections, read. What a correction makes of a food is FoodLogging's (`FoodEntriesTests`,
    /// `OwnFoodsTests`): these are about every place on Android that a food is found, offered or logged, and what's on offer when one of them
    /// changes.
    @Suite("Macro's own foods")
    struct MacroOwnFoodsTests {
        private typealias Tap = () throws -> MacroReceipt

        /// The ways a food is offered, each with its numbers beside it.
        enum Offered: String, CaseIterable {
            case loggerRow, match, tile, logAgainChip, logAgainRow, sameAsChip, sameAsRow, usual, allUsual, mealChip, mealRow

            /// Whether oats come with the banana.
            var withOats: Bool {
                switch self {
                case .sameAsChip, .sameAsRow, .usual, .allUsual: true
                default: false
                }
            }
        }

        private static let bowl = SavedMeal(
            name: "Fruit bowl", from: [HandLog.banana(at: HandLog.at(9, daysAgo: 7))], updatedAt: MacroAppTests.date(HandLog.at(9, daysAgo: 7)))

        /// A banana and oats at nine each day of the week but yesterday, and a saved meal of the banana: enough for every way there is to be
        /// offered it at nine on Monday.
        private static func week() throws -> MacroApp {
            let days = (2...7).flatMap { ago in
                [HandLog.banana(at: HandLog.at(9, daysAgo: ago)), HandLog.food("Oats, rolled", 100, at: HandLog.at(9, 1, daysAgo: ago))]
            }
            return try HandLog.app(days, meals: [bowl], catalog: HandLog.usda)
        }

        /// What a way of offering the banana says it comes to, and a tap on that.
        private static func offer(_ way: Offered, _ app: MacroApp) throws -> (kcal: Int, tap: Tap) {
            func row(_ kind: String, _ text: String = "") throws -> (Int, Tap) {
                let rows = try HandLog.logger(app, text).groups.flatMap(\.rows)
                let row = try #require(rows.first { $0.kind == kind && ($0.food == nil || $0.food == HandLog.bananaID) })
                return (row.kcal, { try HandLog.loggerAdd(app, row: row) })
            }
            func chip(_ kind: String) throws -> (Int, Tap) {
                let chip = try #require(try HandLog.chips(app).first { $0.kind == kind && !$0.name.contains("Oats") })
                return (chip.kcal, { try HandLog.again(app, "chip", [chip.id]) })
            }
            func usual(_ kind: String) throws -> (Int, Tap) {
                let meal = try #require(try HandLog.offered(app).first)
                return (meal.kcal, { try HandLog.again(app, kind, [meal.id], on: HandLog.yesterday) })
            }
            switch way {
            case .loggerRow: return try row("food", "banana raw")
            case .match:
                let match = try #require(try HandLog.compose(app, "banana raw").matches.first)
                return (match.kcal, { try HandLog.send(app, "banana raw", pick: match.id).receipt })
            case .tile:
                let tile = try #require(try HandLog.compose(app, "").tiles.first { $0.fullName == "Bananas, raw" })
                return (tile.kcal, { try HandLog.send(app, "", tile: tile.id).receipt })
            case .logAgainChip: return try chip("food")
            case .logAgainRow: return try row("again")
            case .sameAsChip: return try chip("sameAs")
            case .sameAsRow: return try row("usual")
            case .usual: return try usual("usual")
            case .allUsual: return try usual("allUsual")
            case .mealChip: return try chip("meal")
            case .mealRow: return try row("meal")
            }
        }

        /// The bananas logged beside the ones there were.
        private static func logged(_ app: MacroApp, since before: Set<UUID>) throws -> [FoodEntry] {
            try HandLog.stored(app).filter { !before.contains($0.id) && $0.foodID == HandLog.bananaID }
        }

        private static func ids(_ app: MacroApp) throws -> Set<UUID> { Set(try HandLog.stored(app).map(\.id)) }

        private static func isPackaged(_ food: FoodEntry?) -> Bool {
            guard let food else { return false }
            return abs(food.nutrients.kcal - 180) < 0.01 && abs(food.nutrients.protein - 3) < 0.01 && food.grams == 150
        }

        // MARK: - At the person's numbers

        /// What's offered says the person's numbers, and a tap logs what it says.
        @Test(arguments: Offered.allCases) func everyOfferSaysWhatATapLogs(way: Offered) throws {
            let app = try Self.week()
            let oats = way.withOats ? 100 : 0
            #expect(try Self.offer(way, app).kcal == (way.withOats ? 234 : 134), "as it was eaten")
            try HandLog.correct(app)
            let before = try Self.ids(app)
            let (kcal, tap) = try Self.offer(way, app)
            #expect(kcal == 180 + oats)
            let receipt = try tap()
            #expect(receipt.wrote && receipt.kcal == kcal)
            #expect(Self.isPackaged(try Self.logged(app, since: before).first))
        }

        enum Way: CaseIterable { case loggerRow, composer, logAgain, sameAs, usualMeal, savedMeal, copyToAnotherDay }

        /// Whatever is logged after a correction is at the person's numbers, however it was found. Nothing here is offered with its numbers
        /// first but the logger's row.
        @Test(arguments: Way.allCases) func everyWayToLogTakesThem(way: Way) throws {
            let app = try Self.week()
            try HandLog.correct(app)
            let before = try Self.ids(app)
            let eaten = try #require(try HandLog.stored(app).last { $0.foodID == HandLog.bananaID })
            let receipt: MacroReceipt
            switch way {
            case .loggerRow: receipt = try HandLog.loggerAdd(app, "banana raw 150 g")
            case .composer: receipt = try HandLog.send(app, "banana raw 150 g").receipt
            // From the Log tab: the food's own row, and its meal's.
            case .logAgain: receipt = try HandLog.again(app, "food", [eaten.id.uuidString])
            case .sameAs: receipt = try HandLog.again(app, "meal", try HandLog.stored(app).filter { $0.day == eaten.day }.map(\.id.uuidString))
            case .usualMeal: receipt = try HandLog.again(app, "usual", [try #require(try HandLog.offered(app).first).id], on: HandLog.yesterday)
            case .savedMeal: receipt = try HandLog.change(app, .log, Self.bowl)
            case .copyToAnotherDay: receipt = try HandLog.place(app, [eaten], .copy, on: [HandLog.tomorrow])
            }
            #expect(receipt.wrote)
            let logged = try Self.logged(app, since: before)
            #expect(logged.count == 1 && Self.isPackaged(logged.first))
            #expect(try HandLog.stored(app, eaten)?.nutrients == eaten.nutrients, "the one it's a copy of stays as it was eaten")
        }

        /// A move isn't a new food: it's the one that was eaten, at another time.
        @Test func aFoodThatsMovedKeepsItsNumbers() throws {
            let app = try Self.week()
            try HandLog.correct(app)
            let eaten = try #require(try HandLog.stored(app).last { $0.foodID == HandLog.bananaID })
            #expect(try HandLog.place(app, [eaten], on: [HandLog.yesterday]).kind == "moved")
            #expect(try HandLog.stored(app, eaten)?.nutrients == eaten.nutrients)
        }

        /// An entry whose amount isn't known, a guess from a photo, can't be worked out at other numbers.
        @Test func anEstimateKeepsItsOwn() throws {
            var guess = HandLog.food("Bananas, raw", 200, at: HandLog.at(9, daysAgo: 1), foodID: HandLog.bananaID)
            guess.confidence = 0.6
            let app = try HandLog.app([guess], catalog: HandLog.usda)
            try HandLog.correct(app)
            #expect(try HandLog.again(app, "food", [guess.id.uuidString]).kcal == 200)
            #expect(try HandLog.stored(app).map(\.nutrients.kcal) == [200, 200])
        }

        @Test func whatWasEatenStays() throws {
            let app = try HandLog.app([HandLog.banana(at: HandLog.at(8))], catalog: HandLog.usda)
            let (day, stored) = (try HandLog.day(app), try HandLog.stored(app))
            let analyses = app.analyses
            try HandLog.correct(app)
            let after = try HandLog.day(app)
            #expect(after.summary == day.summary && after.items.compactMap(\.meal) == day.items.compactMap(\.meal) && day.summary.kcal == 134)
            #expect(try HandLog.stored(app) == stored)
            _ = try HandLog.settle(app)
            #expect(app.analyses == analyses, "nothing to analyse")
        }

        /// What's logged again of a food of their own is what was logged before, as on iOS: only a catalog's food is looked for among the
        /// corrections.
        @Test func aFoodOfTheirOwnIsLoggedAgainAsItWas() throws {
            let id = UUID()
            var eaten = HandLog.food("Granola", 225, at: HandLog.at(9, daysAgo: 1), foodID: CustomFoodRecord.foodID(id))
            (eaten.grams, eaten.count, eaten.unitID) = (50, 50, "g")
            let app = try HandLog.app([eaten], catalog: HandLog.usda)
            try app.put([HandLog.granola(400, id: id)], try HandLog.moment())
            #expect(try HandLog.chips(app).first { $0.kind == "food" }?.kcal == 225)
            #expect(try HandLog.again(app, "food", [eaten.id.uuidString]).kcal == 225)
            // Found, it's at what it is now, in the amount they had.
            #expect(try HandLog.compose(app, "granola").matches.first?.kcal == 200)
        }

        // MARK: - What's offered before a change

        /// A tap on what was offered before a correction would log numbers nobody has read, whether or not the screen has been asked for again
        /// by then: it's told that it's too late.
        @Test(arguments: Offered.allCases, [false, true]) func aTapFromBeforeTheCorrectionIsTooLate(way: Offered, askedAgain: Bool) throws {
            let app = try Self.week()
            let before = try Self.offer(way, app).tap
            try HandLog.correct(app)
            let now = askedAgain ? try Self.offer(way, app).tap : nil
            let stored = try Self.ids(app)
            #expect(try before().kind == "tooLate")
            #expect(try Self.ids(app) == stored)
            guard let now else { return }
            // What was offered at the correction's numbers is too late once that's taken away, and what's offered then isn't.
            try app.delete(FoodCorrection.self, ids: [FoodCorrection.id(for: HandLog.bananaID)], try HandLog.moment())
            #expect(try now().kind == "tooLate")
            #expect(try Self.ids(app) == stored)
            #expect(try Self.offer(way, app).tap().wrote)
        }

        /// The same of one of their own foods, which changes in place.
        @Test func aTapFromBeforeTheirOwnFoodChangedIsTooLate() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            let granola = HandLog.granola(at: HandLog.at(8))
            try app.put([granola], try HandLog.moment())
            func offers() throws -> [(kcal: Int, tap: Tap)] {
                let row = try #require(try HandLog.logger(app, "granola 50 g").groups.flatMap(\.rows).first)
                let match = try #require(try HandLog.compose(app, "granola 50 g").matches.first)
                return [
                    (row.kcal, { try HandLog.loggerAdd(app, row: row) }),
                    (match.kcal, { try HandLog.send(app, "granola 50 g", pick: match.id).receipt }),
                ]
            }
            let before = try offers()
            #expect(before.map(\.kcal) == [225, 225])
            try app.put([HandLog.granola(400, id: granola.id)], try HandLog.moment())
            let now = try offers()
            #expect(now.map(\.kcal) == [200, 200])
            for offer in before { #expect(try offer.tap().kind == "tooLate") }
            #expect(try HandLog.stored(app).isEmpty)
            for offer in now { #expect(try offer.tap().kcal == 200) }
        }

        /// What fits tonight is offered on Today, for the evening.
        @Test func whatFitsIsAtTheirNumbersToo() throws {
            let evening = HandLog.at(18)
            var chicken = HandLog.food("Chicken", 290, at: HandLog.at(19, daysAgo: 3))
            (chicken.count, chicken.unitID) = (1, "serving")
            let app = try HandPlan.cutting(own: true)
            #expect(try HandPlan.change(app, "gotIt", of: HandPlan.checkInID()).result == "saved")
            try app.database.save([chicken, HandLog.food("Lunch", 1_500, at: HandLog.at(12))])
            app.forgetRecords()
            let before = try #require(try HandLog.more(app, at: evening).fits)
            #expect(before.kcal == 290)

            let food = Food(
                id: "test:Chicken", name: "Chicken", basis: .serving, nutrients: Nutrients(kcal: 330, protein: 40, carbs: 0, fat: 15), source: .off)
            try app.put([FoodCorrection(food: food, updatedAt: MacroAppTests.date(evening))], try HandLog.moment(evening))
            let now = try #require(try HandLog.more(app, at: evening).fits)
            #expect(now.kcal == 330 && now.id != before.id)
            #expect(try HandLog.fits(app, before.id, at: evening).kind == "tooLate")
            #expect(try HandLog.fits(app, now.id, at: evening).kcal == 330)
        }

        /// What goes with the meal being eaten.
        @Test func aTileThatGoesWithTheMealIsAtTheirNumbers() throws {
            let days = (1...5).flatMap { ago in
                [HandLog.food("Oats, rolled", 100, at: HandLog.at(8, 50, daysAgo: ago)), HandLog.banana(at: HandLog.at(8, 51, daysAgo: ago))]
            }
            let app = try HandLog.app(days + [HandLog.food("Oats, rolled", 100, at: HandLog.at(8, 50))], catalog: HandLog.usda)
            #expect(try HandLog.compose(app, "").tiles.map(\.kcal) == [134])
            try HandLog.correct(app)
            let screen = try HandLog.compose(app, "")
            #expect(screen.goesWith == "oats" && screen.tiles.map(\.kcal) == [180])
        }

        /// A star changes no food's numbers, so what's on offer stands.
        @Test(arguments: Offered.allCases) func aStarLeavesWhatsOffered(way: Offered) throws {
            let app = try Self.week()
            let (kcal, tap) = try Self.offer(way, app)
            try HandLog.star(app)
            #expect(try tap().kcal == kcal)
        }

        /// The ways a tap's foods are kept to be tried again.
        enum Kept: CaseIterable { case tile, match, words, loggerRow, loggerWords, meal }

        /// That tap, to send as often as it's wanted, each time as the same one.
        private static func kept(_ way: Kept, _ app: MacroApp) throws -> Tap {
            let action = UUID().uuidString
            switch way {
            case .tile:
                let tile = try #require(try HandLog.compose(app, "").tiles.first { $0.fullName == "Bananas, raw" })
                return { try HandLog.send(app, "", tile: tile.id, action: action).receipt }
            case .match:
                let match = try #require(try HandLog.compose(app, "banana raw").matches.first)
                return { try HandLog.send(app, "banana raw", pick: match.id, action: action).receipt }
            case .words:
                _ = try HandLog.compose(app, "banana raw 150 g")
                return { try HandLog.send(app, "banana raw 150 g", action: action).receipt }
            case .loggerRow:
                let row = try #require(try HandLog.logger(app, "banana raw").groups.flatMap(\.rows).first { $0.food == HandLog.bananaID })
                return { try HandLog.loggerAdd(app, row: row, action: action) }
            case .loggerWords:
                _ = try HandLog.logger(app, "banana raw 150 g")
                return { try HandLog.loggerAdd(app, "banana raw 150 g", action: action) }
            case .meal: return { try HandLog.change(app, .log, bowl, action: action) }
            }
        }

        /// A tap whose save failed logs what it said when it's tried again. It's too late for it once a food's numbers have changed: it would log
        /// ones that nobody has read, or the ones from before. A tap made after that logs the new ones.
        @Test(arguments: Kept.allCases) func aTapThatFailedIsTooLateAfterACorrection(way: Kept) throws {
            for corrected in [false, true] {
                let app = try Self.week()
                let tap = try Self.kept(way, app)
                HandLog.failNextSave(app)
                #expect(throws: MacroCoreError.self) { try tap() }
                if corrected { try HandLog.correct(app) } else { try HandLog.star(app) }
                let before = try Self.ids(app)
                let again = try tap()
                #expect((again.kind == "tooLate") == corrected, "corrected: \(corrected)")
                #expect(try Self.logged(app, since: before).map { Int(whole: $0.nutrients.kcal) } == (corrected ? [] : [134]))
                guard corrected else { continue }
                #expect(try tap().kind == "tooLate", "for good")
                #expect(try Self.kept(way, app)().kcal == 180)
            }
        }

        /// Food that's waiting to be analysed isn't forgotten for a star that has nothing to.
        @Test func aStarDoesntForgetTheFoodBefore() throws {
            let app = try HandLog.app(HandLog.usually("Oatmeal", 300, 9), catalog: HandLog.usda)
            _ = try HandLog.settle(app)
            try app.put([HandLog.food("Kiwi", 60, at: HandLog.now)], try HandLog.moment())
            try HandLog.star(app)
            try HandLog.correct(app)
            let analyses = app.analyses
            _ = try HandLog.settle(app)
            #expect(app.analyses == analyses + 1)
        }

        // MARK: - What's found

        @Test func aCorrectionEmptiesWhatWasFound() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            let searches = Searches(of: app)
            func found(search: Bool = true) throws -> (kcal: Int?, searching: Bool) {
                let screen = try HandLog.compose(app, "banana raw 100 g", search: search)
                return (screen.matches.first { $0.fullName == "Bananas, raw" }?.kcal, screen.searching)
            }
            func listed() throws -> [MacroLoggerRow] {
                try HandLog.logger(app, "banana raw 100 g").groups.flatMap(\.rows).filter { $0.food == HandLog.bananaID }
            }
            #expect(try found().kcal == 89)
            #expect(try listed().map(\.kcal) == [89])
            let asked = searches.words.count
            try HandLog.correct(app)
            // One of theirs from then on, before the catalog is asked.
            #expect(try found(search: false) == (120, true))
            #expect(try found().kcal == 120)
            #expect(try listed().map(\.kcal) == [120], "listed once")
            #expect(searches.words.count == asked + 2)

            try app.delete(FoodCorrection.self, ids: [FoodCorrection.id(for: HandLog.bananaID)], try HandLog.moment())
            #expect(try found().kcal == 89, "the catalog's again")
            #expect(try listed().map(\.kcal) == [89])
        }

        /// Past as many foods as are kept to search among (`PersonalFoods.limit`), what the catalog finds is still at their numbers.
        @Test func aCorrectionCountsPastTheirFirstFoods() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            let pies = (0..<PersonalFoods.limit).map { place in
                var pie = HandLog.granola()
                pie.food.name = "Apple pie \(place)"
                return pie
            }
            try app.put(pies, try HandLog.moment())
            try HandLog.correct(app)
            #expect(try HandLog.compose(app, "banana raw 100 g", search: false).matches.isEmpty)
            #expect(try HandLog.compose(app, "banana raw 100 g").matches.first?.kcal == 120)
            #expect(try HandLog.logger(app, "banana raw 100 g").groups.flatMap(\.rows).filter { $0.food == HandLog.bananaID }.map(\.kcal) == [120])
        }

        /// The composer's other foods, which the catalog alone was asked for.
        @Test func aFoodBeforeTheLastIsAtTheirNumbersToo() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            try HandLog.correct(app)
            #expect(try HandLog.compose(app, "banana raw 100 g, 90 kcal").earlier.map(\.kcal) == [120])
        }

        /// Their own foods, and a packaged food they corrected, whose record holds all of it.
        @Test(arguments: ["", HandLog.usda]) func withoutTheCatalogTheirOwnAreFound(catalog: String) throws {
            let app = try HandLog.app(catalog: catalog)
            let granola = HandLog.granola()
            let bar = Food(
                id: "off:0001", name: "Oat bar", brand: "Corner Bakery", basis: .g, nutrients: Nutrients(kcal: 380, protein: 8, carbs: 60, fat: 12),
                source: .off)
            try app.put([granola], try HandLog.moment())
            try app.put([FoodCorrection(food: bar, updatedAt: MacroAppTests.date(HandLog.now))], try HandLog.moment())
            for (text, id, source) in [("granola 50 g", granola.food.id, "label"), ("oat bar 50 g", "off:0001", "off")] {
                let match = try #require(try HandLog.compose(app, text, search: false).matches.first)
                #expect(match.kind == "food" && match.kcal == (source == "label" ? 225 : 190))
                #expect(try HandLog.logger(app, text).groups.flatMap(\.rows).first?.food == id)
                let amount = try AmountSheet(app, food: id).amount
                #expect(amount.source == source && amount.corrected == (source == "off"))
                #expect(try HandLog.send(app, text, pick: match.id).receipt.kind == "logged")
            }
            let logged = try HandLog.stored(app).first
            #expect(try AmountSheet(app, entry: logged).amount.unit == "g", "it's counted as the food is")
        }

        /// A food of theirs that's gone isn't found among the ones that were read for the log.
        @Test func aFoodOfTheirsThatsGoneIsntFound() throws {
            let granola = HandLog.granola()
            var eaten = HandLog.food("Granola", 225, at: HandLog.at(8), foodID: granola.food.id)
            (eaten.grams, eaten.count, eaten.unitID) = (50, 50, "g")
            let app = try HandLog.app([eaten], catalog: HandLog.usda)
            try app.put([granola], try HandLog.moment())
            #expect(try HandLog.compose(app, "granola", search: false).matches.first?.kcal == 225)
            try app.delete(CustomFoodRecord.self, ids: [granola.id], try HandLog.moment())
            #expect(try HandLog.compose(app, "granola", search: false).matches.isEmpty)
            #expect(try HandLog.amount(app, MacroAmountRequest(food: granola.food.id)) == nil)
        }

        /// Nothing in MacroCore asks the catalog for a food by its id but `FoodSearch.food`, which asks the person's own first.
        @Test func onlyTheSearchAsksTheCatalogForAFood() throws {
            let sources = URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Sources/MacroCore")
            let files = try FileManager.default.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil).filter {
                $0.pathExtension == "swift" && (try? String(contentsOf: $0, encoding: .utf8).contains("catalog.food(")) == true
            }
            #expect(files.map(\.lastPathComponent) == ["FoodSearch.swift"])
        }

        // MARK: - Saved meals

        /// The meal keeps what it was saved with, and everything that shows it with a button to log it says what that logs.
        @Test func aSavedMealsRowSaysWhatATapLogs() throws {
            let app = try Self.week()
            let food = Self.bowl.foods[0]
            func rows() throws -> [Int] { try HandLog.logger(app, "fruit").groups.flatMap(\.rows).filter { $0.kind == "meal" }.map(\.kcal) }
            func sheet() throws -> MacroAmount {
                try #require(try HandLog.amount(app, MacroAmountRequest(entry: food.id.uuidString, meal: Self.bowl.id.uuidString)))
            }
            #expect(try rows() == [134])
            #expect(try HandLog.page(app, Self.bowl)?.kcal == 134)
            #expect(try sheet().kcal == 134)
            try HandLog.correct(app)
            #expect(try rows() == [180])
            let page = try #require(try HandLog.page(app, Self.bowl))
            #expect(page.kcal == 180 && page.protein == 3 && page.foods.map(\.food.kcal) == [180])
            let amount = try sheet()
            #expect(amount.kcal == 180 && amount.corrected && amount.favorite == nil && !amount.canEdit)
            #expect(try HandLog.savedMeals(app).first?.foods == Self.bowl.foods)
            // Its brand and name are found as they were saved, as on iOS.
            #expect(try HandLog.logger(app, "raw").groups.flatMap(\.rows).contains { $0.kind == "meal" })

            // An amount set in it is of the food as the sheet had it.
            var state = amount.state
            state.text = "100"
            let request = MacroAmountRequest(entry: food.id.uuidString, meal: Self.bowl.id.uuidString, state: state)
            #expect(try HandLog.change(app, .replace, Self.bowl, amount: request).kind == "saved")
            #expect(try HandLog.savedMeals(app).first?.foods.map(\.nutrients.kcal) == [120])
        }

        /// The sheet of a food to log says what the amount on it comes to. At other numbers by now, Save is too late, also when it's tried again
        /// after it failed. The amount that was set stays on the sheet, which says what it comes to then, and that's what the next tap logs.
        @Test(arguments: [false, true]) func aSheetLogsTheNumbersItShowed(failed: Bool) throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            var sheet = try AmountSheet(app, food: HandLog.bananaID)
            try sheet.press(.unit, "g")
            try sheet.type("200")
            #expect(sheet.amount.kcal == 178)
            let (action, record) = (UUID().uuidString, UUID().uuidString)
            func isTooLate(_ change: () throws -> Void) throws {
                if failed {
                    HandLog.failNextSave(app)
                    #expect(throws: MacroCoreError.self) { try sheet.save(action: action, record: record) }
                }
                try change()
                let before = try Self.ids(app)
                #expect(try sheet.save(action: action, record: record).kind == "tooLate")
                #expect(try Self.ids(app) == before)
            }
            func again() throws { sheet.amount = try #require(try HandLog.amount(app, sheet.request)) }

            try isTooLate { try HandLog.correct(app) }
            try again()
            #expect(sheet.amount.kcal == 240 && sheet.amount.corrected && sheet.amount.state.text == "200")
            try isTooLate { try HandLog.correct(app, kcal: 60, at: HandLog.now + 1_000) }
            try again()
            #expect(sheet.amount.kcal == 120)
            try isTooLate {
                try app.delete(FoodCorrection.self, ids: [FoodCorrection.id(for: HandLog.bananaID)], try HandLog.moment(HandLog.now + 2_000))
            }
            try again()
            #expect(sheet.amount.kcal == 178 && !sheet.amount.corrected && sheet.amount.state.copy == nil)

            // A star is no other number.
            try HandLog.star(app)
            #expect(try sheet.save(action: action, record: record).kcal == 178)
        }

        /// The rows of saved meals are listed at each key, so what they come to is worked out once for all of them, until something's written.
        @Test func aMealsRowIsWorkedOutOnce() throws {
            let app = try Self.week()
            func rows(_ text: String = "") throws -> [LoggerOffer] {
                let screen = try HandLog.logger(app, text)
                let rows = screen.groups.flatMap(\.rows).filter { $0.kind == "meal" }
                #expect(rows.allSatisfy { $0.kcal == (app.records?.own.corrections.isEmpty == true ? 134 : 180) })
                let answer = try #require(screen.groups.first?.rows.first?.id.split(separator: "/").first)
                return try #require(app.loggerOffers[String(answer)]).filter { if case .meal = $0.item { true } else { false } }
            }
            func place(_ offer: LoggerOffer?) throws -> UnsafePointer<FoodEntry>? {
                guard case .meal(let meal) = try #require(offer).item else { return nil }
                return meal.foods.withUnsafeBufferPointer(\.baseAddress)
            }
            _ = try rows()
            #expect(app.loggerSuggestions?.asLogged(Self.bowl) == nil, "nothing's kept without a correction")
            try HandLog.correct(app)
            let (first, typed, more) = (try rows("fruit").first, try rows("fruit b").first, try rows().first)
            #expect(try place(first) == place(typed) && place(first) == place(more))

            // The last analysis still has the meal as it was named then, and it says what it comes to all the same.
            #expect(try HandLog.change(app, .rename, Self.bowl, name: "Fruit salad").kind == "saved")
            #expect(try rows("fruit").count == 1 && !rows().isEmpty)
        }

        /// The sheet of a meal's food has it at the person's numbers, and Save with the amount left alone doesn't put those in the meal: they'd
        /// stay in it once the correction was taken away.
        @Test func aMealsFoodSavedAsItIsKeepsItsNumbers() throws {
            let app = try Self.week()
            let food = Self.bowl.foods[0]
            try HandLog.correct(app)
            let sheet = MacroAmountRequest(entry: food.id.uuidString, meal: Self.bowl.id.uuidString)
            func save(_ change: (inout MacroAmountState) -> Void = { _ in }) throws -> String {
                var state = try #require(try HandLog.amount(app, sheet)).state
                change(&state)
                var request = sheet
                request.state = state
                return try HandLog.change(app, .replace, Self.bowl, amount: request).kind
            }
            func stored() throws -> [Double?] { try HandLog.savedMeals(app).first?.foods.map(\.nutrients.kcal) ?? [] }
            #expect(try save() == "saved")
            #expect(try stored() == [133.5])
            #expect(try save { $0.text = "100" } == "saved")
            #expect(try stored() == [120], "another amount is of the food as it is now, as on iOS")
        }

        // MARK: - Whose they are

        @Test func anAmountSaysWhoseNumbersTheyAre() throws {
            let eaten = HandLog.banana(at: HandLog.at(8))
            let app = try HandLog.app([eaten], catalog: HandLog.usda)
            let new = try AmountSheet(app, food: HandLog.bananaID).amount
            #expect(!new.corrected && new.favorite == false && new.source == "usda" && new.kcal == 134)
            try HandLog.correct(app)
            try HandLog.star(app)
            let corrected = try AmountSheet(app, food: HandLog.bananaID).amount
            #expect(corrected.corrected && corrected.favorite == true && corrected.source == "usda" && corrected.kcal == 180)

            // One that's logged has no star to tap, and its own numbers until its amount changes.
            var logged = try AmountSheet(app, entry: eaten)
            #expect(logged.amount.corrected && logged.amount.favorite == nil && logged.amount.kcal == 134)
            try logged.type("100")
            #expect(logged.amount.kcal == 120)
        }

        @Test func starsAndTheirOwnAreListedWithNothingTyped() throws {
            let app = try HandLog.app(HandLog.usually("Oatmeal", 300, 9), catalog: HandLog.usda)
            #expect(try HandLog.logger(app).groups.map(\.kind) == ["logAgain"])
            let older = HandLog.granola(at: HandLog.at(8))
            var stew = CustomFoodRecord(
                food: Food(
                    id: "", name: "Beef stew", basis: .serving, nutrients: Nutrients(kcal: 300, protein: 25, carbs: 20, fat: 13), source: .custom))
            stew.updatedAt = MacroAppTests.date(HandLog.now)
            try app.put([older, stew], try HandLog.moment())
            try HandLog.star(app)
            try HandLog.star(app, stew.food.id)
            let groups = try HandLog.logger(app).groups
            try #require(groups.map(\.kind) == ["logAgain", "favorites", "myFoods"])
            #expect(Set(groups[1].rows.map(\.fullName)) == ["Bananas, raw", "Beef stew"] && groups[1].rows.allSatisfy(\.starred))
            #expect(groups[2].rows.map(\.name) == ["Beef stew", "Granola"], "the newest first")
            #expect(groups[2].rows.map(\.starred) == [true, false] && groups[2].rows.map(\.kcal) == [300, 450])
            // And wherever it's found.
            #expect(try HandLog.logger(app, "banana raw").groups.flatMap(\.rows).first?.starred == true)
        }

        /// The packaged foods aren't on the phone yet: the star waits for them in the store.
        @Test func aStarOnAPackagedFoodWaits() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            try HandLog.star(app, "off:0001")
            #expect(try HandLog.logger(app).groups.isEmpty)
            try HandLog.star(app)
            #expect(try HandLog.logger(app).groups.flatMap(\.rows).map(\.food) == [HandLog.bananaID])
            #expect(Set(try app.database.all(FavoriteRecord.self).map(\.foodID)) == ["off:0001", HandLog.bananaID])
        }

        // MARK: - What the handle lets go of

        /// A newer correction in the store than this handle has read, which it finds as its own is passed over.
        @Test(arguments: Offered.allCases) func aChangeThatsFoundInTheStoreIsHeardToo(way: Offered) throws {
            let app = try Self.week()
            let before = try Self.offer(way, app).tap
            try app.database.save([FoodCorrection(food: try HandLog.packaged(app), updatedAt: MacroAppTests.date(HandLog.at(10)))])
            let older = FoodCorrection(food: try HandLog.packaged(app, kcal: 100), updatedAt: MacroAppTests.date(HandLog.now))
            #expect(try app.save([older], try HandLog.moment()).values.allSatisfy { $0 == .notNewer })
            #expect(try Self.offer(way, app).kcal == (way.withOats ? 280 : 180))
            #expect(try before().kind == "tooLate")
        }

        /// Years of entries are gone through once. After that only what's new is worked out: the food just logged, or the foods of a correction.
        @Test func theLogTheSuggestionsReadIsKept() throws {
            let app = try Self.week()
            func read() throws -> [FoodEntry] { app.suggested(try app.records(at: try HandLog.moment())) }
            /// How many foods at an amount a change has worked out, once the log is read again.
            func workedOut(_ change: () throws -> Void) throws -> Int {
                let before = try #require(app.suggestedLog).timesWorkedOut
                try change()
                let log = try read()
                // Whatever is kept, it's what it would be made anew.
                let records = try app.records(at: try HandLog.moment())
                #expect(log == records.own.asSuggested(records.foodLog.eaten))
                return try #require(app.suggestedLog).timesWorkedOut - before
            }
            #expect(try read() == app.records(at: HandLog.moment()).foodLog.eaten)
            #expect(app.suggestedLog == nil, "nothing's kept without a correction")

            try HandLog.correct(app)
            #expect(try read().filter { $0.foodID == HandLog.bananaID }.allSatisfy(Self.isPackaged))
            #expect(app.suggestedLog?.timesWorkedOut == 1, "150 g of it, six days")
            #expect(try workedOut {} == 0)
            #expect(try workedOut { try HandLog.star(app) } == 0)
            #expect(try workedOut { try app.put([HandLog.banana(80, at: HandLog.at(8))], try HandLog.moment()) } == 1, "the one just logged")
            #expect(try workedOut { try app.put([HandLog.food("Kiwi", 60, at: HandLog.at(8, 1))], try HandLog.moment()) } == 0)

            // Another food's correction leaves the bananas as they are.
            var oats = try HandLog.packaged(app)
            (oats.id, oats.name) = ("test:Oats, rolled", "Oats")
            let correction = FoodCorrection(food: oats, updatedAt: MacroAppTests.date(HandLog.now))
            #expect(try workedOut { try app.put([correction], try HandLog.moment()) } == 0, "logged with no amount")
            #expect(try workedOut { try HandLog.correct(app, kcal: 60, at: HandLog.now + 1_000) } == 2, "150 g and 80 g")
            #expect(try read().last { $0.foodID == HandLog.bananaID }?.nutrients.kcal == 48)

            app.releaseMemory()
            #expect(app.suggestedLog == nil)
            _ = try read()
            try app.delete(FoodCorrection.self, ids: [FoodCorrection.id(for: HandLog.bananaID), correction.id], try HandLog.moment())
            #expect(try read() == app.records(at: HandLog.moment()).foodLog.eaten)
            #expect(app.suggestedLog == nil)
        }

        /// The log is the same after a restore and the corrections aren't: what was kept was made with the ones from before.
        @Test func aRestoresCorrectionsAreReadAnew() throws {
            let app = try Self.week()
            try HandLog.correct(app, kcal: 60, at: HandLog.at(7))
            #expect(try Self.offer(.tile, app).kcal == 90)
            try Self.restore(app)
            #expect(try Self.offer(.tile, app).kcal == 180)
        }

        /// A backup with the banana at a package's numbers in it, brought into the app.
        private static func restore(_ app: MacroApp) throws {
            let theirs = try HandLog.app(catalog: HandLog.usda)
            try HandLog.correct(theirs)
            let file = try theirs.database.exportBackup(app: .macroTrack, created: MacroAppTests.date(HandLog.now))
            _ = try app.database.importBackup(file, app: .macroTrack)
            app.forgetRecords()
        }

        /// What was on the screen as a restore began says the numbers from before it.
        @Test(arguments: Offered.allCases) func anOldTapIsTooLateAfterARestore(way: Offered) throws {
            let app = try Self.week()
            let (_, tap) = try Self.offer(way, app)
            try Self.restore(app)
            let before = try Self.ids(app)
            #expect(try tap().kind == "tooLate")
            #expect(try Self.ids(app) == before)
            let now = try Self.offer(way, app)
            #expect(try now.tap().kcal == now.kcal && Self.logged(app, since: before).allSatisfy(Self.isPackaged))
        }

        @Test func whatFitIsTooLateAfterARestore() throws {
            let evening = HandLog.at(18)
            let app = try HandPlan.cutting(own: true)
            #expect(try HandPlan.change(app, "gotIt", of: HandPlan.checkInID()).result == "saved")
            let chicken = HandLog.food("Chicken", 290, at: HandLog.at(19, daysAgo: 3))
            try app.database.save([chicken, HandLog.food("Lunch", 1_500, at: HandLog.at(12))])
            app.forgetRecords()
            let before = try #require(try HandLog.more(app, at: evening).fits)
            app.forgetRecords()
            #expect(try HandLog.fits(app, before.id, at: evening).kind == "tooLate")
            let now = try #require(try HandLog.more(app, at: evening).fits)
            #expect(try HandLog.fits(app, now.id, at: evening).kcal == now.kcal)
        }

        /// A sheet opened after a restore, or an erase, finds its own food again, over its own save too. One from before it that has saved isn't
        /// known any more, though the food it was opened on is.
        @Test func aSheetOpenedAfterARestoreSaves() throws {
            let eaten = HandLog.banana(at: HandLog.at(8))
            let app = try HandLog.app([eaten], catalog: HandLog.usda)
            var old = try AmountSheet(app, entry: eaten)
            try old.type("100")
            #expect(try old.save().kind == "saved")
            let copy = try #require(old.amount.state.copy)
            let saved = MacroApp.copyID(try #require(try HandLog.stored(app).first), in: nil)
            try #require(app.openedFoods[copy] == eaten && app.sheetSaves[saved] != nil)
            try Self.restore(app)
            #expect(app.openedFoods[copy] == eaten && app.sheetSaves[saved] == nil)
            #expect(try old.save().kind == "tooLate")
            var sheet = try AmountSheet(app, entry: eaten)
            try sheet.type("200")
            #expect(try sheet.save().kind == "saved")
            try sheet.press(.delete)
            #expect(try sheet.save().kind == "saved", "over what it saved itself")
            #expect(try HandLog.stored(app).map(\.grams) == [20])
        }

        /// A tap that fails after a restore is known when it's tried again: it's still the one of the minute it was made in.
        @Test func aTapThatFailsAfterARestoreCanBeTriedAgain() throws {
            let app = try Self.week()
            try Self.restore(app)
            let before = try Self.ids(app)
            let action = UUID().uuidString
            HandLog.failNextSave(app)
            #expect(throws: MacroCoreError.self) { try HandLog.send(app, "banana raw 150 g", action: action) }
            let later = HandLog.now + 5 * 60_000
            #expect(try HandLog.send(app, "banana raw 150 g", action: action, at: later).receipt.kcal == 180)
            #expect(try Self.logged(app, since: before).map(\.date) == [MacroAppTests.date(HandLog.now)])
        }

        /// The next person finds nothing of the one before.
        @Test func anEraseForgetsThem() throws {
            let app = try Self.week()
            try app.put([HandLog.granola()], try HandLog.moment())
            try HandLog.star(app)
            try HandLog.correct(app)
            _ = try Self.offer(.tile, app)
            _ = try HandLog.compose(app, "banana raw")
            _ = try HandLog.logger(app)
            try #require(app.loggerSuggestions != nil)
            let action = UUID().uuidString
            HandLog.failNextSave(app)
            #expect(throws: MacroCoreError.self) { try HandLog.send(app, "banana raw", action: action) }
            try app.database.eraseAll()
            app.forgetRecords()
            #expect(app.search.personal.isEmpty && app.suggestedLog == nil && app.search.own(for: "banana").isEmpty)
            #expect(app.loggerSuggestions == nil)
            // The tap is still known, to be too late, and not what it was to log.
            #expect(app.failedTaps[action]?.foods.isEmpty == true && app.failedTaps[action]?.typed == nil)
            #expect(try HandLog.send(app, "banana raw", action: action).receipt.kind == "tooLate")
            #expect(app.search.answers(to: "banana raw", searching: false).isEmpty)

            #expect(try HandLog.compose(app, "banana raw 100 g").matches.first?.kcal == 89)
            #expect(try HandLog.compose(app, "granola", search: false).matches.isEmpty)
            #expect(try HandLog.logger(app).groups.isEmpty)
            #expect(try AmountSheet(app, food: HandLog.bananaID).amount.corrected == false)
        }

        /// Emptied, a search makes its foods again without being told that anything has changed.
        @Test func anEmptiedSearchIsMadeAgain() throws {
            var search = FoodSearch(catalog: try HandLog.app(catalog: HandLog.usda).catalog)
            let own = OwnFoods(foods: [HandLog.granola()])
            search.follow([], own: own, now: MacroAppTests.date(HandLog.now))
            try #require(search.personal.map(\.food.name) == ["Granola"])
            search.forget()
            #expect(search.personal.isEmpty)
            search.follow([], own: own, now: MacroAppTests.date(HandLog.now))
            #expect(search.personal.map(\.food.name) == ["Granola"])
        }

        /// A backup's own foods, stars and corrections are found at once.
        @Test func aRestoreBringsThem() throws {
            let theirs = try HandLog.app(catalog: HandLog.usda)
            try theirs.put([HandLog.granola()], try HandLog.moment())
            try HandLog.star(theirs)
            try HandLog.correct(theirs)
            let file = try theirs.database.exportBackup(app: .macroTrack, created: MacroAppTests.date(HandLog.now))

            let app = try Self.week()
            _ = try Self.offer(.tile, app)
            #expect(try HandLog.compose(app, "banana raw 100 g").matches.first?.kcal == 89)
            _ = try app.database.importBackup(file, app: .macroTrack)
            app.forgetRecords()
            #expect(try HandLog.compose(app, "banana raw 100 g", search: false).matches.first?.kcal == 120)
            #expect(try Self.offer(.tile, app).kcal == 180)
            #expect(try HandLog.logger(app).groups.compactMap(\.kind).suffix(2) == ["favorites", "myFoods"])
        }
    }
}
