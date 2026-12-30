import BridgeSupport
import FoodDatabase
import FoodLogging
import Foundation
import NutritionEngine
import SystemCore
import SystemRecords
import Testing

@testable import MacroCore

/// A food's amount sheet as Kotlin has it: it sends back the state it was last given with each key, and saves what's on screen.
struct AmountSheet {
    let app: MacroApp
    var entry: String?
    var food: String?
    var millis: Int64
    var amount: MacroAmount

    init(_ app: MacroApp, entry: FoodEntry? = nil, food: String? = nil, at millis: Int64 = HandLog.now) throws {
        self.app = app
        self.entry = entry?.id.uuidString
        self.food = food
        self.millis = millis
        let request = MacroAmountRequest(entry: self.entry, food: food)
        amount = try #require(try HandLog.amount(app, request, at: millis))
    }

    var request: MacroAmountRequest { MacroAmountRequest(entry: entry, food: food, state: amount.state) }

    mutating func press(_ kind: MacroAmountKeyKind, _ value: String? = nil, number: Double? = nil) throws {
        var request = request
        request.key = MacroAmountKey(kind: kind.rawValue, value: value, number: number)
        amount = try #require(try HandLog.amount(app, request, at: millis))
    }

    /// Digits, "." and fractions, a key each.
    mutating func type(_ keys: String) throws {
        for key in keys { try press(key == "." ? .point : key.isWholeNumber && key.isASCII ? .digit : .fraction, key == "." ? nil : String(key)) }
    }

    func save(
        action: String = UUID().uuidString, record: String? = nil, to: Int64? = nil, on day: String? = nil, at millis: Int64? = nil,
        zone: String = HandLog.newYork, source: EntrySource = .search
    ) throws -> MacroReceipt {
        let save = MacroAmountSave(
            action: action, request: request, record: record, toMillis: to, day: day, source: food == nil ? nil : source.rawValue)
        return try HandLog.save(app, save, at: millis ?? self.millis, zone: zone)
    }
}

extension HandLog {
    static func amount(
        _ app: MacroApp, _ request: MacroAmountRequest, at millis: Int64 = now, zone: String = newYork
    ) throws -> MacroAmount? {
        try amountScreen(app, request, at: millis, zone: zone).amount
    }

    static func amountScreen(
        _ app: MacroApp, _ request: MacroAmountRequest, at millis: Int64 = now, zone: String = newYork
    ) throws -> MacroAmountScreen {
        try decode(app.amountJSON(requestJSON: BridgeJSON.string(request), nowMillis: millis, zoneID: zone))
    }

    static func save(_ app: MacroApp, _ save: MacroAmountSave, at millis: Int64 = now, zone: String = newYork) throws -> MacroReceipt {
        try decode(app.saveAmountJSON(requestJSON: BridgeJSON.string(save), nowMillis: millis, zoneID: zone))
    }

    static func quick(_ app: MacroApp, _ typed: MacroQuickAdd, at millis: Int64 = now, zone: String = newYork) throws -> MacroQuickAddScreen {
        try decode(app.quickAddJSON(requestJSON: BridgeJSON.string(typed), nowMillis: millis, zoneID: zone))
    }

    static func add(
        _ app: MacroApp, _ typed: MacroQuickAdd, action: String = UUID().uuidString, record: String = UUID().uuidString, at millis: Int64 = now,
        zone: String = newYork
    ) throws -> MacroReceipt {
        let save = MacroQuickAddSave(action: action, record: record, typed: typed)
        return try decode(app.saveQuickAddJSON(requestJSON: BridgeJSON.string(save), nowMillis: millis, zoneID: zone))
    }

    static func typed(
        _ kcal: String = "", protein: String = "", carbs: String = "", fat: String = "", name: String = "", mark: String = ".",
        on day: String? = nil, to: Int64? = nil
    ) -> MacroQuickAdd {
        MacroQuickAdd(kcal: kcal, protein: protein, carbs: carbs, fat: fat, name: name, mark: mark, day: day, toMillis: to)
    }

    static let rice = "usda:168878"

    /// White rice out of the catalog, a cup of it, with the numbers the catalog gives.
    static func cupOfRice(at millis: Int64) -> FoodEntry {
        var food = food("Rice, white, long-grain, regular, enriched, cooked", 205.4, at: millis, foodID: rice)
        food.amountLabel = "1 cup · 158 g"
        food.grams = 158
        food.count = 1
        food.unitID = "cup"
        return food
    }
}

extension MacroCoreSuites {
    /// A food's amount and quick add. What the keys make and what an amount comes to are FoodDatabase's and FoodLogging's, both tested
    /// there, so these are about the state that crosses, the food it's of, and what's written when.
    @Suite("Macro's amounts")
    struct MacroAmountTests {
        // MARK: Vitamins and minerals

        /// Each of the food's, against the day's targets, for the amount as it stands.
        @Test func aPortionsNutrientsFollowTheAmount() throws {
            let yogurt = HandLog.yogurt(170, at: HandLog.at(8))
            let app = try HandLog.app([yogurt], catalog: HandLog.usda)
            var sheet = try AmountSheet(app, entry: yogurt)
            let opened = try #require(sheet.amount.nutrients)
            func calcium(_ nutrients: MacroPortionNutrients?) throws -> MacroPortionNutrient {
                try #require(nutrients?.rows.first { $0.key == "calcium" })
            }
            let before = try calcium(opened)
            #expect(before.label == "Calcium" && before.value.unit == "mg" && before.value.value > 0)
            #expect(before.percent == Int((before.value.value / 10).rounded()), "of 1,000 mg")
            let order = Micronutrients.all.map(\.key)
            #expect(opened.rows.map(\.key) == order.filter(Set(opened.rows.map(\.key)).contains), "in the order they're followed")
            #expect(opened.sugar?.unit == "g")

            try sheet.type("340")
            let twice = try calcium(sheet.amount.nutrients)
            #expect(abs(twice.value.value - before.value.value * 2) <= 1 && abs((twice.percent ?? 0) - (before.percent ?? 0) * 2) <= 1)
            // With the last digit gone the rows stay, or the list would close under the finger.
            for _ in 0..<3 { try sheet.press(.delete) }
            #expect(!sheet.amount.canSave && sheet.amount.nutrients?.rows.map(\.key) == opened.rows.map(\.key))
            #expect(
                try calcium(sheet.amount.nutrients)
                    == MacroPortionNutrient(key: "calcium", label: "Calcium", value: MacroQuantity(value: 0, unit: "mg"), percent: 0))
        }

        /// Food typed in as calories lists nothing, and neither does one that's in no catalog any more.
        @Test func aQuickAddHasNone() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            #expect(try HandLog.add(app, HandLog.typed("400", name: "Lunch out")).kind == "logged")
            let lunch = try #require(try HandLog.stored(app).last)
            #expect(try AmountSheet(app, entry: lunch).amount.nutrients == nil)
            let rice = HandLog.cupOfRice(at: HandLog.at(8))
            #expect(try AmountSheet(try HandLog.app([rice]), entry: rice).amount.nutrients == nil)
            let plain = Food(
                id: "own:plain", name: "Plain", basis: .g, nutrients: Nutrients(kcal: 100, protein: 1, carbs: 20, fat: 1, sugar: 5), source: .custom)
            let portion = PortionNutrients(plain, count: 100, unit: FoodUnits.units(for: plain)[0], sex: .male, age: 36, kcal: 2_500)
            #expect(portion.sugar != nil && MacroPortionNutrients(portion) == nil, "sugar alone is no list of vitamins and minerals")
        }

        /// Fiber's target is by the day's calories: the person's own, and a label's 2,000 while nothing is worked out.
        @Test func aShareIsOfTheDaysOwnTarget() throws {
            func fiber(_ app: MacroApp) throws -> MacroPortionNutrient {
                var sheet = try AmountSheet(app, food: "usda:2708380")
                try sheet.press(.unit, "g")
                try sheet.type("500")
                return try #require(sheet.amount.nutrients?.rows.first { $0.key == "fiber" })
            }
            func percent(_ row: MacroPortionNutrient, of kcal: Double) -> Int { Int((row.value.value / (kcal / 1_000 * 14) * 100).rounded()) }
            let app = try HandLog.app(catalog: HandLog.usda)
            _ = try HandLog.settle(app)
            let kcal = try #require(app.analysed?.analysis.map { $0.targets.kcal ?? $0.maintenance.kcal })
            let own = try fiber(app)
            #expect(try abs(#require(own.percent) - percent(own, of: kcal)) <= 1)
            app.analysed = nil
            let labels = try fiber(app)
            #expect(labels.value == own.value && labels.percent != own.percent)
            #expect(try abs(#require(labels.percent) - percent(labels, of: 2_000)) <= 1)
        }

        // MARK: The keys

        @Test func theFirstKeyReplacesTheAmount() throws {
            let yogurt = HandLog.yogurt(170, at: HandLog.at(8))
            var sheet = try AmountSheet(try HandLog.app([yogurt], catalog: HandLog.usda), entry: yogurt)
            let opened = sheet.amount
            #expect(opened.shown == "170" && opened.unitLabel == "g" && opened.unit == "g" && opened.times == nil)
            #expect(opened.name == yogurt.name && opened.brand == nil && opened.marker == FoodMarker.of(yogurt.name) && opened.source == "usda")
            #expect(opened.kcal == 124 && opened.canSave && !opened.changed && opened.timeMillis == HandLog.at(8))
            #expect(opened.units.first == MacroChoice(id: "g", label: "g") && opened.units.contains { $0.label == "container" })

            try sheet.type("150")
            #expect(sheet.amount.shown == "150" && sheet.amount.changed)
            #expect(sheet.amount.kcal == 110 && sheet.amount.protein == 15 && sheet.amount.carbs == 6 && sheet.amount.fat == 3)
            try sheet.press(.delete)
            #expect(sheet.amount.shown == "15")
            try sheet.type(".52")
            #expect(sheet.amount.shown == "15.52")
        }

        @Test func theSameKeyTwiceIsTwoKeys() throws {
            let yogurt = HandLog.yogurt(170, at: HandLog.at(8))
            var sheet = try AmountSheet(try HandLog.app([yogurt], catalog: HandLog.usda), entry: yogurt)
            try sheet.type("55")
            #expect(sheet.amount.shown == "55")
        }

        @Test func aHalfAfterAWholeNumber() throws {
            let rice = HandLog.cupOfRice(at: HandLog.at(8))
            var sheet = try AmountSheet(try HandLog.app([rice], catalog: HandLog.usda), entry: rice)
            #expect(sheet.amount.fractions && sheet.amount.unitLabel == "cup")
            try sheet.type("1½")
            #expect(sheet.amount.shown == "1½" && sheet.amount.kcal == 308)
            #expect(sheet.amount.ruler?.text == "1½" && sheet.amount.ruler?.unit == "cups")
            try sheet.type("¼")
            #expect(sheet.amount.shown == "1¼")
        }

        @Test func aUnitConvertsAnOfferedAmountAndKeepsATypedOne() throws {
            let rice = HandLog.cupOfRice(at: HandLog.at(8))
            var sheet = try AmountSheet(try HandLog.app([rice], catalog: HandLog.usda), entry: rice)
            try sheet.press(.unit, "g")
            #expect(sheet.amount.shown == "158" && sheet.amount.unitLabel == "g" && sheet.amount.kcal == 205)
            try sheet.type("5")
            try sheet.press(.unit, "oz")
            #expect(sheet.amount.shown == "5" && sheet.amount.unitLabel == "oz" && sheet.amount.kcal == 184)
            #expect(sheet.amount.units.first?.id == "cup", "the one it opened in stays first")
        }

        /// The key may have been pressed before the page heard that the unit is another.
        @Test func gramsHaveNoFractions() throws {
            let yogurt = HandLog.yogurt(170, at: HandLog.at(8))
            var sheet = try AmountSheet(try HandLog.app([yogurt], catalog: HandLog.usda), entry: yogurt)
            #expect(!sheet.amount.fractions)
            try sheet.type("1½")
            #expect(sheet.amount.shown == "1")
            try sheet.press(.unit, "kcal")
            #expect(!sheet.amount.fractions)
            try sheet.press(.unit, "lb")
            #expect(sheet.amount.fractions)
        }

        @Test func halfToTwiceAndTheRuler() throws {
            let yogurt = HandLog.yogurt(200, at: HandLog.at(8))
            var sheet = try AmountSheet(try HandLog.app([yogurt], catalog: HandLog.usda), entry: yogurt)
            #expect(sheet.amount.choices.map(\.value) == [100, 200, 300, 400])
            #expect(sheet.amount.choices[1] == MacroAmountChoice(value: 200, text: "200", unit: "g", chosen: true))
            #expect(sheet.amount.choices.filter(\.chosen).count == 1)
            #expect(sheet.amount.ruler == MacroAmountRuler(value: 200, most: 500, step: 10, text: "200", unit: "g"))

            try sheet.press(.choose, number: 300)
            #expect(sheet.amount.shown == "300" && sheet.amount.choices.map(\.chosen) == [false, false, true, false])
            #expect(sheet.amount.choices.map(\.value) == [100, 200, 300, 400], "they stay multiples of the usual amount")
            try sheet.press(.ruler, number: 128)
            #expect(sheet.amount.shown == "130")
            try sheet.press(.ruler, number: 0)
            #expect(sheet.amount.shown == "10", "an amount, though the finger is at the end")
            try sheet.press(.less)
            #expect(sheet.amount.shown == "10")
            try sheet.press(.more)
            #expect(sheet.amount.shown == "20")
            try sheet.type("7")
            #expect(sheet.amount.shown == "7", "one of these was offered, and the next key replaces it")

            try sheet.press(.unit, "portion:0")
            #expect(sheet.amount.choices.map(\.value) == [3.5, 7, 10.5, 14], "and of what's typed in another unit")
            try sheet.press(.choose, number: 10.5)
            let half = try #require(sheet.amount.choices.first { $0.chosen })
            #expect(half.text == "10.5" && half.unit == nil && sheet.amount.shown == "10½")
        }

        @Test func aKeyThatIsNoneIsRefused() throws {
            let rice = HandLog.cupOfRice(at: HandLog.at(8))
            let app = try HandLog.app([rice], catalog: HandLog.usda)
            func press(_ kind: String, _ value: String? = nil, number: Double? = nil, _ words: String) {
                let request = MacroAmountRequest(entry: rice.id.uuidString, key: MacroAmountKey(kind: kind, value: value, number: number))
                #expect(throws: MacroCoreError.invalidRequest(words), "\(kind) \(value ?? "")") { try HandLog.amount(app, request) }
            }
            press("tap", nil, "There's no 'tap' key on an amount")
            // The words go into the log, which has nothing in it of what was typed.
            press("digit", nil, "A digit is 0 to 9")
            press("digit", "12", "A digit is 0 to 9")
            press("fraction", "⅛", "Not a fraction of the keypad's")
            press("unit", "stone", "Not a unit of the food's")
            press("choose", nil, "A choice is an amount")
            press("choose", number: 0, "A choice is an amount")
            press("ruler", nil, "A place on the ruler is a number")
            #expect(throws: MacroCoreError.invalidRequest("A decimal mark is one character")) {
                try HandLog.quick(app, HandLog.typed("412", mark: "4,"))
            }
            #expect(throws: MacroCoreError.self) { try HandLog.amount(app, MacroAmountRequest()) }
            #expect(throws: MacroCoreError.self) {
                try HandLog.amount(app, MacroAmountRequest(entry: rice.id.uuidString, food: HandLog.rice))
            }
        }

        // MARK: A food that's logged

        /// Save is off then, and this is for one pressed before the page knew: it's never silent, or it would look saved.
        @Test func nothingTypedCantBeSaved() throws {
            let yogurt = HandLog.yogurt(170, at: HandLog.at(8))
            let app = try HandLog.app([yogurt], catalog: HandLog.usda)
            var sheet = try AmountSheet(app, entry: yogurt)
            try sheet.press(.delete)
            #expect(sheet.amount.shown == "0" && !sheet.amount.canSave && sheet.amount.kcal == 0 && sheet.amount.changed)
            let receipt = try sheet.save()
            #expect(receipt.kind == "notSaved" && receipt.name == yogurt.name && receipt.canRetry == false)
            try sheet.type("0")
            #expect(!sheet.amount.canSave)
            #expect(try HandLog.stored(app) == [yogurt])
        }

        @Test func anAmountSavedIsWhatTheSheetSaid() throws {
            let yogurt = HandLog.yogurt(170, at: HandLog.at(8))
            let app = try HandLog.app([yogurt], catalog: HandLog.usda)
            var sheet = try AmountSheet(app, entry: yogurt)
            try sheet.type("150")
            let receipt = try sheet.save()
            #expect(receipt.kind == "saved" && receipt.kcal == sheet.amount.kcal && receipt.undo == nil && receipt.canRetry == nil)
            let saved = try #require(try HandLog.stored(app).first)
            #expect(saved.id == yogurt.id && saved.amountLabel == "150 g" && saved.grams == 150 && saved.count == 150 && saved.unitID == "g")
            #expect(Int(whole: saved.nutrients.kcal) == 110 && saved.date == yogurt.date && saved.day == yogurt.day)
            #expect(saved.updatedAt.wholeMilliseconds == HandLog.now && saved.loggedAt == yogurt.updatedAt)
            #expect(try HandLog.day(app).summary.kcal == 110)
        }

        @Test func aChangeOfTimeAloneKeepsTheNumbers() throws {
            var yogurt = HandLog.yogurt(170, at: HandLog.at(8))
            // As a catalog update might leave it: not what the food would give now.
            yogurt.nutrients.kcal = 1
            let app = try HandLog.app([yogurt], catalog: HandLog.usda)
            let sheet = try AmountSheet(app, entry: yogurt)
            #expect(sheet.amount.kcal == 1)
            #expect(try sheet.save(to: HandLog.at(8, 40)).kind == "saved")
            let saved = try #require(try HandLog.stored(app).first)
            #expect(saved.nutrients == yogurt.nutrients && saved.amountLabel == "170 g")
            #expect(saved.date.wholeMilliseconds == HandLog.at(8, 40) && saved.day == yogurt.day)
        }

        @Test func movingAFoodPastMidnightPutsItOnThatDay() throws {
            let yogurt = HandLog.yogurt(170, at: HandLog.at(0, 20))
            let app = try HandLog.app([yogurt], catalog: HandLog.usda)
            _ = try AmountSheet(app, entry: yogurt).save(to: HandLog.at(23, 50, daysAgo: 1))
            #expect(try HandLog.stored(app).map(\.day.iso) == [HandLog.yesterday])
            #expect(try HandLog.day(app).summary.kcal == 0)
            #expect(try HandLog.day(app, HandLog.yesterday).summary.kcal == 124)
        }

        /// In the zone of the call, whatever the process has. The food was logged on Monday in Tokyo, which was still Sunday in New York:
        /// a time that isn't changed leaves its day alone.
        @Test func onlyAnotherTimeMovesItsDay() throws {
            var yogurt = HandLog.yogurt(170, at: HandLog.at(20, daysAgo: 1))
            yogurt.day = try #require(Day(iso: HandLog.today))
            let app = try HandLog.app([yogurt], catalog: HandLog.usda)
            var sheet = try AmountSheet(app, entry: yogurt)
            try sheet.type("150")
            _ = try sheet.save(to: HandLog.at(20, daysAgo: 1))
            #expect(try HandLog.stored(app).map(\.day.iso) == [HandLog.today])

            try MacroCoreSuites.preservingTZ {
                MacroCoreSuites.set("Pacific/Auckland")
                // It's 01:00 on Tuesday in Tokyo as it's 11:00 on Monday in New York.
                _ = try AmountSheet(app, entry: yogurt).save(to: HandLog.at(11), at: HandLog.at(12), zone: "Asia/Tokyo")
            }
            #expect(try HandLog.stored(app).map(\.day.iso) == ["2026-12-15"])
        }

        @Test func eatenLaterTodayIsAllowed() throws {
            let yogurt = HandLog.yogurt(170, at: HandLog.at(8))
            let app = try HandLog.app([yogurt], catalog: HandLog.usda)
            _ = try AmountSheet(app, entry: yogurt).save(to: HandLog.at(20))
            let day = try HandLog.day(app)
            #expect(day.summary.reading == "logged" && day.summary.planned == 124)
            #expect(day.items.compactMap(\.meal).flatMap(\.foods).map(\.timeMillis) == [HandLog.at(20)])
        }

        @Test func aFoodDeletedMeanwhileIsntSavedBack() throws {
            let yogurt = HandLog.yogurt(170, at: HandLog.at(8))
            let app = try HandLog.app([yogurt], catalog: HandLog.usda)
            var sheet = try AmountSheet(app, entry: yogurt)
            try sheet.type("150")
            _ = try HandLog.delete(app, [yogurt.id.uuidString])
            #expect(try HandLog.amountScreen(app, sheet.request) == MacroAmountScreen(letGo: false), "the sheet closes")
            let receipt = try sheet.save()
            #expect(receipt.kind == "tooLate" && receipt.canRetry == false, "in words, since a Save was pressed")
            #expect(try HandLog.stored(app).isEmpty)
        }

        /// Moved by something else, say: what was set was for the food as it had been, and it isn't put back there.
        @Test func aFoodChangedMeanwhileIsntSavedOver() throws {
            let yogurt = HandLog.yogurt(170, at: HandLog.at(8))
            let app = try HandLog.app([yogurt], catalog: HandLog.usda)
            var sheet = try AmountSheet(app, entry: yogurt)
            try sheet.type("150")
            #expect(try HandLog.amountScreen(app, sheet.request).letGo == false)
            try move(yogurt, to: HandLog.at(7), in: app)
            // The key pressed before anybody could know goes with the rest.
            var key = sheet.request
            key.key = MacroAmountKey(kind: "digit", value: "5")
            for request in [sheet.request, key] {
                let now = try HandLog.amountScreen(app, request)
                #expect(now.letGo && now.amount?.shown == "170", "it opens again, as the food is now")
                #expect(now.amount?.state.sheet != sheet.amount.state.sheet)
            }
            let receipt = try sheet.save(to: HandLog.at(8))
            #expect(receipt.kind == "tooLate" && receipt.canRetry == false)
            let stored = try #require(try HandLog.stored(app).first)
            #expect(stored.amountLabel == "170 g" && stored.date.wholeMilliseconds == HandLog.at(7))
        }

        /// The answers may have been lost, with the sheet still up. What it saved itself is no change of somebody else's, until there's one.
        @Test func aSheetSavesAgainOverItsOwnSavesAlone() throws {
            let yogurt = HandLog.yogurt(170, at: HandLog.at(8))
            let app = try HandLog.app([yogurt], catalog: HandLog.usda)
            var sheet = try AmountSheet(app, entry: yogurt)
            for grams in [150.0, 160] {
                try sheet.press(.choose, number: grams)
                #expect(sheet.amount.shown == "\(Int(grams))")
                #expect(try sheet.save().kind == "saved")
            }
            // One that failed is no save, and leaves the one before it the sheet's own.
            HandLog.failNextSave(app)
            #expect(throws: MacroCoreError.self) { try sheet.save(to: HandLog.at(6)) }
            #expect(try sheet.save(to: HandLog.at(6)).kind == "saved")

            let saved = try #require(try HandLog.stored(app).first)
            #expect(saved.amountLabel == "160 g" && saved.date.wholeMilliseconds == HandLog.at(6))
            try move(saved, to: HandLog.at(7), in: app)
            #expect(try sheet.save().kind == "tooLate")
            #expect(try HandLog.stored(app).map(\.date.wholeMilliseconds) == [HandLog.at(7)])
        }

        /// Two sheets of one food, opened before either saved. To each the other is somebody else.
        @Test func anotherSheetOfTheSameFoodIsAnothers() throws {
            let yogurt = HandLog.yogurt(170, at: HandLog.at(8))
            let app = try HandLog.app([yogurt], catalog: HandLog.usda)
            var one = try AmountSheet(app, entry: yogurt)
            var other = try AmountSheet(app, entry: yogurt)
            #expect(one.amount.state.copy == other.amount.state.copy && one.amount.state.sheet != other.amount.state.sheet)
            try one.press(.choose, number: 150)
            try other.press(.choose, number: 200)
            #expect(try one.save().kind == "saved")
            #expect(try other.save().kind == "tooLate")
            #expect(try HandLog.amountScreen(app, other.request).letGo)
            #expect(try one.save().kind == "saved")
            #expect(try HandLog.stored(app).map(\.amountLabel) == ["150 g"])
        }

        private func move(_ food: FoodEntry, to millis: Int64, in app: MacroApp) throws {
            var moved = food
            moved.date = MacroAppTests.date(millis)
            try #require(try app.update([moved], as: .saved, try HandLog.moment()).foods == 1)
        }

        @Test func aFoodWithNoCatalogRowScalesByTimes() throws {
            let pasta = HandLog.food("Restaurant pasta", 800, at: HandLog.at(8))
            let app = try HandLog.app([pasta], catalog: HandLog.usda)
            var sheet = try AmountSheet(app, entry: pasta)
            let opened = sheet.amount
            #expect(opened.shown == "1" && opened.times == "1 serving" && opened.unitLabel == nil && opened.unit == nil && opened.source == nil)
            #expect(opened.units.isEmpty && opened.ruler == nil && opened.fractions && opened.kcal == 800)
            #expect(opened.choices.map(\.text) == ["0.5", "1", "1.5", "2"] && opened.choices.allSatisfy { $0.unit == nil })
            try sheet.press(.choose, number: 2)
            #expect(sheet.amount.shown == "2" && sheet.amount.kcal == 1_600)
            #expect(try sheet.save().kind == "saved")

            // The answer was lost, so the sheet is still up and Save is pressed again: it's still twice what it was.
            #expect(try HandLog.amount(app, sheet.request)?.kcal == 1_600)
            #expect(try sheet.save().kind == "saved")
            let saved = try #require(try HandLog.stored(app).first)
            #expect(saved.nutrients.kcal == 1_600 && saved.amountLabel == "2 × 1 serving")
        }

        /// The app was ended with the sheet open. It goes on where it was, unless the food is another than it was opened on: then what was
        /// set was for another amount, and it opens again.
        @Test func aSheetGoesOnAfterTheAppHasBeenEnded() throws {
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            defer { try? FileManager.default.removeItem(at: folder) }
            let path = folder.appendingPathComponent("macro.sqlite").path
            let pasta = HandLog.food("Restaurant pasta", 800, at: HandLog.at(8))
            var sheet = try AmountSheet(try HandLog.app([pasta], path: path), entry: pasta)
            try sheet.type("2")

            let next = try MacroApp(path: path, catalogPath: "", inMemory: false)
            #expect(try HandLog.amount(next, sheet.request) == sheet.amount)
            #expect(try sheet.save().kind == "saved")

            let last = try MacroApp(path: path, catalogPath: "", inMemory: false)
            let again = try #require(try HandLog.amount(last, sheet.request))
            #expect(again.shown == "1" && again.times == "2 × 1 serving" && again.kcal == 1_600)
            let save = MacroAmountSave(action: UUID().uuidString, request: sheet.request)
            #expect(try HandLog.save(last, save).kind == "tooLate")
            #expect(try HandLog.stored(last).map(\.nutrients.kcal) == [1_600])
        }

        /// And with Save as the first this process hears of the sheet, whose answer is lost too: twice what was logged is still twice that.
        @Test func aSaveFirstAfterTheAppHasBeenEndedCanBeSavedAgain() throws {
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            defer { try? FileManager.default.removeItem(at: folder) }
            let path = folder.appendingPathComponent("macro.sqlite").path
            let pasta = HandLog.food("Restaurant pasta", 800, at: HandLog.at(8))
            var sheet = try AmountSheet(try HandLog.app([pasta], path: path), entry: pasta)
            try sheet.type("2")

            let next = try MacroApp(path: path, catalogPath: "", inMemory: false)
            for _ in 0..<2 {
                #expect(try HandLog.save(next, MacroAmountSave(action: UUID().uuidString, request: sheet.request)).kind == "saved")
                #expect(try HandLog.stored(next).map(\.nutrients.kcal) == [1_600])
            }
        }

        /// A key pressed on what's no longer on screen isn't taken for one on what is.
        @Test func aKeyOnAnAmountThatsGoneIsLetGo() throws {
            let yogurt = HandLog.yogurt(170, at: HandLog.at(8))
            let app = try HandLog.app([yogurt], catalog: HandLog.usda)
            var sheet = try AmountSheet(app, entry: yogurt)
            sheet.amount.state.unit = "stone"
            #expect(try HandLog.amountScreen(app, sheet.request).letGo)
            try sheet.press(.digit, "5")
            #expect(sheet.amount.shown == "170" && sheet.amount.unit == "g")
        }

        /// A file without the catalog, or a food that has left it: the amounts are multiples, and one that was in grams isn't one of those.
        @Test func gramsArentTimesWhatWasLogged() throws {
            let yogurt = HandLog.yogurt(170, at: HandLog.at(8))
            var sheet = try AmountSheet(try HandLog.app([yogurt], catalog: HandLog.usda), entry: yogurt)
            try sheet.type("150")
            let without = try HandLog.app([yogurt])
            let amount = try #require(try HandLog.amount(without, sheet.request))
            #expect(amount.shown == "1" && amount.times == "170 g" && amount.kcal == 124)

            // And twice of it isn't two grams, once the catalog is there.
            var twice = try AmountSheet(without, entry: yogurt)
            try twice.press(.choose, number: 2)
            let grams = try #require(try HandLog.amount(sheet.app, twice.request))
            #expect(grams.shown == "170" && grams.unitLabel == "g" && grams.kcal == 124)
        }

        /// It's said by its row alone, so the line on screen is still the log's before it, and its Undo has to work.
        @Test func aSilentSaveLeavesTheUndoOfTheLogBefore() throws {
            let yogurt = HandLog.yogurt(170, at: HandLog.at(8))
            let app = try HandLog.app([yogurt], catalog: HandLog.usda)
            let logged = try HandLog.add(app, HandLog.typed("300"))
            var sheet = try AmountSheet(app, entry: yogurt)
            try sheet.type("150")
            #expect(try sheet.save().undo == nil)
            #expect(try HandLog.undo(app, logged.undo).kind == "undone")
            #expect(try HandLog.stored(app).map(\.amountLabel) == ["150 g"])
        }

        @Test func aSaveThatFailedCanBeTriedAgain() throws {
            let yogurt = HandLog.yogurt(170, at: HandLog.at(8))
            let app = try HandLog.app([yogurt], catalog: HandLog.usda)
            var sheet = try AmountSheet(app, entry: yogurt)
            try sheet.type("150")
            let action = UUID().uuidString
            HandLog.failNextSave(app)
            #expect(throws: MacroCoreError.self) { try sheet.save(action: action) }
            #expect(try HandLog.amount(app, sheet.request) == sheet.amount)
            #expect(try sheet.save(action: action).repeated == false)
            #expect(try sheet.save(action: action).repeated)
            #expect(try HandLog.stored(app).map(\.amountLabel) == ["150 g"])
        }

        /// Whether `Locale.current` is the phone's. Off Apple's platforms it's `en_001` in every process with today's Swift, whatever the
        /// phone is set to (`PhoneLocaleTests` in SystemCore).
        static var localeIsThePhones: Bool {
            #if canImport(Darwin)
            true
            #else
            false
            #endif
        }

        /// What's stored goes to the person's other devices and into backups, so it's the same text everywhere. The locale of a phone is its
        /// process's, so this runs in one of its own, and only where there's another locale than `en_001` for a process to have.
        @Test(.enabled(if: MacroAmountTests.localeIsThePhones, "Locale.current is en_001 here, whatever the phone's is"))
        func aStoredLabelHasAPointWhateverTheLocale() async {
            await #expect(processExitsWith: .success) {
                UserDefaults.standard.setVolatileDomain(["AppleLocale": "nb_NO"], forName: UserDefaults.argumentDomain)
                try #require(Locale.current.decimalSeparator == ",")
                let pasta = HandLog.food("Restaurant pasta", 800, at: HandLog.at(8))
                let app = try HandLog.app([pasta])
                var sheet = try AmountSheet(app, entry: pasta)
                try sheet.press(.choose, number: 0.5)
                #expect(sheet.amount.shown == "0.5" && sheet.amount.choices.map(\.text) == ["0.5", "1", "1.5", "2"])
                _ = try sheet.save()
                #expect(try HandLog.stored(app).map(\.amountLabel) == ["0.5 × 1 serving"])
            }
        }

        // MARK: A food to log

        @Test func aFoodOpensAtTheAmountItWasLastHadIn() throws {
            let last = HandLog.yogurt(170, at: HandLog.at(8, daysAgo: 1))
            var sheet = try AmountSheet(try HandLog.app([last], catalog: HandLog.usda), food: "usda:170903")
            #expect(sheet.amount.shown == "170" && sheet.amount.unitLabel == "g" && sheet.amount.timeMillis == nil && !sheet.amount.changed)
            #expect(sheet.amount.name == last.name)
            try sheet.type("15")
            #expect(sheet.amount.shown == "15" && sheet.amount.changed)

            let first = try AmountSheet(try HandLog.app(catalog: HandLog.usda), food: "usda:170903")
            #expect(first.amount.shown == "1" && first.amount.unitLabel == "container" && first.amount.kcal == 146)
            #expect(try HandLog.amount(first.app, MacroAmountRequest(food: "usda:1")) == nil, "there's none to log")
        }

        @Test func aFoodAddedIsLogged() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            var sheet = try AmountSheet(app, food: "usda:170903")
            try sheet.press(.unit, "g")
            try sheet.type("150")
            let record = UUID().uuidString
            let receipt = try sheet.save(record: record)
            #expect(receipt.kind == "logged" && receipt.name == "Greek yogurt, lowfat" && receipt.kcal == 110 && receipt.undo != nil)
            let food = try #require(try HandLog.stored(app).first)
            #expect(food.id.uuidString == record && food.foodID == "usda:170903" && food.source == .search && food.amountLabel == "150 g")
            #expect(food.date.wholeMilliseconds == HandLog.now && food.day.iso == HandLog.today && food.loggedAt == nil)
            #expect(food.updatedAt.wholeMilliseconds == HandLog.now && food.nutrients.protein == 9.95 * 1.5)
            #expect(try HandLog.undo(app, receipt.undo).kind == "undone")
            #expect(try HandLog.stored(app).isEmpty)
        }

        /// Now, or this time on the day on screen; a time that's picked stands.
        @Test func aFoodIsAddedToTheDayOnScreen() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            let sheet = try AmountSheet(app, food: "usda:170903")
            _ = try sheet.save(record: UUID().uuidString, on: HandLog.yesterday)
            _ = try sheet.save(record: UUID().uuidString, to: HandLog.at(12, 30), on: HandLog.today)
            try MacroCoreSuites.preservingTZ {
                MacroCoreSuites.set("Pacific/Auckland")
                _ = try sheet.save(record: UUID().uuidString, at: HandLog.at(11), zone: "Asia/Tokyo")
            }
            let foods = try HandLog.stored(app)
            #expect(foods.map { $0.date.wholeMilliseconds } == [HandLog.at(9, daysAgo: 1), HandLog.at(11), HandLog.at(12, 30)])
            #expect(foods.map(\.day.iso) == [HandLog.yesterday, "2026-12-15", HandLog.today])
        }

        @Test func aDoubleTapOnAddLogsOnce() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            let sheet = try AmountSheet(app, food: "usda:170903")
            let action = UUID().uuidString
            let record = UUID().uuidString
            let first = try sheet.save(action: action, record: record)
            let second = try sheet.save(action: action, record: record)
            #expect(!first.repeated && second.repeated && second.undo == first.undo)
            #expect(second.status.revision == first.status.revision)
            #expect(try HandLog.stored(app).count == 1)
        }

        /// The answer to the first Add was lost, and the person has changed the amount since. One Undo takes back all there is of it.
        @Test func savedAgainWithOtherNumbersIsStillOneFood() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            var sheet = try AmountSheet(app, food: "usda:170903")
            let record = UUID().uuidString
            _ = try sheet.save(record: record)
            try sheet.press(.unit, "g")
            try sheet.type("150")
            let minute = HandLog.now + 60_000
            let receipt = try sheet.save(record: record, at: minute)
            #expect(receipt.kind == "logged" && receipt.kcal == 110 && !receipt.repeated)
            let food = try #require(try HandLog.stored(app).first)
            #expect(try HandLog.stored(app).count == 1 && food.amountLabel == "150 g")
            #expect(food.updatedAt.wholeMilliseconds == minute && food.loggedAt?.wholeMilliseconds == HandLog.now)

            // In the same millisecond, or on a clock that's been set back, it still takes the place of the one before.
            try sheet.press(.choose, number: 90)
            _ = try sheet.save(record: record, at: HandLog.now)
            #expect(try HandLog.stored(app).map(\.amountLabel) == ["90 g"])
            #expect(try HandLog.undo(app, try sheet.save(record: record, at: HandLog.now).undo).kind == "undone")
            #expect(try HandLog.stored(app).isEmpty)
            // Taken back, and added once more from the sheet that's still open.
            #expect(try sheet.save(record: record, at: HandLog.now).kind == "logged")
            #expect(try HandLog.stored(app).map(\.amountLabel) == ["90 g"])
        }

        @Test func anAddNeedsARecordAndASource() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            let request = try AmountSheet(app, food: "usda:170903").request
            func refused(record: String?, source: String?) {
                let save = MacroAmountSave(action: UUID().uuidString, request: request, record: record, source: source)
                #expect(throws: MacroCoreError.self) { try HandLog.save(app, save) }
            }
            refused(record: nil, source: "search")
            refused(record: "yogurt", source: "search")
            refused(record: UUID().uuidString, source: nil)
            refused(record: UUID().uuidString, source: "guess")
            #expect(try HandLog.stored(app).isEmpty)
        }

        // MARK: Quick add

        @Test func aQuickAddReadsWhatsTyped() throws {
            let app = try HandLog.app()
            func kcal(_ typed: MacroQuickAdd) throws -> Int { try HandLog.quick(app, typed).kcal }
            #expect(try kcal(HandLog.typed("300", protein: "2,5", carbs: "1½")) == 300)
            #expect(try kcal(HandLog.typed(protein: "2,5", carbs: "1½")) == 16)
            #expect(try kcal(HandLog.typed(protein: "30")) == 120, "4, 4 and 9 a gram")
            #expect(try kcal(HandLog.typed("1,000")) == 1_000 && kcal(HandLog.typed("1.000")) == 1)
            #expect(try kcal(HandLog.typed("1.000", mark: ",")) == 1_000 && kcal(HandLog.typed("1,000", mark: ",")) == 1)
            #expect(try kcal(HandLog.typed(protein: "1٫000")) == 4, "a gram, whatever the phone's mark is")
            #expect(try kcal(HandLog.typed("lots", fat: "10")) == 90 && kcal(HandLog.typed("2000000", fat: "10")) == 90)
            #expect(throws: MacroCoreError.self) { try kcal(HandLog.typed("300", mark: "")) }
        }

        @Test func nothingTypedCantBeAdded() throws {
            let app = try HandLog.app()
            #expect(try !HandLog.quick(app, HandLog.typed()).canAdd)
            #expect(try !HandLog.quick(app, HandLog.typed("0", protein: "0", name: "Sandwich")).canAdd)
            #expect(try HandLog.quick(app, HandLog.typed(protein: "0.1")).canAdd && HandLog.quick(app, HandLog.typed("90")).canAdd)
            let receipt = try HandLog.add(app, HandLog.typed("0", name: "Sandwich"))
            #expect(receipt.kind == "notSaved" && receipt.name == "Sandwich")
            #expect(try HandLog.add(app, HandLog.typed()).name == "Quick add")
            #expect(try HandLog.stored(app).isEmpty)
        }

        @Test func aBlankNameLogsQuickAdd() throws {
            let app = try HandLog.app()
            let record = UUID().uuidString
            let receipt = try HandLog.add(app, HandLog.typed("650", protein: "40"), record: record)
            #expect(receipt.kind == "logged" && receipt.name == "Quick add" && receipt.kcal == 650 && receipt.undo != nil)
            let food = try #require(try HandLog.stored(app).first)
            #expect(food.name == "Quick add" && food.source == .quickAdd && food.amountLabel == "1 serving" && food.id.uuidString == record)
            #expect(food.nutrients == Nutrients(kcal: 650, protein: 40, carbs: 0, fat: 0) && food.date.wholeMilliseconds == HandLog.now)
            #expect(try HandLog.add(app, HandLog.typed("90", name: "Airport sandwich")).name == "Airport sandwich")
        }

        @Test func aQuickAddSentAgainIsStillOne() throws {
            let app = try HandLog.app()
            let record = UUID().uuidString
            let action = UUID().uuidString
            _ = try HandLog.add(app, HandLog.typed("300"), action: action, record: record)
            #expect(try HandLog.add(app, HandLog.typed("300"), action: action, record: record).repeated)
            #expect(try HandLog.add(app, HandLog.typed("350"), record: record).kcal == 350)
            #expect(try HandLog.stored(app).map(\.nutrients.kcal) == [350])
        }

        /// "Quick adds count toward yesterday": the day it lands on, which a time picked just after midnight makes the one before.
        @Test func aQuickAddSaysTheDayItLandsOn() throws {
            let app = try HandLog.app()
            func day(_ typed: MacroQuickAdd, at millis: Int64 = HandLog.now) throws -> [String] {
                let day = try HandLog.quick(app, typed, at: millis).day
                return [day.day, day.said]
            }
            #expect(try day(HandLog.typed()) == [HandLog.today, "today"])
            #expect(try day(HandLog.typed(on: HandLog.yesterday)) == [HandLog.yesterday, "yesterday"])
            #expect(try day(HandLog.typed(on: "2026-12-11")) == ["2026-12-11", "date"])
            #expect(try day(HandLog.typed(to: HandLog.at(23, daysAgo: 1)), at: HandLog.at(0, 10)) == [HandLog.yesterday, "yesterday"])

            _ = try HandLog.add(app, HandLog.typed("300", on: HandLog.yesterday))
            try MacroCoreSuites.preservingTZ {
                MacroCoreSuites.set("Pacific/Auckland")
                #expect(try HandLog.quick(app, HandLog.typed(), at: HandLog.at(11), zone: "Asia/Tokyo").day.day == "2026-12-15")
                _ = try HandLog.add(app, HandLog.typed("200"), at: HandLog.at(11), zone: "Asia/Tokyo")
            }
            let foods = try HandLog.stored(app)
            #expect(foods.map(\.day.iso) == [HandLog.yesterday, "2026-12-15"])
            #expect(foods.map { $0.date.wholeMilliseconds } == [HandLog.at(9, daysAgo: 1), HandLog.at(11)])
        }
    }
}
