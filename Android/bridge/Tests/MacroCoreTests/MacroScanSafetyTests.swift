import BridgeSupport
import FoodLogging
import Foundation
import NutritionEngine
import SystemCore
import Testing

@testable import FoodDatabase
@testable import MacroCore

extension MacroCoreSuites {
    /// What a barcode is said to be, where a wrong answer has somebody log another product's numbers, take a drink for a pill or photograph a
    /// label that's known.
    @Suite("Macro's barcodes")
    struct MacroScanSafetyTests {
        typealias Hand = HandCatalogs

        private func folder(_ test: (URL) throws -> Void) throws {
            let folder = try Hand.folder()
            defer { try? FileManager.default.removeItem(at: folder) }
            try test(folder)
        }

        // MARK: What's asked, and of whom

        /// S1: the right length, and a last digit that fits the others.
        @Test func aCodeThatCantBeOneIsNotLookedUp() throws {
            try folder { folder in
                // Every product has the code that is asked for next: were it looked up, it would be found.
                let app = try HandLog.app(catalog: HandLog.usda)
                let wrong = ["2000000001112", "200000000111", "20000000011112", "1", "20000000011111111"]
                for code in wrong {
                    let foods = try Hand.write([.init(code: code, name: "Quillon bar")], in: folder, as: "\(code).db")
                    let labels = try Hand.write([.init(id: 1, code: code, name: "Magnesium")], in: folder, as: "\(code)-labels.db")
                    _ = try Hand.open(app, foods: foods, labels: labels)
                    for kind in ["food", "supplement"] {
                        let answer = try Hand.ask(app, code, kind)
                        #expect(answer == MacroBarcodeAnswer(.notABarcode, code), "\(code) for a \(kind)")
                    }
                    #expect(app.catalog.failures == 0 && app.supplementCatalog?.failures == 0)
                }
            }
        }

        /// S27: a number that no product has is said to be mistyped, whatever is here to ask, and a good one is read however it's typed.
        @Test func aMistypedNumberIsSaid() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            #expect(try Hand.ask(app, "2000000001112").meaning == "notABarcode", "one digit off, and not that the list isn't here yet")
            #expect(try Hand.ask(app, "2 000000 001112") == MacroBarcodeAnswer(.notABarcode, "2000000001112"), "shown as it was read")
            #expect(try Hand.ask(app, "") == MacroBarcodeAnswer(.notABarcode, "") && Hand.ask(app, "oat bar").digits.isEmpty)
            try folder { folder in
                let app = try Hand.app(in: folder)
                for typed in ["2 000000 001111", "2000000-001111", "٢٠٠٠٠٠٠٠٠١١١١", " 2000000001111\n", "02000000001111"] {
                    let answer = try Hand.ask(app, typed)
                    #expect(answer.meaning == "food" && answer.food?.id == Hand.id(Hand.oatBar), "\(typed)")
                }
                #expect(try Hand.ask(app, "٢٠٠٠٠٠٠٠٠١١١١").digits == Hand.oatBar)
            }
            #expect(throws: MacroCoreError.self) { try Hand.ask(app, Hand.oatBar, "pet") }
        }

        /// S3: the person's own come before any catalog's.
        @Test func theirOwnComesFirst() throws {
            try folder { folder in
                let app = try Hand.app(in: folder)
                var own = HandLog.granola()
                own.food.barcode = "0" + Hand.oatBar
                try app.put([own], try HandLog.moment())
                #expect(try Hand.ask(app, Hand.oatBar).food?.id == own.food.id)
                // A bottle of theirs, whatever else has its code. It's theirs and no label.
                var bottle = HandTrackers.fishOil
                bottle.facts.barcode = "0" + Hand.oatBar
                try app.put([bottle], try HandLog.moment())
                let found = try Hand.ask(app, Hand.oatBar)
                #expect(found.meaning == "supplement" && found.food == nil)
                #expect(found.supplement?.stack == bottle.id.uuidString && found.supplement?.label == nil)
                #expect(try Hand.ask(app, Hand.oatBar, "supplement").supplement == found.supplement)
                // One they have of a label the catalog has too.
                var shot = HandTrackers.supplement("My shot", [Dose(time: .morning, count: 1)])
                shot.facts.barcode = "0" + Hand.shot
                try app.put([shot], try HandLog.moment())
                #expect(try Hand.ask(app, Hand.shot).supplement?.name == "My shot")
            }
        }

        /// S3: and a package whose numbers they put right has theirs, on the card and in the log.
        @Test func aCorrectedPackageIsAtTheirNumbers() throws {
            try folder { folder in
                let app = try Hand.app(in: folder)
                var bar = try #require(app.catalog.food(barcode: Hand.oatBar))
                bar.nutrients.kcal = 500
                try app.put([FoodCorrection(food: bar, updatedAt: MacroAppTests.date(HandLog.now))], try HandLog.moment())
                let id = try #require(try Hand.ask(app, Hand.oatBar).food?.id)
                #expect(id == Hand.id(Hand.oatBar))
                var sheet = try AmountSheet(app, food: id)
                try sheet.press(.unit, "g")
                try sheet.type("100")
                #expect(sheet.amount.kcal == 500)
                #expect(try sheet.save(record: UUID().uuidString, source: .barcode).kcal == 500)
            }
        }

        /// S4: a pre-workout isn't logged as a food, nor a protein powder ticked off as a pill.
        @Test func underFiftyCaloriesItsASupplement() throws {
            try folder { folder in
                let app = try Hand.app(in: folder)
                #expect(try Hand.ask(app, Hand.shot).supplement?.label == "dsld:1", "49 on its label")
                #expect(try Hand.ask(app, Hand.lemonade).food?.id == Hand.id(Hand.lemonade), "50 on it")
                #expect(try Hand.ask(app, Hand.shake).supplement?.label == "dsld:4", "160, which no food list has")
                #expect(try Hand.ask(app, Hand.magnesiumDrink).supplement?.label == "dsld:3", "none on it")
                // Somebody who adds a supplement has one, food or not.
                #expect(try Hand.ask(app, Hand.lemonade, "supplement").supplement?.label == "dsld:2")
                #expect(try Hand.ask(app, Hand.oatBar, "supplement") == MacroBarcodeAnswer(.unknown, Hand.oatBar), "a food is none")
            }
        }

        // MARK: What isn't known

        /// S9: nobody is sent to photograph a label for a list that's on its way.
        @Test func notHereYetIsntUnknown() throws {
            try folder { folder in
                let app = try HandLog.app(catalog: HandLog.usda)
                func ask(_ kind: String) throws -> MacroBarcodeAnswer { try Hand.ask(app, Hand.unknown, kind) }
                #expect(try ask("food") == MacroBarcodeAnswer(.notHereYet, Hand.unknown, missing: [.foods, .supplements]))
                #expect(try ask("supplement") == MacroBarcodeAnswer(.notHereYet, Hand.unknown, missing: [.supplements]), "a food is no answer")
                let (foods, labels) = try (Hand.write(in: folder), Hand.write(Hand.labels, in: folder))
                _ = try Hand.open(app, foods: foods)
                #expect(try ask("food").missing == ["supplements"] && ask("supplement").missing == ["supplements"])
                #expect(try Hand.ask(app, Hand.shot).food?.id == Hand.id(Hand.shot), "and until then what the food list knows is a food")
                _ = try Hand.open(app, labels: labels)
                #expect(try ask("food").missing == ["foods"])
                #expect(try ask("supplement") == MacroBarcodeAnswer(.unknown, Hand.unknown), "all that could know a bottle is here")
                #expect(try Hand.ask(app, Hand.lemonade).supplement?.label == "dsld:2", "as on an iPhone without the food list")
                _ = try Hand.open(app, foods: foods, labels: labels)
                #expect(try ask("food") == MacroBarcodeAnswer(.unknown, Hand.unknown))
                // What the person has themselves needs no list.
                _ = try Hand.open(app)
                var own = HandLog.granola()
                own.food.barcode = "0" + Hand.unknown
                try app.put([own], try HandLog.moment())
                #expect(try ask("food").food?.id == own.food.id)
            }
        }

        /// S9: nor for a list that couldn't be read just now.
        @Test func aReadThatFailedIsntUnknown() throws {
            try folder { folder in
                let app = try HandLog.app(catalog: HandLog.usda)
                let good = try (foods: Hand.write(in: folder), labels: Hand.write(Hand.labels, in: folder))
                let foods = try Hand.write(in: folder, as: "foods-broken.db", then: "ALTER TABLE foods RENAME COLUMN popularity TO gone;")
                let labels = try Hand.write(
                    Hand.labels, in: folder, as: "labels-broken.db", then: "ALTER TABLE supplements RENAME COLUMN serving TO gone;")
                _ = try Hand.open(app, foods: foods, labels: good.labels)
                try #require(app.catalog.hasPackagedFoods)
                for _ in 1...2 {
                    #expect(try Hand.ask(app, Hand.unknown) == MacroBarcodeAnswer(.notHereYet, Hand.unknown, missing: [.foods]))
                }
                #expect(try Hand.ask(app, Hand.unknown, "supplement").meaning == "unknown", "the food list isn't asked about a bottle")
                _ = try Hand.open(app, foods: good.foods, labels: labels)
                try #require(app.supplementCatalog != nil)
                #expect(try Hand.ask(app, Hand.unknown) == MacroBarcodeAnswer(.notHereYet, Hand.unknown, missing: [.supplements]))
                #expect(try Hand.ask(app, Hand.unknown, "supplement").missing == ["supplements"])
                #expect(try Hand.ask(app, Hand.oatBar).meaning == "food", "what one that can be read knows is known")
                // One that failed before, and not this time.
                _ = try Hand.open(app, foods: good.foods, labels: good.labels)
                #expect(app.catalog.catalogs[1].match(#""unclosed"#, limit: 1).isEmpty && app.catalog.failures == 1)
                #expect(try Hand.ask(app, Hand.unknown).meaning == "unknown")
            }
        }

        // MARK: What a card says

        @Test func theCardHasWhatTheIPhonesHas() throws {
            try folder { folder in
                let app = try Hand.app(in: folder)
                let bar = try Hand.ask(app, Hand.oatBar)
                #expect(bar.food == MacroScannedFood(id: Hand.id(Hand.oatBar), brand: "Made Up Foods", loggedBefore: false))
                #expect(bar.digits == Hand.oatBar && bar.missing.isEmpty && bar.supplement == nil)
                let named = Hand.Packaged(code: Hand.oatBar, name: "Made up foods")
                let another = try HandLog.app()
                _ = try Hand.open(another, foods: Hand.write([named], in: folder, as: "named.db"))
                #expect(try Hand.ask(another, Hand.oatBar).food?.brand == nil, "the name says it")
                var sheet = try AmountSheet(app, food: Hand.id(Hand.oatBar))
                try sheet.press(.unit, "g")
                try sheet.type("60")
                _ = try sheet.save(record: UUID().uuidString, source: .barcode)
                #expect(try Hand.ask(app, Hand.oatBar, at: HandLog.now + 60_000).food?.loggedBefore == true)

                var fishOil = HandTrackers.fishOil
                (fishOil.facts.barcode, fishOil.facts.brand) = ("0" + Hand.unknown, "Made Up Labs")
                try app.put([fishOil], try HandLog.moment())
                #expect(
                    try Hand.ask(app, Hand.unknown).supplement
                        == MacroScannedSupplement(
                            stack: fishOil.id.uuidString, name: "Fish oil", brand: "Made Up Labs", form: "softgel",
                            schedule: [
                                MacroSchedule(serving: MacroServing(count: 2, unit: "softgels"), times: ["morning"]),
                                MacroSchedule(serving: MacroServing(count: 1, unit: "softgel"), times: ["evening"]),
                            ], paused: false, take: MacroServing(count: 2, unit: "softgels")))
                #expect(
                    try Hand.ask(app, Hand.shake).supplement
                        == MacroScannedSupplement(
                            label: "dsld:4", name: "Whey shake", brand: "Made Up Labs", form: "capsule", schedule: [], paused: false),
                    "nothing to take before it's in the stack")
            }
        }

        /// A found food's amount is the sheet's, at what the person last had of it, and the person's own by its label is found and opened by
        /// their numbers.
        @Test func theCardsAmountIsTheSheets() throws {
            try folder { folder in
                let app = try Hand.app(in: folder)
                var first = try AmountSheet(app, food: Hand.id(Hand.oatBar))
                #expect(first.amount.unit != "g" && first.amount.kcal == 168, "a pack of 40 g to begin with")
                try first.press(.unit, "g")
                try first.type("60")
                _ = try first.save(record: UUID().uuidString, source: .barcode)
                let id = try #require(try Hand.ask(app, Hand.oatBar, at: HandLog.now + 60_000).food?.id)
                let again = try AmountSheet(app, food: id, at: HandLog.now + 60_000)
                #expect(again.amount.unit == "g" && again.amount.kcal == 252, "as much as the last time")

                var own = HandLog.granola()
                own.food.barcode = "0" + Hand.unknown
                try app.put([own], try HandLog.moment())
                let scanned = try #require(try Hand.ask(app, Hand.unknown).food?.id)
                var granola = try AmountSheet(app, food: scanned)
                try granola.press(.unit, "g")
                try granola.type("100")
                #expect(granola.amount.kcal == 450)
            }
        }

        /// The line under the camera has the number that the page behind it has.
        @Test func loggedFromAScanSaysWhatsLeft() throws {
            try folder { folder in
                let app = try HandPlan.cutting()
                _ = try Hand.open(app, foods: Hand.write(in: folder))
                func log(_ grams: String, _ source: EntrySource = .barcode, on day: String? = nil) throws -> MacroReceipt {
                    var sheet = try AmountSheet(app, food: Hand.id(Hand.oatBar))
                    try sheet.press(.unit, "g")
                    try sheet.type(grams)
                    return try sheet.save(record: UUID().uuidString, on: day, source: source)
                }
                func left(on day: String? = nil) throws -> Int { try HandLog.logger(app, on: day).header.now }
                let before = try left()
                let logged = try log("100")
                #expect(logged.kind == "logged" && logged.dayLeft == before - 420)
                #expect(try logged.dayLeft == left() && logged.status.revision == app.revision)
                #expect(try log("50", .search).dayLeft == nil, "the page itself is seen then")
                let over = try log("900")
                #expect(try #require(over.dayLeft) < 0 && over.dayLeft == left())
                // Of the day it was logged on.
                let yesterday = HandTrackers.today.adding(days: -1).iso
                #expect(try log("100", on: yesterday).dayLeft == left(on: yesterday))
                #expect(try left(on: yesterday) != left())
            }
        }

        /// What's left is worked out after the food is in, which can save the week's check-in: the receipt is of after that, or the page would
        /// be read again for it.
        @Test func theReceiptIsOfAfterWhatsLeft() throws {
            try folder { folder in
                let app = try HandPlan.cutting()
                _ = try Hand.open(app, foods: Hand.write(in: folder))
                _ = try HandLog.logger(app)
                let nextMonday = HandLog.at(9, daysAgo: -7)
                let before = app.revision
                var sheet = try AmountSheet(app, food: Hand.id(Hand.oatBar), at: nextMonday)
                try sheet.press(.unit, "g")
                try sheet.type("100")
                let logged = try sheet.save(record: UUID().uuidString, source: .barcode)
                #expect(logged.dayLeft != nil && logged.status.revision == app.revision && app.revision > before + 1, "the food and the check-in")
            }
        }

        /// Without a target there's nothing to have left.
        @Test func withoutATargetNothingsLeft() throws {
            try folder { folder in
                let app = try Hand.app(in: folder)
                try #require(try HandLog.logger(app).header.reading == "logged")
                var sheet = try AmountSheet(app, food: Hand.id(Hand.oatBar))
                try sheet.press(.unit, "g")
                try sheet.type("100")
                let logged = try sheet.save(record: UUID().uuidString, source: .barcode)
                #expect(logged.kind == "logged" && logged.dayLeft == nil)
            }
        }

        /// What "Take … now" says is what's taken, and a paused one has none to say: nothing of it can be taken until it's resumed.
        @Test func whatTheBottleSaysIsTaken() throws {
            for paused in [false, true] {
                var fishOil = HandTrackers.fishOil
                (fishOil.facts.barcode, fishOil.paused) = ("0" + Hand.unknown, paused)
                let app = try HandTrackers.app([fishOil])
                let found = try #require(try Hand.ask(app, Hand.unknown).supplement)
                #expect(found.paused == paused && found.take == (paused ? nil : MacroServing(count: 2, unit: "softgels")))
                let taken = try HandTrackers.extra(app, fishOil)
                #expect(taken.kind == (paused ? "tooLate" : "extraTaken") && taken.tracker?.serving == found.take, "paused: \(paused)")
                #expect(found.schedule.count == 2, "its plan is there still")
            }
            // Not the label's serving, where another is planned.
            var three = HandTrackers.supplement("Zinc", [Dose(time: .morning, count: 3)], serving: 2, unit: "tablet")
            three.facts.barcode = "0" + Hand.unknown
            #expect(try Hand.ask(HandTrackers.app([three]), Hand.unknown).supplement?.take == MacroServing(count: 3, unit: "tablets"))
            // With no plan for it, the label's.
            var loose = HandTrackers.supplement("Magnesium", [], serving: 3, unit: "tablet")
            loose.facts.barcode = "0" + Hand.unknown
            let app = try HandTrackers.app([loose])
            #expect(try Hand.ask(app, Hand.unknown).supplement?.take == MacroServing(count: 3, unit: "tablets"))
        }

        /// Asking about a code changes nothing.
        @Test func askingSavesNothing() throws {
            try folder { folder in
                let app = try Hand.app(in: folder)
                let revision = app.revision
                app.beforeSave = { Issue.record("\($0) was saved") }
                for code in [Hand.oatBar, Hand.shake, Hand.unknown, "1"] { for kind in ["food", "supplement"] { _ = try Hand.ask(app, code, kind) } }
                #expect(app.revision == revision)
            }
        }
    }
}
