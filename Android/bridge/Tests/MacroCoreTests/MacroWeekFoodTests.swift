import BridgeSupport
import FoodDatabase
import Foundation
import NutritionEngine
import SystemCore
import SystemRecords
import Testing

@testable import MacroCore

/// Days that are logged in full with enough of everything, but for what a test leaves out, and the calls about them as Kotlin makes them.
enum HandWeek {
    typealias MacroAppTests = MacroCoreSuites.MacroAppTests

    /// Of each nutrient that's watched, enough a day for a man of 36.
    static let enough: [String: Double] = [
        "potassium": 3_500, "magnesium": 430, "calcium": 1_100, "iron": 19, "vitaminC": 95, "folate": 420, "vitaminB12": 3,
    ]

    /// A day's food in one bowl. `micros` go over what's enough, and nil is a bowl that lists none.
    static func bowl(
        _ ago: Int, _ name: String = "Bowl", kcal: Double = 2_600, micros: [String: Double]? = [:], fiber: Double? = 45, sodium: Double? = 1_500,
        processing: Processing? = .whole, fermented: Bool = true
    ) -> FoodEntry {
        let date = MacroAppTests.date(HandLog.at(13, daysAgo: ago))
        return FoodEntry(
            date: date, day: HandPlan.day(-ago), name: name, amountLabel: "1 bowl",
            nutrients: Nutrients(kcal: kcal, protein: 180, carbs: 250, fat: 80, fiber: fiber, saturatedFat: 15, sodium: sodium),
            micros: micros.map { enough.merging($0) { $1 } }, processing: processing, fermented: fermented, source: .search, updatedAt: date)
    }

    /// Someone set up 30 days ago whose last days are logged in full with these foods.
    static func app(days: Int = 5, catalog: String = "", path: String? = nil, _ foods: (Int) -> [FoodEntry]) throws -> MacroApp {
        let app = try HandLog.app(path: path, catalog: catalog)
        try app.database.save((1...days).flatMap(foods))
        try app.database.save(
            (1...days).map { DayStatus(day: HandPlan.day(-$0), state: .complete, updatedAt: MacroAppTests.date(HandLog.at(20, daysAgo: $0))) })
        app.forgetRecords()
        return app
    }

    /// A week with too little magnesium and, unless it's `fermented`, nothing fermented in it, over the catalog the app ships.
    static func short(fermented: Bool = true, catalog: String = HandLog.usda) throws -> MacroApp {
        try app(catalog: catalog) { [bowl($0, micros: ["magnesium": 100], fermented: fermented)] }
    }

    /// Has each of the last five days' capsule hold this much.
    static func take(_ name: String, _ ingredient: String, mg: Double, _ app: MacroApp) throws {
        let capsule = Supplement(
            facts: SupplementFacts(
                id: "custom:\(name)", name: name, servingCount: 1, unit: "capsule",
                ingredients: [SupplementIngredient(name: ingredient, amount: mg, unit: "mg")], source: .label))
        try app.database.save(
            (1...5).map { ago in
                let morning = MacroAppTests.date(HandLog.at(8, daysAgo: ago))
                return SupplementLog(supplement: capsule, doseID: nil, date: morning, day: HandPlan.day(-ago), count: 1, updatedAt: morning)
            })
        app.forgetRecords()
    }

    // MARK: The calls

    static func food(_ app: MacroApp, away: [MacroPutAway] = [], search: Bool = true, at millis: Int64 = HandLog.now) throws -> MacroWeekFood {
        let request = BridgeJSON.string(MacroWeekFoodRequest(hidden: away, search: search))
        return try HandLog.decode(app.weekFoodJSON(requestJSON: request, nowMillis: millis, zoneID: HandLog.newYork))
    }

    static func log(_ app: MacroApp, _ id: String?, action: String = UUID().uuidString, at millis: Int64 = HandLog.now) throws -> MacroReceipt {
        let request = BridgeJSON.string(MacroFixRequest(action: action, id: try #require(id)))
        return try HandLog.decode(app.logFixJSON(requestJSON: request, nowMillis: millis, zoneID: HandLog.newYork))
    }

    static func putAway(_ app: MacroApp, _ key: String, _ away: [MacroPutAway] = [], at millis: Int64 = HandLog.now) throws -> [MacroPutAway] {
        let request = BridgeJSON.string(MacroPutAwayRequest(key: key, hidden: away))
        let list: MacroPutAwayList = try HandLog.decode(app.putAwayJSON(requestJSON: request, nowMillis: millis, zoneID: HandLog.newYork))
        return list.hidden
    }

    static func nutrients(_ app: MacroApp, at millis: Int64 = HandLog.now) throws -> MacroNutrientsScreen {
        try HandLog.decode(app.nutrientsJSON(nowMillis: millis, zoneID: HandLog.newYork))
    }

    /// Each search for a fix's food, from now on.
    final class Looks {
        var wants: [FixesOnOffer.Want] = []

        init(of app: MacroApp) { app.fixes.beforeLooking = { [unowned self] in wants.append($0) } }
    }
}

extension MacroCoreSuites {
    /// This week's food through the bridge. What it calls for is NutritionEngine's (`WeekFoodTests`), and which food FoodLogging's
    /// (`FoodFixesTests`): these are about whose week it is, when a food is looked for, what a tap logs, and what's put away.
    @Suite("Macro's week of food")
    struct MacroWeekFoodTests {
        static let magnesium = FixesOnOffer.Want.nutrient("magnesium")
        static let threeDays: Int64 = 3 * 86_400_000

        // MARK: The numbers

        @Test func beforeSetupTheresNothing() throws {
            let app = try MacroApp(path: "", catalogPath: "", inMemory: true)
            #expect(try HandWeek.food(app) == MacroWeekFood(revision: 0, analysis: app.analyses, today: HandLog.today, finding: false))
        }

        @Test func twoDaysSayNothing() throws {
            let two = try HandWeek.food(try HandWeek.app(days: 2) { [HandWeek.bowl($0, micros: ["magnesium": 100], fermented: false)] })
            #expect(two.numbers == nil && two.fix == nil && !two.finding)
            let three = try HandWeek.food(try HandWeek.app(days: 3) { [HandWeek.bowl($0, micros: ["magnesium": 100], fermented: false)] })
            #expect(three.numbers?.days == 3 && three.fix?.kind == "low" && three.fix?.nutrient == "magnesium")
        }

        @Test func theWeeksNumbers() throws {
            let app = try HandWeek.app { ago in
                [
                    HandWeek.bowl(ago, kcal: 1_950, fiber: 27.4, fermented: ago > 3),
                    HandWeek.bowl(ago, "Cola", kcal: 650, micros: nil, fiber: 0, sodium: 0, processing: .ultraProcessed, fermented: false),
                ]
            }
            let numbers = try #require(try HandWeek.food(app).numbers)
            #expect(numbers.ultra == MacroWeekUltra(percent: 25, aim: 20, share: 0.25, mark: 0.2, status: "fair"))
            #expect(numbers.days == 5 && numbers.fermentedDays == 2 && numbers.fermentedShare == 0.4)
            let fiber = try #require(numbers.fiber)
            #expect(fiber.label == "Fiber" && fiber.shown == 27 && fiber.amount == MacroQuantity(value: 27, unit: "g"))
            #expect(fiber.share == 27.4 / (app.analysed?.analysis?.micros.reading("fiber")?.target ?? 0))
        }

        @Test func theUltraProcessedShareIsUnknownWhenLittleSays() throws {
            let app = try HandWeek.app { [HandWeek.bowl($0, kcal: 1_300), HandWeek.bowl($0, "Stew", kcal: 1_300, processing: nil)] }
            let numbers = try #require(try HandWeek.food(app).numbers)
            #expect(numbers.ultra == nil && numbers.fermentedDays == 5)
        }

        // MARK: What it calls for

        @Test func aNutrientOverItsLimitNamesItsFoods() throws {
            let app = try HandWeek.app { [HandWeek.bowl($0, "Ramen", kcal: 1_600, sodium: 3_000), HandWeek.bowl($0, "Rice", kcal: 1_000)] }
            let fix = try #require(try HandWeek.food(app).fix)
            #expect(fix.kind == "high" && fix.key == "sodium" && fix.nutrient == "Sodium" && fix.sources == ["Ramen", "Rice"])
            #expect(fix.food == nil && fix.says == Micronutrients.info("sodium")?.why, "no food is offered for what's over")
        }

        @Test func aSwapNamesTheFoodAndWhatToHave() throws {
            let app = try HandWeek.app { [HandWeek.bowl($0, "Cookies, chocolate chip, commercially prepared", processing: .ultraProcessed)] }
            let food = try HandWeek.food(app)
            let fix = try #require(food.fix)
            let source = try #require(app.analysed?.analysis?.quality.ultraSources.first)
            #expect(fix.kind == "ultra" && fix.key == "quality.ultra" && fix.sources == ["Cookies, chocolate chip"] && fix.food == nil)
            #expect(fix.says == QualitySwap.advice(for: source) && food.numbers?.ultra?.status == "off" && !food.finding)
        }

        /// It's Up next's to say, and not food advice.
        @Test func pastASafeLimitIsntAmongTheFood() throws {
            let app = try HandWeek.app { [HandWeek.bowl($0)] }
            try HandWeek.take("Zinc 50", "Zinc", mg: 50, app)
            #expect(try HandWeek.food(app).fix == nil)
            let zinc = try #require(try HandWeek.nutrients(app).bands.first?.rows.first)
            #expect(zinc.key == "zinc" && zinc.standing == "overLimit" && zinc.upper == MacroQuantity(value: 40, unit: "mg"))
            #expect(zinc.supplements == MacroQuantity(value: 50, unit: "mg") && zinc.sources == ["Zinc 50"])
        }

        // MARK: Its food

        /// The first answer comes before the catalog is read, with why it matters where the food will be.
        @Test func theFixIsLookedForOnce() throws {
            let app = try HandWeek.short()
            let looks = HandWeek.Looks(of: app)
            let first = try HandWeek.food(app, search: false)
            #expect(first.finding && first.fix?.food == nil && first.fix?.says == Micronutrients.info("magnesium")?.why && looks.wants.isEmpty)
            let found = try HandWeek.food(app)
            let food = try #require(found.fix?.food)
            #expect(!found.finding && looks.wants == [Self.magnesium])
            #expect(!food.yours && !food.portion.text.isEmpty && !food.portion.unit.isEmpty)
            #expect(food.adds?.unit == "mg" && (food.adds?.value ?? 0) >= 420.0 / 6, "a sixth of what a day needs")
            for search in [true, false] { #expect(try HandWeek.food(app, search: search, at: HandLog.now + HandLog.hour).fix?.food == food) }
            #expect(looks.wants.count == 1)
        }

        /// The one found before stays on the page while it's looked for again.
        @Test func anotherFoodOfTheirOwnHasItLookedForAgain() throws {
            let app = try HandWeek.short()
            let looks = HandWeek.Looks(of: app)
            let food = try #require(try HandWeek.food(app).fix?.food)
            try app.put([HandLog.yogurt(170, at: HandLog.at(8))], HandLog.moment())
            let meanwhile = try HandWeek.food(app, search: false)
            #expect(meanwhile.finding && meanwhile.fix?.food == food && looks.wants.count == 1)
            #expect(try !HandWeek.food(app).finding && looks.wants.count == 2)
        }

        /// For the day: what's needed may have moved by the next.
        @Test func findingNoneIsKept() throws {
            let app = try HandWeek.short(catalog: "")
            let looks = HandWeek.Looks(of: app)
            for _ in 1...3 {
                let food = try HandWeek.food(app)
                #expect(food.fix?.kind == "low" && food.fix?.food == nil && !food.finding)
            }
            #expect(looks.wants == [Self.magnesium])
            let tomorrow = HandLog.at(9, daysAgo: -1)
            #expect(try HandWeek.food(app, search: false, at: tomorrow).finding && !HandWeek.food(app, at: tomorrow).finding)
            #expect(looks.wants == [Self.magnesium, Self.magnesium])
        }

        /// Only the shortest nutrient has a food, as on iOS.
        @Test func theNextOneAfterThatPutAwayHasNoFood() throws {
            let app = try HandWeek.app(catalog: HandLog.usda) { [HandWeek.bowl($0, micros: ["magnesium": 100, "calcium": 500])] }
            let looks = HandWeek.Looks(of: app)
            let away = try HandWeek.putAway(app, "magnesium")
            let next = try HandWeek.food(app, away: away)
            #expect(next.fix?.key == "calcium" && next.fix?.food == nil && !next.finding && looks.wants.isEmpty)
        }

        // MARK: The tap

        @Test func theTapLogsTheFoodOnScreen() throws {
            let app = try HandWeek.short()
            let food = try #require(try HandWeek.food(app).fix?.food)
            // Something else is found for it before the tap.
            app.fixes.keep(nil, for: Self.magnesium, on: HandPlan.day(0))
            let before = Set(try HandLog.stored(app).map(\.id))
            let receipt = try HandWeek.log(app, food.id, at: HandLog.now + 1)
            let logged = try HandLog.stored(app).filter { !before.contains($0.id) }
            #expect(receipt.kind == "logged" && receipt.undo != nil && logged.count == 1)
            let entry = try #require(logged.first)
            #expect(entry.foodID.map { food.id.hasPrefix("\($0)|") } == true && FoodLabel.firstTwoParts(entry.name) == food.name)
            #expect(entry.amountLabel.hasPrefix("\(food.portion.text) \(food.portion.unit) · ") && entry.source == .search)
            #expect(entry.day.iso == HandLog.today && entry.date.wholeMilliseconds == HandLog.now + 1)
            #expect(MacroQuantity(entry.micros?["magnesium"] ?? 0, .mg) == food.adds)
        }

        @Test func theSameActionLogsOnce() throws {
            let app = try HandWeek.short()
            let id = try HandWeek.food(app).fix?.food?.id
            let action = UUID().uuidString
            let first = try HandWeek.log(app, id, action: action)
            let count = try HandLog.stored(app).count
            let second = try HandWeek.log(app, id, action: action)
            #expect(!first.repeated && second.repeated && second.kind == "logged" && second.undo == first.undo)
            #expect(try HandLog.stored(app).count == count)
        }

        /// The app was closed for room with the row on screen. The next process has offered nothing, so nothing is logged, and never
        /// another food: what's offered then has the same name only for the same food at the same portion.
        @Test func anotherProcessesOfferIsTooLate() throws {
            let id = try HandWeek.food(try HandWeek.short()).fix?.food?.id
            let next = try HandWeek.short()
            let count = try HandLog.stored(next).count
            #expect(try HandWeek.log(next, id).kind == "tooLate")
            // It finds another food this time.
            next.fixes.keep(Self.another(next), for: Self.magnesium, on: HandPlan.day(0))
            let other = try HandWeek.food(next, search: false).fix?.food?.id
            #expect(other != nil && other != id)
            #expect(try HandWeek.log(next, id).kind == "tooLate" && HandLog.stored(next).count == count)
        }

        /// Some other food at some other portion.
        private static func another(_ app: MacroApp) -> FixesOnOffer.Fix? {
            app.catalog.food(id: "usda:170903").map { food in
                let grams = FoodUnits.units(for: food).first { $0.id == "g" }
                return FixesOnOffer.Fix(food: food, unit: grams ?? FoodUnits.units(for: food)[0], count: 150, yours: true)
            }
        }

        @Test func aFixOfferedLongAgoIsTooLate() throws {
            let app = try HandWeek.short()
            let fix = try #require(Self.another(app))
            var fixes = FixesOnOffer()
            let ids = (1...9).map { count in
                var fix = fix
                fix.count = Double(count)
                return fixes.offer(fix)
            }
            #expect(Set(ids).count == 9 && fixes.offered(ids[0]) == nil)
            #expect(ids.dropFirst().compactMap { fixes.offered($0)?.count } == (2...9).map(Double.init))
        }

        /// A food's numbers put right since the row was shown: it's too late for the row, also for a Log of it that couldn't be saved before.
        /// The food is looked for again and offered as another, at the person's numbers.
        @Test func aFoodCorrectedSinceIsTooLate() throws {
            let app = try HandWeek.short()
            let before = try HandWeek.food(app)
            let row = try #require(before.fix?.food)
            let action = UUID().uuidString
            app.breakWrites(of: FoodEntry.self)
            #expect(throws: MacroCoreError.self) { try HandWeek.log(app, row.id, action: action) }
            app.mend()
            let count = try HandLog.stored(app).count

            let id = try #require(row.id.split(separator: "|").first).description
            var numbers = try NumbersSheet(try AmountSheet(app, food: id))
            try numbers.type(\.name, "From the shop")
            let saved = try numbers.save()
            #expect(saved.kind == "saved" && saved.status.revision > before.revision)
            #expect(try HandWeek.log(app, row.id, action: action).kind == "tooLate")
            #expect(try HandWeek.log(app, row.id).kind == "tooLate" && HandLog.stored(app).count == count)

            let meanwhile = try HandWeek.food(app, search: false)
            #expect(meanwhile.finding && meanwhile.fix != nil && meanwhile.fix?.food == nil, "the one from before isn't shown while it's looked for")
            #expect(try meanwhile.revision == saved.status.revision && HandWeek.nutrients(app).revision == saved.status.revision)
            let next = try #require(try HandWeek.food(app).fix?.food)
            #expect(next.id != row.id)
            #expect(try HandWeek.log(app, next.id).kind == "logged" && HandLog.stored(app).count == count + 1)
        }

        /// It changes which foods come first, so it's looked for again, and no number of the one on screen.
        @Test func aStarLeavesTheRowAsItIs() throws {
            let app = try HandWeek.short()
            let row = try #require(try HandWeek.food(app).fix?.food)
            #expect(try HandLog.favorite(app, true, try #require(row.id.split(separator: "|").first).description).on)
            #expect(try HandWeek.food(app, search: false).finding)
            #expect(try HandWeek.log(app, row.id).kind == "logged")
        }

        // MARK: Done for the day

        @Test func loggingTheFixIsDoneForToday() throws {
            let app = try HandWeek.short()
            #expect(try HandWeek.log(app, try HandWeek.food(app).fix?.food?.id).kind == "logged")
            // It's theirs by now, so it's looked for again; the row is gone before that and after.
            for search in [false, true] { #expect(try HandWeek.food(app, search: search).fix == nil) }
            // The week's numbers have it tomorrow, and until then it's still short.
            #expect(try HandWeek.food(app, at: HandLog.at(9, daysAgo: -1)).fix?.key == "magnesium")
        }

        @Test func undoTakesTheFixBackAndTheRowReturns() throws {
            let app = try HandWeek.short()
            let row = try #require(try HandWeek.food(app).fix)
            let receipt = try HandWeek.log(app, row.food?.id)
            #expect(try HandWeek.food(app).fix == nil)
            #expect(try HandLog.undo(app, receipt.undo).kind == "undone")
            #expect(try HandWeek.food(app).fix == row)
        }

        /// With the nutrient's food logged it's the fermented one's turn, whose food is looked for in the same answer.
        @Test func aFermentedFoodComesNext() throws {
            let app = try HandWeek.short(fermented: false)
            #expect(try HandWeek.log(app, try HandWeek.food(app).fix?.food?.id).kind == "logged")
            let looks = HandWeek.Looks(of: app)
            let next = try HandWeek.food(app)
            let food = try #require(next.fix?.food)
            #expect(next.fix?.kind == "fermented" && next.fix?.key == "quality.fermented" && !next.finding && food.adds == nil)
            #expect(looks.wants == [Self.magnesium, .fermented])
            #expect(try HandWeek.log(app, food.id).kind == "logged")
            #expect(try HandWeek.food(app).fix == nil, "something fermented today is enough")
        }

        // MARK: Put away

        @Test func putAwayAndTheNextOneShows() throws {
            let app = try HandWeek.app {
                [HandWeek.bowl($0, micros: ["magnesium": 100, "calcium": 500], processing: .ultraProcessed, fermented: false)]
            }
            var away: [MacroPutAway] = []
            var keys: [String] = []
            // One more than there are, so that one that stays up is a failure and not a test without an end.
            for _ in 1...5 {
                guard let key = try HandWeek.food(app, away: away).fix?.key else { break }
                keys.append(key)
                away = try HandWeek.putAway(app, key, away)
                #expect(away.last == MacroPutAway(key: key, untilMillis: HandLog.now + Self.threeDays))
            }
            #expect(keys == ["quality.ultra", "magnesium", "calcium", "quality.fermented"] && away.map(\.key) == keys)
        }

        @Test func threeDaysLaterItsBack() throws {
            let app = try HandWeek.short(catalog: "")
            let away = try HandWeek.putAway(app, "magnesium")
            #expect(try HandWeek.food(app, away: away, at: HandLog.now + Self.threeDays - 1).fix == nil)
            #expect(try HandWeek.food(app, away: away, at: HandLog.now + Self.threeDays).fix?.key == "magnesium")
        }

        /// The list doesn't grow for as long as the app is used. Put away again, something is once in it.
        @Test func whatIsOverIsLeftOutOfTheList() throws {
            let app = try HandLog.app()
            let day: Int64 = 86_400_000
            let first = try HandWeek.putAway(app, "iron")
            let second = try HandWeek.putAway(app, "zinc", first, at: HandLog.now + 2 * day)
            #expect(second.map(\.key) == ["iron", "zinc"])
            let third = try HandWeek.putAway(app, "zinc", second, at: HandLog.now + 3 * day)
            #expect(third == [MacroPutAway(key: "zinc", untilMillis: HandLog.now + 6 * day)])
            #expect(try HandWeek.putAway(app, "quality.fermented", third, at: HandLog.now + 3 * day).map(\.key) == ["zinc", "quality.fermented"])
        }

        @Test func puttingAwayWritesNothing() throws {
            let app = try HandLog.app()
            app.beforeRead = {
                Issue.record("The store was read")
                return nil
            }
            app.beforeSave = { Issue.record("\($0) was saved") }
            #expect(try HandWeek.putAway(app, "quality.ultra").count == 1)
        }

        /// What's refused ends in the log, where a nutrient, a food and what was put away don't belong.
        @Test(arguments: ["quality.sweets", "magnesium ", ""]) func anUnknownKeyIsRefused(key: String) throws {
            let app = try HandLog.app()
            let error = #expect(throws: MacroCoreError.self) { try HandWeek.putAway(app, key, [MacroPutAway(key: "iron", untilMillis: 1)]) }
            guard case .invalidRequest(let words) = error else {
                Issue.record("\(String(describing: error))")
                return
            }
            #expect(!words.contains("iron") && (key.isEmpty || !words.contains(key)))
        }

        @Test func noFoodInWhatARefusalSays() throws {
            let app = try HandLog.app()
            for sent in [#"{"action":"x","id":"usda:170903|g|150"}"#, #"{"id":"usda:170903|g|150"}"#] {
                let error = #expect(throws: MacroCoreError.self) {
                    try app.logFixJSON(requestJSON: sent, nowMillis: HandLog.now, zoneID: HandLog.newYork)
                }
                #expect(!"\(String(describing: error))".contains("170903"))
            }
        }

        // MARK: Another person's records

        /// What was found and offered was for the week there was.
        @Test func aRestoresWeekIsLookedAtAnew() throws {
            let app = try HandWeek.short()
            let before = try HandWeek.food(app)
            let backedUp = try HandWeek.app { [HandWeek.bowl($0, micros: ["calcium": 300])] }
            let status = try #require(try HandData.restore(app, from: backedUp).status)
            #expect(app.fixes[Self.magnesium] == nil && app.fixes.isDue(Self.magnesium, on: HandPlan.day(0)))
            #expect(try HandWeek.log(app, before.fix?.food?.id).kind == "tooLate")
            #expect(status.revision > before.revision, "which is what the pages are read again by")
            #expect(try HandWeek.food(app).revision == status.revision && HandWeek.nutrients(app).revision == status.revision)
        }

        @Test func anErasedPersonsFoodIsntTheNextOnes() throws {
            let app = try HandWeek.short()
            let id = try HandWeek.food(app).fix?.food?.id
            _ = try HandData.erase(app)
            #expect(try HandWeek.food(app).fix == nil && HandWeek.log(app, id).kind == "tooLate")
            #expect(try app.database.all(FoodEntry.self).isEmpty)
        }
    }
}
