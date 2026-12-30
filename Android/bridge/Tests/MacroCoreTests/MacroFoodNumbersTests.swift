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

/// "Your numbers" over an amount sheet, as Kotlin has it: it sends what's typed with each request, beside the copy it opened with, and has
/// the numbers it's given in the phone's own mark.
struct NumbersSheet {
    var sheet: AmountSheet
    var editor: MacroFoodEditor

    init(_ sheet: AmountSheet, mark: String = ".") throws {
        self.sheet = sheet
        editor = try #require(try HandLog.editor(sheet.app, MacroFoodEditorRequest(amount: sheet.request)))
        for field in [\MacroFoodTyped.kcal, \.protein, \.carbs, \.fat] {
            editor.typed[keyPath: field] = editor.typed[keyPath: field].replacingOccurrences(of: ".", with: mark)
        }
        editor.typed.mark = mark
    }

    mutating func type(_ field: WritableKeyPath<MacroFoodTyped, String>, _ text: String) throws {
        var typed = editor.typed
        typed[keyPath: field] = text
        editor = try #require(
            try HandLog.editor(sheet.app, MacroFoodEditorRequest(amount: sheet.request, copy: editor.copy, typed: typed)))
    }

    /// A package's numbers: 120 kcal and 2 g of protein.
    mutating func typePackage(kcal: String = "120") throws {
        for (field, text) in [(\MacroFoodTyped.kcal, kcal), (\.protein, "2"), (\.carbs, "25"), (\.fat, "0.5")] { try type(field, text) }
    }

    /// The same save again when it's of the same `action`.
    func save(_ action: String = UUID().uuidString, catalogs: Bool = false, at millis: Int64 = HandLog.now) throws -> MacroFoodSaved {
        let save = MacroFoodSave(action: action, amount: sheet.request, copy: editor.copy, typed: catalogs ? nil : editor.typed)
        return try HandLog.decode(sheet.app.saveFoodJSON(requestJSON: BridgeJSON.string(save), nowMillis: millis, zoneID: HandLog.newYork))
    }
}

extension HandLog {
    static func editor(_ app: MacroApp, _ request: MacroFoodEditorRequest, at millis: Int64 = now) throws -> MacroFoodEditor? {
        let screen: MacroFoodEditorScreen = try decode(
            app.foodEditorJSON(requestJSON: BridgeJSON.string(request), nowMillis: millis, zoneID: newYork))
        return screen.editor
    }

    static func favorite(_ app: MacroApp, _ on: Bool, _ food: String = bananaID, at millis: Int64 = now) throws -> MacroFavorite {
        let change = BridgeJSON.string(MacroFavoriteChange(food: food, on: on))
        return try decode(app.favoriteJSON(requestJSON: change, nowMillis: millis, zoneID: newYork))
    }

    static func corrections(_ app: MacroApp) throws -> [FoodCorrection] { try app.database.all(FoodCorrection.self) }

    /// A banana to log, and its numbers as they open for so much of it.
    static func bananaNumbers(_ app: MacroApp, _ unit: String = "g", _ keys: String = "100", mark: String = ".") throws -> NumbersSheet {
        var sheet = try AmountSheet(app, food: bananaID)
        if sheet.amount.unit != unit { try sheet.press(.unit, unit) }
        try sheet.type(keys)
        return try NumbersSheet(sheet, mark: mark)
    }
}

extension MacroCoreSuites {
    /// A food's numbers put right, and its star. What the fields open with and what they come to are FoodLogging's (`FoodNumbersTests`): these
    /// are about which food and which amount they're of, what's written over what, and what the amount sheet has after it.
    @Suite("Macro's food numbers")
    struct MacroFoodNumbersTests {
        /// USDA's medium banana, of 118 g.
        static let medium = "portion:6"

        private static func app(_ entries: [FoodEntry] = []) throws -> MacroApp { try HandLog.app(entries, catalog: HandLog.usda) }

        // MARK: - As they open

        @Test func theEditorOpensOnWhatsOnScreen() throws {
            let app = try Self.app()
            let editor = try HandLog.bananaNumbers(app, Self.medium, "1").editor
            #expect(
                editor.typed == MacroFoodTyped(name: "Bananas, raw", brand: "", kcal: "105", protein: "1.3", carbs: "26.9", fat: "0.4", mark: "."))
            #expect(editor.short == "Bananas" && editor.marker == FoodMarker.of("Bananas, raw") && editor.per == "1 medium · 118 g")
            #expect(!editor.own && editor.catalog == nil && editor.refused.isEmpty && !editor.tooMuch && editor.canSave)
            var renamed = try HandLog.bananaNumbers(app)
            try renamed.type(\.name, "Coffee")
            #expect(
                renamed.editor.marker == FoodMarker.of("Coffee") && renamed.editor.short == "Bananas", "the marker follows the name as it's typed")
            #expect(try HandLog.bananaNumbers(app, "g", "1500").editor.typed.kcal == "1335", "with no comma, which would be a decimal mark to some")

            try HandLog.correct(app)
            let corrected = try HandLog.bananaNumbers(app).editor
            #expect(corrected.typed.kcal == "120" && corrected.catalog == "usda" && !corrected.own && corrected.copy != editor.copy)

            let granola = HandLog.granola()
            try app.put([granola], try HandLog.moment())
            let own = try NumbersSheet(try AmountSheet(app, food: granola.food.id)).editor
            #expect(own.own && own.catalog == nil && own.typed.name == "Granola" && own.typed.kcal == "450")

            // One that's logged opens at what the food says for that much, whatever it was logged at.
            let eaten = HandLog.banana(at: HandLog.at(8))
            try app.put([eaten], try HandLog.moment())
            let logged = try NumbersSheet(try AmountSheet(app, entry: eaten)).editor
            #expect(logged.typed.kcal == "180" && logged.per == "150 g" && logged.copy == corrected.copy)
        }

        /// They're for the amount named above them, and never for one that's counted in calories, which are what's changing.
        @Test func theNumbersAreForTheAmountOnScreen() throws {
            let app = try Self.app()
            var half = try HandLog.bananaNumbers(app, Self.medium, "½")
            #expect(half.editor.per == "½ medium · 59 g" && half.editor.typed.kcal == "53")
            let calories = try HandLog.bananaNumbers(app, "kcal", "200").editor
            #expect(calories.per == "100 g" && calories.typed.kcal == "89")
            var none = try AmountSheet(app, food: HandLog.bananaID)
            try none.press(.unit, "g")
            try none.press(.delete)
            #expect(!none.amount.canSave && none.amount.canEdit)
            #expect(try NumbersSheet(none).editor.per == "100 g")

            try half.type(\.kcal, "59")
            #expect(try half.save().kind == "saved")
            let corrected = try #require(try HandLog.corrections(app).first).food
            #expect(abs(corrected.nutrients.kcal - 100) < 0.001, "59 kcal in 59 g")
        }

        @Test func aFoodWithNoneOfItsOwnHasNoPencil() throws {
            let pasta = HandLog.food("Restaurant pasta", 800, at: HandLog.at(8))
            let banana = HandLog.banana(at: HandLog.at(9))
            let bowl = SavedMeal(name: "Fruit bowl", from: [banana], updatedAt: MacroAppTests.date(HandLog.at(9)))
            let app = try HandLog.app([pasta, banana], meals: [bowl], catalog: HandLog.usda)
            #expect(try AmountSheet(app, entry: banana).amount.canEdit)

            let unknown = try AmountSheet(app, entry: pasta)
            #expect(!unknown.amount.canEdit)
            #expect(try HandLog.editor(app, MacroFoodEditorRequest(amount: unknown.request)) == nil)

            let inMeal = MacroAmountRequest(entry: bowl.foods[0].id.uuidString, meal: bowl.id.uuidString)
            #expect(try HandLog.amount(app, inMeal)?.canEdit == false)
            #expect(throws: MacroCoreError.self) { try HandLog.editor(app, MacroFoodEditorRequest(amount: inMeal)) }

            // One that has gone closes the page.
            #expect(try HandLog.editor(app, MacroFoodEditorRequest(amount: MacroAmountRequest(food: "off:0001"))) == nil)
        }

        // MARK: - What's typed

        @Test func onlyFourNumbersChange() throws {
            let app = try Self.app()
            var numbers = try HandLog.bananaNumbers(app)
            try numbers.typePackage()
            try numbers.type(\.name, " Bananas, small ")
            try numbers.type(\.brand, "Corner Kitchen")
            #expect(try numbers.save().kind == "saved")
            let correction = try #require(try HandLog.corrections(app).first)
            var expected = try #require(app.catalog.food(id: HandLog.bananaID))
            (expected.name, expected.brand) = ("Bananas, small", "Corner Kitchen")
            (expected.nutrients.kcal, expected.nutrients.protein, expected.nutrients.carbs, expected.nutrients.fat) = (120, 2, 25, 0.5)
            #expect(correction.food == expected && correction.updatedAt == MacroAppTests.date(HandLog.now))
            #expect(expected.nutrients.fiber == 2.6 && !expected.extras.isEmpty)

            // And what's logged of it from then on.
            #expect(try HandLog.send(app, "banana small 100 g").receipt.kcal == 120)
            #expect(try HandLog.stored(app).first?.nutrients.fiber == 2.6)
        }

        @Test(arguments: [
            ("abc", true), ("", false), ("  ", false), ("-5", true), ("1000001", true), ("1,000,001", true), ("1e2", true), ("12 kcal", true),
        ]) func whatIsntANumberIsntSaved(kcal: String, isRefused: Bool) throws {
            let app = try Self.app()
            var numbers = try HandLog.bananaNumbers(app)
            try numbers.type(\.kcal, kcal)
            #expect(numbers.editor.refused == (isRefused ? ["kcal"] : []) && !numbers.editor.canSave && !numbers.editor.tooMuch)
            #expect(numbers.editor.typed.kcal == kcal)
            let revision = app.revision
            let saved = try numbers.save()
            #expect(saved.kind == "notSaved" && saved.amount == numbers.sheet.amount && saved.editor == nil)
            #expect(try HandLog.corrections(app).isEmpty)
            #expect(app.revision == revision)
        }

        /// The other three are none when they're left blank, as on a label that doesn't list one.
        @Test func aBlankMacroIsNone() throws {
            let app = try Self.app()
            var numbers = try HandLog.bananaNumbers(app)
            try numbers.type(\.fat, "x")
            try numbers.type(\.protein, "1000001")
            #expect(numbers.editor.refused == ["protein", "fat"] && !numbers.editor.canSave, "in the order they stand")
            try numbers.type(\.fat, " ")
            try numbers.type(\.protein, "1½")
            #expect(numbers.editor.refused.isEmpty && numbers.editor.canSave)
            try numbers.type(\.name, "  ")
            #expect(!numbers.editor.canSave && numbers.editor.refused.isEmpty)
            #expect(try numbers.save().kind == "notSaved")
            try numbers.type(\.name, "Bananas")
            #expect(try numbers.save().kind == "saved")
            let food = try #require(try HandLog.corrections(app).first).food
            #expect(food.nutrients.protein == 1.5 && food.nutrients.fat == 0 && food.nutrients.kcal == 89)
        }

        /// Every field reads, and no food has that much in a gram.
        @Test func aMillionInAGramIsTooMuch() throws {
            let app = try Self.app()
            var numbers = try HandLog.bananaNumbers(app, "g", "1")
            try numbers.type(\.kcal, "900000")
            #expect(numbers.editor.tooMuch && numbers.editor.refused.isEmpty && !numbers.editor.canSave)
            #expect(try numbers.save().kind == "notSaved")
        }

        /// By the phone's own mark, as a quick add's are. iOS reads "1,000" as 1.
        @Test(arguments: [
            ("1,000", ".", 1_000.0), ("1,000", ",", 1), ("1.000", ",", 1_000), ("1 000", ",", 1_000), ("120.5", ".", 120.5), ("120,5", ",", 120.5),
        ]) func aThousandIsAThousand(typed: String, mark: String, kcal: Double) throws {
            let app = try Self.app()
            var numbers = try HandLog.bananaNumbers(app, mark: mark)
            try numbers.type(\.kcal, typed)
            #expect(numbers.editor.canSave && numbers.editor.typed.mark == mark)
            #expect(try numbers.save().kind == "saved")
            let food = try #require(try HandLog.corrections(app).first).food
            #expect(abs(food.nutrients.kcal - kcal) < 0.001 && abs(food.nutrients.protein - 1.1) < 0.001)
        }

        // MARK: - What's written

        @Test(arguments: [".", ","]) func unchangedNothingIsWritten(mark: String) throws {
            let app = try Self.app()
            let numbers = try HandLog.bananaNumbers(app, Self.medium, "1", mark: mark)
            #expect(numbers.editor.typed.protein == "1\(mark)3")
            let revision = app.revision
            let saved = try numbers.save()
            #expect(saved.kind == "unchanged" && saved.amount == numbers.sheet.amount && saved.editor == nil)
            #expect(try HandLog.corrections(app).isEmpty)
            #expect(try numbers.save(catalogs: true).kind == "unchanged", "it has the catalog's")
            #expect(app.revision == revision)

            // Typed over with what it said is nothing changed either.
            let granola = HandLog.granola(at: HandLog.at(8))
            try app.put([granola], try HandLog.moment())
            var own = try NumbersSheet(try AmountSheet(app, food: granola.food.id), mark: mark)
            try own.type(\.kcal, "4")
            try own.type(\.kcal, "450")
            #expect(try own.save().kind == "unchanged")
            #expect(try app.database.all(CustomFoodRecord.self) == [granola])
        }

        /// It keeps its id, where it's from and everything the page doesn't show, and there's no correction of it.
        @Test func anOwnFoodIsChangedInPlace() throws {
            let granola = HandLog.granola(at: HandLog.at(8))
            var eaten = HandLog.food("Granola", 225, at: HandLog.at(8), foodID: granola.food.id)
            (eaten.grams, eaten.count, eaten.unitID) = (50, 50, "g")
            let app = try Self.app([eaten])
            try app.put([granola], try HandLog.moment())
            var numbers = try NumbersSheet(try AmountSheet(app, food: granola.food.id))
            #expect(numbers.editor.per == "50 g" && numbers.editor.typed.kcal == "225")
            try numbers.type(\.kcal, "200")
            try numbers.type(\.name, "Granola, ours")
            let saved = try numbers.save()
            #expect(saved.kind == "saved" && saved.amount?.kcal == 200 && saved.amount?.name == "Granola, ours" && saved.amount?.corrected == false)
            var expected = granola
            expected.food.name = "Granola, ours"
            expected.food.nutrients.kcal = 400
            expected.updatedAt = MacroAppTests.date(HandLog.now)
            #expect(try app.database.all(CustomFoodRecord.self) == [expected])
            #expect(try HandLog.corrections(app).isEmpty)
            #expect(try HandLog.stored(app) == [eaten], "what was eaten stays")
            // It has no catalog's numbers to go back to.
            #expect(try NumbersSheet(try AmountSheet(app, food: granola.food.id)).save(catalogs: true).kind == "unchanged")
            #expect(try app.database.all(CustomFoodRecord.self) == [expected])
        }

        /// Everywhere: the amount, a search, what's offered, and the store, where a deletion says so to the other devices.
        @Test func takenAwayItsTheCatalogsAgain() throws {
            let eaten = HandLog.banana(at: HandLog.at(8, daysAgo: 1))
            let app = try Self.app([eaten])
            try HandLog.correct(app)
            let numbers = try HandLog.bananaNumbers(app)
            #expect(numbers.editor.catalog == "usda" && numbers.sheet.amount.kcal == 120)
            #expect(try HandLog.compose(app, "banana raw 100 g").matches.first?.kcal == 120)
            let saved = try numbers.save(catalogs: true)
            #expect(saved.kind == "saved" && saved.amount?.kcal == 89 && saved.amount?.corrected == false && saved.editor == nil)
            #expect(try HandLog.corrections(app).isEmpty)
            #expect(try app.database.deletedIDs(FoodCorrection.self) == [FoodCorrection.id(for: HandLog.bananaID)])
            #expect(try HandLog.compose(app, "banana raw 100 g").matches.first?.kcal == 89)
            #expect(try HandLog.again(app, "food", [eaten.id.uuidString]).kcal == 134)
            #expect(try HandLog.bananaNumbers(app).editor.catalog == nil)
        }

        /// Without the catalog its numbers can't be had again, and taking the person's away would take the food away.
        @Test func aCorrectionTheCatalogHasntGotCantBeTakenAway() throws {
            let app = try Self.app()
            let bar = Food(
                id: "off:0001", name: "Oat bar", basis: .g, nutrients: Nutrients(kcal: 380, protein: 8, carbs: 60, fat: 12), source: .off)
            try app.put([FoodCorrection(food: bar, updatedAt: MacroAppTests.date(HandLog.now))], try HandLog.moment())
            var numbers = try NumbersSheet(try AmountSheet(app, food: bar.id))
            #expect(numbers.editor.catalog == nil && !numbers.editor.own && numbers.sheet.amount.corrected)
            #expect(try numbers.save(catalogs: true).kind == "notSaved")
            #expect(try HandLog.corrections(app).map(\.food) == [bar])
            // Its numbers can still be put right.
            try numbers.type(\.kcal, "400")
            #expect(try numbers.save().kind == "saved")
            #expect(try HandLog.corrections(app).map(\.food.nutrients.kcal) == [400])
        }

        // MARK: - The amount under it

        enum Open: CaseIterable { case half, inCalories, logged, loggedAndChanged, toNoCalories }

        /// The answer has the open amount at the new numbers, and a key after it goes on from there.
        @Test(arguments: Open.allCases) func theOpenAmountTakesTheNewFood(open: Open) throws {
            let eaten = HandLog.banana(at: HandLog.at(8))
            let app = try Self.app([eaten])
            var numbers: NumbersSheet
            switch open {
            case .half: numbers = try HandLog.bananaNumbers(app, Self.medium, "½")
            case .inCalories, .toNoCalories: numbers = try HandLog.bananaNumbers(app, "kcal", "200")
            case .logged: numbers = try NumbersSheet(try AmountSheet(app, entry: eaten))
            case .loggedAndChanged:
                var sheet = try AmountSheet(app, entry: eaten)
                try sheet.type("200")
                numbers = try NumbersSheet(sheet)
            }
            let before = numbers.sheet.amount
            try numbers.typePackage(kcal: open == .toNoCalories ? "0" : "120")
            let saved = try numbers.save()
            #expect(saved.kind == "saved")
            let amount = try #require(saved.amount)
            #expect(amount.corrected && amount.name == before.name && amount.canSave && amount.canEdit)
            #expect(amount.nutrients != nil && before.nutrients != nil, "its vitamins stay on the sheet")
            switch open {
            case .half: #expect(amount.shown == "½" && amount.unit == Self.medium && amount.kcal == 120, "for half of one, as was typed")
            case .inCalories: #expect(amount.shown == "200" && amount.unit == "kcal" && amount.kcal == 200 && amount.protein == 3)
            case .logged:
                #expect(amount.shown == "150" && amount.kcal == 134 && !amount.changed && amount.state.copy == before.state.copy, "as it was logged")
            // 120 kcal for the 200 g on the screen.
            case .loggedAndChanged: #expect(amount.shown == "200" && amount.kcal == 120 && amount.changed)
            case .toNoCalories: #expect(amount.unit == "g" && amount.kcal == 0 && !amount.units.contains { $0.id == "kcal" })
            }

            // What it says is what's there when it's asked for again.
            numbers.sheet.amount = amount
            let again = try HandLog.amountScreen(app, numbers.sheet.request)
            #expect(again.amount == amount && !again.letGo)
            guard open == .logged else { return }
            try numbers.sheet.type("300")
            #expect(numbers.sheet.amount.kcal == 240)
            #expect(try numbers.sheet.save().kind == "saved")
            #expect(try HandLog.stored(app).map(\.nutrients.kcal) == [240])
        }

        // MARK: - Changed meanwhile

        enum Elsewhere: CaseIterable { case corrected, correctedAgain, takenAway, own }

        /// On another device since the page opened, also while somebody was typing: nothing is written over it, and the page has it as it is.
        @Test(arguments: Elsewhere.allCases) func changedElsewhereIsTooLateAndShowsItAsItIs(elsewhere: Elsewhere) throws {
            let app = try Self.app()
            let granola = HandLog.granola(at: HandLog.at(8))
            let later = MacroAppTests.date(HandLog.now + 60_000)
            if elsewhere == .own { try app.put([granola], try HandLog.moment()) }
            if elsewhere != .corrected { try HandLog.correct(app, at: HandLog.at(8)) }
            var numbers = try elsewhere == .own ? NumbersSheet(try AmountSheet(app, food: granola.food.id)) : HandLog.bananaNumbers(app)
            try numbers.type(\.kcal, "13")
            // Straight into the store, as another device's comes.
            switch elsewhere {
            case .corrected, .correctedAgain:
                try app.database.save([FoodCorrection(food: try HandLog.packaged(app, kcal: 110), updatedAt: later)])
            case .takenAway: try app.database.delete(FoodCorrection.self, ids: [FoodCorrection.id(for: HandLog.bananaID)], now: later)
            case .own: try app.database.save([HandLog.granola(400, id: granola.id, at: HandLog.now + 60_000)])
            }
            func stored() throws -> [Double] {
                try HandLog.corrections(app).map(\.food.nutrients.kcal) + app.database.all(CustomFoodRecord.self).map(\.food.nutrients.kcal)
            }
            let theirs = try stored()

            // What reads the store again meanwhile doesn't make what's being typed about the food as it is now.
            app.stale = true
            try numbers.type(\.kcal, "130")
            let saved = try numbers.save(at: HandLog.now + 120_000)
            #expect(saved.kind == "tooLate")
            #expect(try stored() == theirs)
            let now = elsewhere == .takenAway ? 89 : elsewhere == .own ? 400 : 110
            let editor = try #require(saved.editor)
            #expect(editor.typed.kcal == "\(now)" && editor.copy != numbers.editor.copy && editor.per == numbers.editor.per)
            #expect(saved.amount?.kcal == now)

            // Read, it can be changed.
            numbers.editor = editor
            numbers.sheet.amount = try #require(saved.amount)
            try numbers.type(\.kcal, "130")
            #expect(try numbers.save(at: HandLog.now + 120_000).kind == "saved")
            #expect(try stored().contains(130))
        }

        /// The food can't be counted as the sheet had it any more. The numbers in the answer are for the amount in the answer, as the next
        /// save takes them.
        @Test func tooLateTheNumbersAreForTheAmountBesideThem() throws {
            let app = try Self.app()
            var numbers = try HandLog.bananaNumbers(app, "kcal", "200")
            try numbers.type(\.kcal, "130")
            try app.database.save([FoodCorrection(food: try HandLog.packaged(app, kcal: 0), updatedAt: MacroAppTests.date(HandLog.now))])
            let saved = try numbers.save(at: HandLog.now + 1_000)
            #expect(saved.kind == "tooLate")
            numbers.editor = try #require(saved.editor)
            numbers.sheet.amount = try #require(saved.amount)
            let per = numbers.editor.per
            #expect(numbers.sheet.amount.unit != "kcal" && per != "100 g")
            try numbers.type(\.kcal, "130")
            #expect(numbers.editor.per == per)
            let again = try numbers.save(at: HandLog.now + 1_000)
            #expect(again.kind == "saved" && again.amount?.kcal == 130)
        }

        /// The food in the log was changed since, and not its numbers: they were typed for the 150 g it had, and the sheet has 300 g now.
        @Test func typedForAnotherAmountIsTooLate() throws {
            var eaten = HandLog.banana(at: HandLog.at(8))
            let app = try Self.app([eaten])
            var numbers = try NumbersSheet(try AmountSheet(app, entry: eaten))
            try numbers.type(\.kcal, "200")
            (eaten.grams, eaten.count, eaten.updatedAt) = (300, 300, MacroAppTests.date(HandLog.at(9)))
            try app.put([eaten], try HandLog.moment())
            let saved = try numbers.save()
            #expect(saved.kind == "tooLate" && saved.amount?.shown == "300" && saved.editor?.per == "300 g")
            #expect(try HandLog.corrections(app).isEmpty)
        }

        /// The food can be gone altogether: an own one deleted, or a correction of a packaged one that was all there was of it.
        @Test func goneIsTooLateToo() throws {
            let app = try Self.app()
            let granola = HandLog.granola()
            try app.put([granola], try HandLog.moment())
            var numbers = try NumbersSheet(try AmountSheet(app, food: granola.food.id))
            try numbers.type(\.kcal, "400")
            try app.database.delete(CustomFoodRecord.self, ids: [granola.id], now: MacroAppTests.date(HandLog.now))
            let saved = try numbers.save()
            #expect(saved.kind == "tooLate" && saved.amount == nil && saved.editor == nil)
            #expect(try app.database.all(CustomFoodRecord.self).isEmpty, "it isn't made again")
        }

        enum Lost: CaseIterable { case corrected, own, takenAway, toNoCalories }

        /// The process that saved it is gone, and its answer with it: the same save again finds the store saying so.
        @Test(arguments: Lost.allCases) func aLostAnswerSentAgainIsSaved(lost: Lost) throws {
            let app = try Self.app()
            let granola = HandLog.granola(at: HandLog.at(8))
            try app.put([granola], try HandLog.moment())
            if lost == .takenAway { try HandLog.correct(app, at: HandLog.at(8)) }
            var numbers =
                switch lost {
                case .own: try NumbersSheet(try AmountSheet(app, food: granola.food.id))
                case .toNoCalories: try HandLog.bananaNumbers(app, "kcal", "200")
                case .corrected, .takenAway: try HandLog.bananaNumbers(app, Self.medium, "½")
                }
            try numbers.type(\.kcal, lost == .toNoCalories ? "0" : "61")
            let action = UUID().uuidString
            let saved = try numbers.save(action, catalogs: lost == .takenAway)
            #expect(saved.kind == "saved")
            #expect(try saved.status == app.status(HandLog.moment()))
            let revision = app.revision
            #expect(try numbers.save(action, catalogs: lost == .takenAway) == saved, "the answer that was kept")
            app.actions = MacroActions()
            let again = try numbers.save(action, catalogs: lost == .takenAway, at: HandLog.now + 5_000)
            #expect(again.kind == "saved" && again.amount?.kcal == saved.amount?.kcal && again.editor == nil)
            #expect(app.revision == revision, "written once")
        }

        /// The answer that was kept, with the revision as it is by then: with the one it had, a page would think itself up to date.
        @Test func theSameSaveAgainHasTheStatusThereIsNow() throws {
            let app = try Self.app()
            var numbers = try HandLog.bananaNumbers(app)
            try numbers.type(\.kcal, "120")
            let action = UUID().uuidString
            let saved = try numbers.save(action)
            try app.put([HandLog.food("Kiwi", 60, at: HandLog.at(8))], try HandLog.moment())
            let again = try numbers.save(action)
            #expect(again.kind == "saved" && again.amount == saved.amount)
            #expect(again.status.revision == app.revision && saved.status.revision < app.revision)
        }

        /// A phone whose clock was set back: what's saved now is what counts.
        @Test func whatsSavedOnAnOlderClockStands() throws {
            let app = try Self.app()
            let granola = HandLog.granola()
            try app.put([granola], try HandLog.moment())
            try HandLog.correct(app)
            let yesterday = HandLog.at(9, daysAgo: 1)
            var numbers = try HandLog.bananaNumbers(app)
            #expect(try numbers.save(catalogs: true).kind == "saved")
            numbers = try HandLog.bananaNumbers(app)
            try numbers.type(\.kcal, "130")
            #expect(try numbers.save(at: yesterday).kind == "saved", "past its deletion")
            numbers = try HandLog.bananaNumbers(app)
            try numbers.type(\.kcal, "140")
            #expect(try numbers.save(at: yesterday).kind == "saved")
            #expect(try HandLog.corrections(app).map(\.food.nutrients.kcal) == [140])

            var own = try NumbersSheet(try AmountSheet(app, food: granola.food.id))
            try own.type(\.kcal, "400")
            #expect(try own.save(at: yesterday).kind == "saved")
            #expect(try app.database.all(CustomFoodRecord.self).map(\.food.nutrients.kcal) == [400])
        }

        /// A correction and a star that only a newer version of the app can read stay as they are, and nothing here says they were saved over.
        @Test func aNewerVersionsRecordIsLeft() throws {
            let app = try Self.app()
            let rows = [
                (FoodCorrection.kind, FoodCorrection.id(for: HandLog.bananaID), FoodCorrection.schemaVersion),
                (FavoriteRecord.kind, FavoriteRecord.id(for: HandLog.bananaID), FavoriteRecord.schemaVersion),
            ].map { kind, id, version in
                BackupRecord(
                    kind: kind, uuid: id, updatedAt: MacroAppTests.date(HandLog.at(8)), schemaVersion: version + 1, payload: Data(#"{"new":1}"#.utf8),
                    deleted: false)
            }
            let file = BackupFile(app: .macroTrack, created: MacroAppTests.date(HandLog.at(8)), records: rows)
            try app.database.importBackup(SystemJSON.encoder().encode(file), app: .macroTrack)
            app.forgetRecords()
            var numbers = try HandLog.bananaNumbers(app)
            #expect(numbers.sheet.amount.kcal == 89)
            try numbers.type(\.kcal, "120")
            let saved = try numbers.save()
            #expect(saved.kind == "notSaved" && saved.amount?.kcal == 89 && saved.amount?.corrected == false)
            #expect(try HandLog.favorite(app, true).on == false)
        }

        @Test func aSaveThatFailsChangesNothing() throws {
            let app = try Self.app()
            var numbers = try HandLog.bananaNumbers(app)
            try numbers.type(\.kcal, "120")
            HandLog.failNextSave(app)
            let action = UUID().uuidString
            #expect(throws: MacroCoreError.self) { try numbers.save(action) }
            #expect(try HandLog.corrections(app).isEmpty)
            #expect(try numbers.save(action).kind == "saved")
        }

        // MARK: - The star

        /// It asks for how the star should be, so a tap that's sent twice doesn't turn it back.
        @Test func aStarIsAState() throws {
            let app = try Self.app()
            let revision = app.revision
            let off = try HandLog.favorite(app, false)
            #expect(!off.on && off.food == HandLog.bananaID && off.status.revision == revision)
            for _ in 1...2 {
                let on = try HandLog.favorite(app, true)
                #expect(on.on && on.food == HandLog.bananaID && on.status.revision == revision + 1)
            }
            #expect(try app.database.all(FavoriteRecord.self).map(\.foodID) == [HandLog.bananaID])
            #expect(try AmountSheet(app, food: HandLog.bananaID).amount.favorite == true)
            #expect(try HandLog.logger(app).groups.map(\.kind) == ["favorites"])
            for _ in 1...2 { #expect(try HandLog.favorite(app, false).on == false) }
            #expect(app.revision == revision + 2)
            #expect(try app.database.all(FavoriteRecord.self).isEmpty)
            #expect(try HandLog.logger(app).groups.isEmpty)
            #expect(throws: MacroCoreError.invalidRequest("A star is a food's")) { try HandLog.favorite(app, true, "") }
        }

        /// Starred, taken off and starred again on a phone whose clock was set back in between.
        @Test func starredAgainOnAnOlderClock() throws {
            let app = try Self.app()
            _ = try HandLog.favorite(app, true)
            _ = try HandLog.favorite(app, false)
            #expect(try HandLog.favorite(app, true, at: HandLog.at(9, daysAgo: 1)).on)
            #expect(try app.database.all(FavoriteRecord.self).map(\.foodID) == [HandLog.bananaID])
            #expect(try HandLog.favorite(app, false, at: HandLog.at(9, daysAgo: 2)).on == false)
            #expect(try app.database.all(FavoriteRecord.self).isEmpty)
        }

        // MARK: - The log

        /// A save that's refused has read nothing new, since a refusal can't say that there's something to read.
        @Test func aMarkThatIsntOneIsRefusedFirst() throws {
            let app = try Self.app()
            var numbers = try HandLog.bananaNumbers(app)
            try app.database.save([FoodCorrection(food: try HandLog.packaged(app), updatedAt: MacroAppTests.date(HandLog.now))])
            numbers.editor.typed.mark = ".."
            #expect(throws: MacroCoreError.self) { try numbers.save() }
            #expect(app.records?.own.corrections.isEmpty == true)
            numbers.editor.typed.mark = "."
            #expect(try numbers.save().kind == "tooLate" && app.records?.own.corrections.count == 1)
        }

        /// Kotlin logs an error's words, and nobody's food or numbers belong there.
        @Test func noErrorSaysWhatWasTyped() throws {
            let app = try Self.app()
            var numbers = try HandLog.bananaNumbers(app)
            try numbers.type(\.name, "Secret soup")
            try numbers.type(\.kcal, "4321")
            let save = MacroFoodSave(action: UUID().uuidString, amount: numbers.sheet.request, copy: numbers.editor.copy, typed: numbers.editor.typed)
            let whole = BridgeJSON.string(save)
            var marked = save
            marked.typed?.mark = "4321"
            var none = save
            none.action = "tap"
            for json in [
                String(whole.dropLast(8)), whole.replacingOccurrences(of: #""kcal":"4321""#, with: #""kcal":4321"#), BridgeJSON.string(marked),
                BridgeJSON.string(none), whole.replacingOccurrences(of: #""name":"#, with: #""nome":"#),
            ] {
                let error = #expect(throws: MacroCoreError.self) {
                    try app.saveFoodJSON(requestJSON: json, nowMillis: HandLog.now, zoneID: HandLog.newYork)
                }
                let words = String(describing: error)
                #expect(json != whole && !words.contains("4321") && !words.contains("Secret") && !words.contains(HandLog.bananaID))
            }
            #expect(try HandLog.corrections(app).isEmpty)
        }
    }
}
