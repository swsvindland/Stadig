import BridgeSupport
import FoodLogging
import Foundation
import NutritionEngine
import SystemCore
import Testing

@testable import FoodDatabase
@testable import MacroCore

extension HandLog {
    /// What's typed in a composer, as Kotlin asks about it.
    static func compose(
        _ app: MacroApp, _ text: String, on day: String? = nil, search: Bool = true, submitted: String? = nil, keeping: String? = nil,
        at millis: Int64 = now, zone: String = newYork
    ) throws -> MacroComposerScreen {
        let request = BridgeJSON.string(
            MacroComposerRequest(text: text, day: day, search: search, submitted: submitted, keeping: keeping))
        return try decode(app.composerJSON(requestJSON: request, nowMillis: millis, zoneID: zone))
    }

    /// A tap that logs from a composer: Return, unless it's on a match or a tile.
    static func send(
        _ app: MacroApp, _ text: String, on day: String? = nil, pick: String? = nil, tile: String? = nil, action: String = UUID().uuidString,
        at millis: Int64 = now, zone: String = newYork
    ) throws -> MacroComposerLogged {
        let request = BridgeJSON.string(MacroComposerLog(action: action, text: text, day: day, pick: pick, tile: tile))
        return try decode(app.composerLogJSON(requestJSON: request, nowMillis: millis, zoneID: zone))
    }

    /// The catalog the app ships.
    static let usda = MacroCoreSuites.MacroSampleTests.usda

    /// Greek yogurt out of the catalog, as so many grams of it were logged.
    static func yogurt(_ grams: Double, at millis: Int64) -> FoodEntry {
        var food = food("Yogurt, Greek, plain, lowfat", grams * 0.73, at: millis, foodID: "usda:170903")
        food.amountLabel = "\(Int(grams)) g"
        food.grams = grams
        food.count = grams
        food.unitID = "g"
        return food
    }
}

/// The words a store's catalog was searched for, in order.
final class Searches {
    var words: [String] = []

    init(of app: MacroApp) { app.search.beforeSearch = { [unowned self] in words.append($0) } }
}

extension MacroCoreSuites {
    /// What the composer finds, over the USDA catalog the app ships: which words are searched for, when, and what's kept. How foods are
    /// ranked is FoodDatabase's and tested there, and what the words come to FoodLogging's.
    @Suite("Macro's search")
    struct MacroSearchTests {
        @Test func aWordSearchesTheCatalog() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            let screen = try HandLog.compose(app, "greek yog")
            #expect(!screen.searching && screen.text == "greek yog" && screen.earlier.isEmpty)
            let best = try #require(screen.matches.first)
            #expect(best.fullName == "Yogurt, Greek, plain, lowfat" && best.kind == "food" && screen.hasCatalog)
            #expect(best.name == "Greek yogurt, lowfat" && best.rest == "plain")
            #expect(best.amount == "1 container · 200 g" && best.kcal == 146 && best.protein == 20)
            #expect(best.marker == FoodMarker.of("Yogurt, Greek, plain, lowfat"))
            #expect(screen.matches.count == 3, "three at most")
            #expect(screen.matches[1].rest != nil, "what tells it from the first")
        }

        /// The first answer to a key is at once: nothing is looked for, and it says that there's more to find.
        @Test func theFirstAnswerDoesntSearch() throws {
            let app = try HandLog.app([HandLog.yogurt(170, at: HandLog.at(8, daysAgo: 1))], catalog: HandLog.usda)
            let searches = Searches(of: app)
            let first = try HandLog.compose(app, "greek yog", search: false)
            #expect(first.searching && searches.words.isEmpty)
            // Their own food, at the amount they last had.
            #expect(first.matches.map(\.name) == ["Greek yogurt, lowfat"] && first.matches[0].amount == "170 g" && first.matches[0].kcal == 124)

            let second = try HandLog.compose(app, "greek yog")
            #expect(!second.searching && searches.words == ["greek yog"])
            var best = second.matches[0]
            best.id = first.matches[0].id
            #expect(second.matches.count == 3 && best == first.matches[0], "their own stays first, at their own amount")
        }

        @Test func aLetterIsntSearchedFor() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            let searches = Searches(of: app)
            let screen = try HandLog.compose(app, "g")
            #expect(!screen.searching && screen.matches.isEmpty && searches.words.isEmpty)
        }

        @Test func anAnswerIsKeptUntilTheFoodsChange() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            let searches = Searches(of: app)
            _ = try HandLog.compose(app, "greek yog")
            _ = try HandLog.compose(app, "greek yog, toast")
            #expect(searches.words == ["greek yog", "toast"], "the first isn't searched for again")
            // Back to it: it has its answer at once.
            let back = try HandLog.compose(app, "greek yog", search: false)
            #expect(!back.searching && back.matches.count == 3 && searches.words.count == 2)
            #expect(back.matches[0].amount == "1 container · 200 g")

            // A food logged is one of theirs from then on, at the amount it had.
            try app.put([HandLog.yogurt(170, at: HandLog.now)], try HandLog.moment())
            #expect(try HandLog.compose(app, "greek yog", search: false).searching)
            #expect(try HandLog.compose(app, "greek yog").matches[0].amount == "170 g")
            #expect(searches.words == ["greek yog", "toast", "greek yog"])

            // A weigh-in changes none of them.
            _ = try app.debugSave("weighIn", nowMillis: HandLog.now, zoneID: HandLog.newYork)
            #expect(try !HandLog.compose(app, "greek yog", search: false).searching)
        }

        /// Food logged for later isn't one of theirs until it's eaten, which happens with nothing written.
        @Test func foodForLaterIsTheirsOnceItsEaten() throws {
            let later = HandLog.yogurt(170, at: HandLog.at(12))
            let app = try HandLog.app([later], catalog: HandLog.usda)
            #expect(try HandLog.compose(app, "greek yog").matches[0].amount == "1 container · 200 g")
            #expect(try HandLog.compose(app, "greek yog", at: HandLog.at(13)).matches[0].amount == "170 g")
        }

        /// Records read from the store again may have anything in them.
        @Test func foodsReadAgainAreRankedAgain() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            _ = try HandLog.compose(app, "greek yog")
            try app.database.save([HandLog.yogurt(170, at: HandLog.now)])
            app.records = nil
            #expect(try HandLog.compose(app, "greek yog").matches[0].amount == "170 g")
        }

        @Test func deletedFoodIsNoLongerTheirs() throws {
            let yogurt = HandLog.yogurt(170, at: HandLog.at(8, daysAgo: 1))
            let app = try HandLog.app([yogurt], catalog: HandLog.usda)
            #expect(try HandLog.compose(app, "greek yog").matches[0].amount == "170 g")
            _ = try HandLog.delete(app, [yogurt.id.uuidString])
            #expect(try HandLog.compose(app, "greek yog", search: false).matches.isEmpty)
            #expect(try HandLog.compose(app, "greek yog").matches[0].amount == "1 container · 200 g")
        }

        /// The last ones are kept, and a list longer than that still has them all.
        @Test func fortyAnswersAreKept() throws {
            var search = FoodSearch(catalog: FoodCatalog(usda: nil, off: nil, region: "us"))
            var searched: [String] = []
            search.beforeSearch = { searched.append($0) }
            let words = (0..<50).map { "z\(String(UnicodeScalar(97 + $0 / 26)!))\(String(UnicodeScalar(97 + $0 % 26)!))" }
            #expect(search.answers(to: words.joined(separator: ", "), searching: true).count == 50)
            #expect(searched.count == 50 && FoodSearch.Answers.kept == 40)

            searched = []
            for word in words.reversed().prefix(40) { _ = search.answers(to: word, searching: true) }
            #expect(searched.isEmpty)
            #expect(search.answers(to: words[9], searching: false).isEmpty)
            // Asked for again, one is new again: the next to go is another.
            _ = search.answers(to: words[10], searching: true)
            _ = search.answers(to: words[9], searching: true)
            #expect(search.answers(to: words[10], searching: false).count == 1 && search.answers(to: words[49], searching: false).isEmpty)
        }

        /// Android asks for it as the app leaves the screen. The next key is answered as the first was.
        @Test func aCallAfterReleasingMemoryStillAnswers() throws {
            let app = try HandLog.app([HandLog.yogurt(170, at: HandLog.at(8, daysAgo: 1))], catalog: HandLog.usda)
            app.releaseMemory()
            let before = try HandLog.compose(app, "greek yog, toast")
            let searches = Searches(of: app)
            app.releaseMemory()
            let first = try HandLog.compose(app, "greek yog", search: false)
            #expect(first.searching && first.matches.map(\.amount) == ["170 g"])
            let after = try HandLog.compose(app, "greek yog, toast")
            #expect(after.matches.map(\.fullName) == before.matches.map(\.fullName))
            #expect(after.earlier == before.earlier && after.header == before.header)
            #expect(searches.words.sorted() == ["greek yog", "toast"])
            #expect(try HandLog.send(app, "greek yog").receipt.kcal == 124)
        }

        /// What the catalog keeps between searches is most of it.
        @Test func theCatalogLetsGoOfItsMemoryToo() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            _ = try HandLog.compose(app, "chiken")
            #expect(app.catalog.spellings.withLock { !$0.isEmpty })
            app.releaseMemory()
            #expect(app.catalog.spellings.withLock { $0.isEmpty })
        }

        /// A line pasted without its spaces. No food has a word that long, and looking for this one would take the better part of a minute.
        @Test(.timeLimit(.minutes(1))) func anEndlessWordIsntSearchedFor() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            let searches = Searches(of: app)
            let endless = String(repeating: "\u{9BAD}\u{9C7C}\u{7096}\u{8C46}", count: 800)
            let short = String(endless.prefix(400))
            for text in [endless, short] {
                let screen = try HandLog.compose(app, text, search: false)
                #expect(!screen.searching && screen.matches.map(\.name) == [text] && screen.matches[0].kind == "unmatched")
                let logged = try HandLog.send(app, "300 kcal, \(text)")
                #expect(logged.receipt.kcal == 300 && logged.keeping.isEmpty && logged.find == text)
            }
            #expect(searches.words.isEmpty)
        }

        /// An empty path is how Kotlin says that there's none, and a file that isn't there one that didn't open. The words aren't said to be
        /// in no catalog then.
        @Test(arguments: ["", "/nonexistent/usda.db"]) func withNoCatalogQuickAddStillWorks(path: String) throws {
            let app = try HandLog.app(catalog: path)
            let screen = try HandLog.compose(app, "toast, 300 kcal")
            #expect(!screen.hasCatalog)
            #expect(screen.earlier.map(\.unmatched) == [true] && screen.foods == 1)
            #expect(screen.matches.map(\.kind) == ["quickAdd"] && screen.matches[0].kcal == 300 && screen.matches[0].amount == nil)
            let logged = try HandLog.send(app, "300 kcal")
            #expect(logged.receipt.kind == "logged" && logged.receipt.kcal == 300 && logged.keeping.isEmpty)
            #expect(try HandLog.stored(app).map(\.source) == [.quickAdd])
        }

        /// What a number typed comes to, the same in every region, as on iOS: a comma or a point between digits is the decimal mark, but
        /// for a comma with three digits after it, which marks thousands. Kotlin sends the words and never reads one.
        @Test(arguments: [
            ("bananas 1,5", "1½ servings · 189 g", 168), ("bananas 1.5", "1½ servings · 189 g", 168),
            ("0,5 bananas", "½ serving · 63 g", 56), ("rice 1,5 kg", "1500 g", 1_950), ("rice 1.5 kg", "1500 g", 1_950),
            ("rice 1,250 g", "1250 g", 1_625), ("milk 1½ cups", "1½ cups · 366 g", 223),
        ]) func aNumberReadsAsOnIOS(text: String, amount: String, kcal: Int) throws {
            let best = try #require(try HandLog.compose(try HandLog.app(catalog: HandLog.usda), text).matches.first)
            #expect(best.amount == amount && best.kcal == kcal)
        }

        /// The third is what a point for thousands comes to: a calorie, which its row says before it's logged.
        @Test(arguments: [("1250 kcal", 1_250), ("1,250 kcal", 1_250), ("1.250 kcal", 1), ("99,5 kcal", 100), ("300kcal", 300)])
        func caloriesReadAsOnIOS(text: String, kcal: Int) throws {
            let screen = try HandLog.compose(try HandLog.app(), text)
            #expect(screen.matches.map(\.kind) == ["quickAdd"] && screen.matches[0].kcal == kcal && screen.earlier.isEmpty)
        }
    }
}
