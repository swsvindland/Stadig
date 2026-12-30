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
                var app = try HandLog.app(catalog: HandLog.usda)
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
                // One process has one file of foods.
                app = try HandLog.app(catalog: HandLog.usda)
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

        /// S1: nor is one the camera reads. S26: and one it reads once may be misread.
        @Test func theCameraNeedsAGoodCodeTwice() throws {
            try folder { folder in
                let app = try Hand.app(in: folder)
                let scan = HandScan(app: app)
                for _ in 1...4 { #expect(try scan.see([], ["2000000001112", "20000000", ""]).newBarcode == nil) }
                #expect(try scan.see([], [Hand.oatBar]).found == nil && scan.see([], [Hand.shot]).found == nil)
                #expect(try scan.see([], [Hand.oatBar]).found == nil, "another in between: one of them was misread")
                #expect(try scan.see([], [Hand.oatBar]).found?.food?.id == Hand.id(Hand.oatBar))
            }
        }

        /// S9 by the camera: what isn't here to ask is said with the code, so that it isn't called new.
        @Test func aCodeSeenIsntCalledNewWithoutItsLists() throws {
            try folder { folder in
                let app = try HandLog.app(catalog: HandLog.usda)
                #expect(try HandScan(app: app).hold([], [Hand.unknown]).missing == ["foods", "supplements"])
                #expect(try HandScan(app: app, kind: "supplement").hold([], [Hand.unknown]).missing == ["supplements"])
                let foods = try Hand.write(in: folder, as: "broken.db", then: "ALTER TABLE foods RENAME COLUMN popularity TO gone;")
                _ = try Hand.open(app, foods: foods, labels: Hand.write(Hand.labels, in: folder, as: "first.db"))
                let scan = HandScan(app: app)
                #expect(try scan.hold([], [Hand.unknown]).missing == ["foods"], "it's here, and couldn't be read")
                #expect(try scan.see([], [Hand.unknown]).missing == ["foods"])
                let next = try HandScan(app: Hand.app(in: folder)).hold([], [Hand.unknown])
                #expect(next.missing.isEmpty && next.newBarcode == Hand.unknown, "with both to be read it is new")
            }
        }

        // MARK: What a label says

        private func scan() throws -> HandScan { HandScan(app: try HandLog.app(catalog: HandLog.usda)) }

        private func value(_ screen: MacroScanScreen, _ key: String) -> MacroReadValue? { (screen.core + screen.others).first { $0.key == key } }

        /// S5: once is seen, twice is sure, and one misread picture is outvoted.
        @Test func aValueSeenOnceIsNotSaidToBeSure() throws {
            let scan = try scan()
            let good = DrawnPackage(["Nutrition Facts", "Calories 230", "Total Fat 8g", "Protein 3g"]).lines()
            let misread = DrawnPackage(["Nutrition Facts", "Calories 280", "Total Fat 8g", "Protein 3g"]).lines()
            var screen = try scan.see(misread)
            #expect(value(screen, "kcal")?.amount?.value == 280 && screen.core.allSatisfy { !$0.sure } && screen.sure == 0 && !screen.ready)
            screen = try scan.see(good)
            #expect(value(screen, "kcal")?.sure == false && value(screen, "fat")?.sure == true && screen.sure == 2)
            try scan.see(good)
            screen = try scan.see(good)
            #expect(value(screen, "kcal") == MacroReadValue(key: "kcal", amount: MacroQuantity(value: 230, unit: "kcal"), sure: true))
            #expect(screen.sure == 3 && screen.ready)

            let bottle = HandScan(app: scan.app, kind: "supplement")
            let lines = try DrawnPackage.named("fish oil panel").lines()
            #expect(try bottle.see(lines).supplementLines.contains(where: \.sure) == false)
            #expect(try bottle.see(lines).supplementLines.allSatisfy(\.sure))
        }

        /// S7: nothing past what a food can have in a serving is taken.
        @Test func nineThousandCaloriesArentRead() throws {
            let scan = try scan()
            let screen = try scan.hold("Nutrition Facts", "Calories 9000", "Total Fat 800g", "Sodium 160mg", "Protein 3g")
            #expect(value(screen, "kcal")?.amount == nil && value(screen, "fat")?.amount == nil && value(screen, "sodium")?.sure == true)
            let rows = ["Nutrition Facts", "Calories 9000", "Total Fat 800g", "Total Carb. 37g", "Total Sugars 12g", "Sodium 160mg", "Protein 3g"]
            let review = try #require(try HandLabel.read(scan.app, DrawnPackage(rows)).review)
            #expect(review.draft.typed.kcal == "0" && review.draft.typed.fat == "0")
            #expect(review.notes.first == MacroLabelNote(kind: "unread", values: ["kcal", "fat"]))
        }

        /// S10: "<1 g" is half a gram, and an O, an l and a last 9 are the 0, the 1 and the g they were printed as.
        @Test func misreadDigitsAreMended() throws {
            let rows = [
                "Nutrition Facts", "Calories 50", "Total Fat Og", "Sodium less than 5mg", "Total Carb. 129", "Dietary Fiber <1g", "Total Sugars <lg",
            ]
            let review = try #require(try HandLabel.read(scan().app, DrawnPackage(rows)).review)
            let amounts = review.draft.reading.amounts
            #expect(["fiber", "fat", "sugar", "carbs", "sodium"].map { amounts[$0] } == [0.5, 0, 0.5, 12, 2.5], "\(amounts)")
        }

        /// S11: per 100 g, a serving that's lighter than what's in it would make a food of nothing but fat.
        @Test func aServingLighterThanItsMacrosIsntTaken() throws {
            let scan = try scan()
            let rows = ["Nutrition Facts", "Serving size 1 bar (5g)", "Calories 230", "Total Fat 8g", "Total Carb. 37g", "Protein 3g"]
            let review = try #require(try HandLabel.read(scan.app, DrawnPackage(rows)).review)
            #expect(review.draft.reading.servingGrams == nil && review.draft.reading.servingLabel == "1 bar")
            try scan.hold(DrawnPackage(rows).lines())
            #expect(try scan.review().review?.draft.reading.servingGrams == nil)
            var draft = review.draft
            draft.typed.name = "Bar"
            try HandLabel.save(scan.app, draft)
            let food = try #require(try HandLabel.foods(scan.app).first)
            #expect(food.basis == .serving && food.nutrients.kcal == 230)
        }

        /// S12: and it stays said for as long as the review is open, whatever is typed.
        @Test func whatDoesntAddUpIsSaid() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            func notes(_ rows: String...) throws -> [String] {
                let review = try #require(try HandLabel.read(app, DrawnPackage(["Nutrition Facts"] + rows)).review)
                #expect(try HandLabel.check(app, review.draft) == review)
                return review.notes.map(\.kind)
            }
            #expect(try notes("Calories 230", "Total Fat 8g", "Total Carb. 37g", "Protein 3g") == ["check"])
            #expect(try notes("Calories 530", "Total Fat 8g", "Total Carb. 37g", "Protein 3g") == ["dontAddUp", "check"])
            #expect(try notes("Calories 230", "Total Fat 8g", "Total Carb. 37g", "Total Sugars 72g", "Protein 3g") == ["partOverTotal", "check"])
            #expect(
                try notes("Calories 530", "Total Fat 8g", "Saturated Fat 18g", "Total Carb. 37g", "Protein 3g")
                    == ["dontAddUp", "partOverTotal", "check"])
        }

        /// S13, S14: a number nobody read is named, and calories that were worked out are said to be.
        @Test func whatWasntReadIsNamed() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            let worked = try HandLabel.review(app, "Nutrition Facts", "Total Fat 8g", "Total Carb. 37g", "Protein 3g", "Sodium 160mg")
            #expect(worked.draft.typed.kcal == "232" && worked.notes.map(\.kind) == ["estimated", "check"])
            let half = try HandLabel.review(app, "Nutrition Facts", "Serving size 1 cup", "Calories 230", "Total Fat 8g", "Sodium 160mg")
            #expect(half.notes == [MacroLabelNote(kind: "unread", values: ["carbs", "protein"]), MacroLabelNote(kind: "check", values: [])])
            #expect(half.draft.typed.carbs == "0" && half.draft.typed.protein == "0" && half.draft.reading.missing.contains("carbs"))
            let screen = try HandScan(app: app).hold("Nutrition Facts", "Total Fat 8g", "Total Carb. 37g", "Protein 3g")
            #expect(value(screen, "kcal")?.amount == nil, "none are worked out while the label's still being read")
        }

        /// S14: of a vitamin that wasn't read nothing is known, and it isn't none of it.
        @Test func anUnreadVitaminIsUnknown() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            var draft = try HandLabel.review(
                app, "Nutrition Facts", "Serving size 1 cup (100g)", "Calories 230", "Total Fat 8g", "Total Carb. 37g", "Protein 3g", "Iron 8mg",
                "Calcium 0mg"
            ).draft
            #expect(draft.reading.missing.contains("vitaminD") && !draft.reading.missing.contains("iron"))
            draft.typed.name = "Oats"
            try HandLabel.save(app, draft)
            let food = try #require(try HandLabel.foods(app).first)
            #expect(food.extras == ["iron": 8, "calcium": 0] && food.nutrients.sodium == nil && food.nutrients.fiber == nil)
        }

        /// S16: no food without a name and calories, whatever the page's button did.
        @Test func withoutCaloriesNothingIsSaved() throws {
            let app = try HandLog.app(catalog: HandLog.usda)
            let read = try HandLabel.review(app, "Nutrition Facts", "Calories 230", "Total Fat 8g", "Total Carb. 37g", "Protein 3g").draft
            for (name, kcal) in [("", "230"), (" ", "230"), ("Oats", ""), ("Oats", "  ")] {
                var draft = read
                (draft.typed.name, draft.typed.kcal) = (name, kcal)
                #expect(try !HandLabel.check(app, draft).canSave && HandLabel.check(app, draft).refused.isEmpty)
                let saved = try HandLabel.save(app, draft)
                #expect(saved.receipt.kind == "notSaved" && saved.food == nil)
            }
            #expect(try HandLabel.foods(app).isEmpty)
        }

        // MARK: When a scan counts

        /// S18: while a photo is framed, a code beside the plate isn't looked up and a label beside it isn't read.
        @Test func aPausedScanLooksNothingUp() throws {
            try folder { folder in
                let scan = HandScan(app: try Hand.app(in: folder))
                let panel = try DrawnPackage.named("oat panel").lines()
                try scan.see(panel, [Hand.oatBar])
                for _ in 1...3 {
                    let paused = try scan.see(panel, [Hand.oatBar], paused: true)
                    #expect(paused.found == nil && paused.sure == 0 && !paused.isReading && paused.panelSeen)
                }
                #expect(try scan.see(panel).sure == 11, "and then it goes on")

                // Nor is one that was new, when its list has come meanwhile.
                let early = HandScan(app: try HandLog.app(catalog: HandLog.usda))
                #expect(try early.hold([], [Hand.oatBar]).newBarcode == Hand.oatBar)
                _ = try Hand.open(early.app, foods: Hand.write(in: folder, as: "later.db"), labels: nil)
                #expect(try early.see([], [Hand.oatBar], paused: true).found == nil && early.see([], [Hand.oatBar]).found != nil)
            }
        }

        /// S18: a picture that was on its way when the scan ended isn't another package's.
        @Test func afterTheEndNothingCounts() throws {
            try folder { folder in
                let scan = HandScan(app: try Hand.app(in: folder))
                try scan.hold("Nutrition Facts", "Calories 230", "Total Fat 8g", "Total Carb. 37g", "Protein 3g")
                let review = try scan.review()
                #expect(try scan.hold(DrawnPackage(["Calories 999", "Sodium 5mg"]).lines(), [Hand.oatBar]).found == nil)
                #expect(try scan.see().sure == 4 && scan.review() == review)

                // The food is theirs to fill in by then, though its list has come.
                let early = HandScan(app: try HandLog.app(catalog: HandLog.usda))
                try early.hold(try DrawnPackage.named("oat panel").lines(), [Hand.oatBar])
                let own = try early.review()
                _ = try Hand.open(early.app, foods: Hand.write(in: folder, as: "later.db"), labels: nil)
                #expect(try early.see([], [Hand.oatBar]).found == nil && early.review() == own && own.review != nil)
            }
        }

        /// Nor does a barcode in the picture that ended it, one that waited for its list: the first that's known is what was found.
        @Test func theFirstOneKnownIsWhatWasFound() throws {
            try folder { folder in
                let scan = HandScan(app: try HandLog.app(catalog: HandLog.usda))
                #expect(try scan.hold([], [Hand.puffsHere]).newBarcode == Hand.puffsHere)
                try scan.see([], [Hand.oatBar])
                _ = try Hand.open(scan.app, foods: Hand.write(in: folder), labels: nil)
                #expect(try scan.see([], [Hand.oatBar, Hand.puffsHere]).found?.food?.id == Hand.id(Hand.oatBar))
            }
        }

        /// S19: nothing that's seen, found, reviewed or read from a photo is in the store by itself.
        @Test func aScanWritesNothing() throws {
            try folder { folder in
                let file = folder.appendingPathComponent("macro.db")
                let app = try HandLog.app(path: file.path, catalog: HandLog.usda)
                _ = try Hand.open(app, foods: Hand.write(in: folder), labels: Hand.write(Hand.labels, in: folder))
                _ = try HandLog.settle(app)
                func stored() -> [Data?] { ["", "-wal"].map { FileManager.default.contents(atPath: file.path + $0) } }
                let (before, revision) = (stored(), app.revision)
                app.beforeSave = { Issue.record("saved a \($0)") }
                app.beforeDelete = { Issue.record("deleted a \($0)") }
                for (kind, code) in [("food", Hand.oatBar), ("food", Hand.shot), ("supplement", Hand.shot), ("supplement", Hand.unknown)] {
                    let scan = HandScan(app: app, kind: kind)
                    try scan.see(try DrawnPackage.named("oat panel").lines())
                    try scan.see(try DrawnPackage.named("fish oil panel").lines())
                    try scan.hold([], [code])
                    _ = try scan.review()
                }
                let review = try #require(try HandLabel.read(app, try DrawnPackage.named("oat panel")).review)
                _ = try HandLabel.check(app, review.draft, mark: ",")
                _ = try HandLabel.read(app, try DrawnPackage.named("fish oil panel"))
                #expect(stored() == before && app.revision == revision && before[0]?.isEmpty == false)
            }
        }

        // MARK: What's kept of a label

        /// S22: back from the amount and saved again, changed or not, it's one food, and not two with one barcode.
        @Test func savedAgainItsOneFood() throws {
            let scan = try scan()
            try scan.hold(try DrawnPackage.named("oat front").lines(), [Hand.unknown])
            try scan.hold(try DrawnPackage.named("oat panel").lines())
            var draft = try #require(try scan.review().review).draft
            let first = try HandLabel.save(scan.app, draft)
            let revision = scan.app.revision
            let same = try HandLabel.save(scan.app, draft)
            #expect(same.receipt.kind == "nothing" && same.food == first.food && scan.app.revision == revision)
            draft.typed.kcal = "240"
            #expect(try HandLabel.save(scan.app, draft).food == first.food)
            // The clock was set back meanwhile.
            draft.typed.kcal = "250"
            #expect(try HandLabel.save(scan.app, draft, at: HandLog.now - 86_400_000).food == first.food)
            // And reviewed anew from the same scan, whose answer was lost.
            let again = try #require(try scan.review().review).draft
            #expect(try HandLabel.save(scan.app, again).food == first.food)
            let foods = try HandLabel.foods(scan.app)
            #expect(foods.count == 1 && foods[0].barcode == "0" + Hand.unknown && foods[0].id == first.food)
            #expect(try Hand.ask(scan.app, Hand.unknown).food?.id == first.food)
        }

        /// How Swift lets go of a scan while its page still has the id.
        enum Lost: String, CaseIterable { case ended, anotherScanner, restored }

        /// The next package under a scan's id isn't the last one's food: saved over it, the first would be gone, and its barcode with it.
        @Test(arguments: Lost.allCases) func theNextPackageIsAFoodOfItsOwn(lost: Lost) throws {
            try folder { folder in
                let path = folder.appendingPathComponent("macro.db").path
                let first = HandScan(app: try HandLog.app(path: path, catalog: HandLog.usda))
                try first.hold(try DrawnPackage.named("oat front").lines(), [Hand.unknown])
                try first.hold(try DrawnPackage.named("oat panel").lines())
                let oats = try #require(try first.review().review).draft
                var app = first.app
                switch lost {
                case .ended: app = try MacroApp(path: path, catalogPath: HandLog.usda, inMemory: false)
                case .anotherScanner: try HandScan(app: app).see()
                case .restored: app.letGo(of: .scan, after: .restore)
                }
                let kept = try HandLabel.save(app, oats)
                // Back from the review, the page goes on with the id it had.
                let next = HandScan(app: app, id: first.id)
                try next.hold("Nutrition Facts", "Calories 120", "Total Fat 5g", "Total Carb. 10g", "Protein 9g")
                try next.hold([], [Hand.shake])
                var crisp = try #require(try next.review().review).draft
                crisp.typed.name = "Peanut Crisp"
                let saved = try HandLabel.save(app, crisp)
                #expect(kept.receipt.kind == "saved" && saved.receipt.kind == "saved" && saved.food != kept.food)
                #expect(try HandLabel.foods(app).map(\.name).sorted() == ["Oat Crunch", "Peanut Crisp"])
                #expect(try Hand.ask(app, Hand.unknown).food?.id == kept.food && Hand.ask(app, Hand.shake).food?.id == saved.food)
            }
        }

        /// The same with two bottles, where the zinc's barcode would offer the vitamin D to take.
        @Test func theNextBottleIsASupplementOfItsOwn() throws {
            try folder { folder in
                let path = folder.appendingPathComponent("macro.db").path
                let first = HandScan(app: try HandLog.app(path: path, catalog: HandLog.usda), kind: "supplement")
                func bottle(_ scan: HandScan, _ name: String, _ code: String, _ rows: [String]) throws -> MacroSupplementDraft {
                    try scan.hold(DrawnPackage(["Supplement Facts", "Serving Size 1 Softgel"] + rows).lines(), [code])
                    var draft = try #require(scan.review().supplement).draft
                    draft.name = name
                    return draft
                }
                let vitamins = try bottle(first, "D3 and K2", Hand.unknown, ["Vitamin D3 50 mcg", "Vitamin K2 100 mcg"])
                let app = try MacroApp(path: path, catalogPath: HandLog.usda, inMemory: false)
                try HandStack.save(app, vitamins)
                let zinc = try bottle(HandScan(app: app, id: first.id, kind: "supplement"), "Zinc", Hand.shake, ["Zinc 11 mg", "Copper 2 mg"])
                try HandStack.save(app, zinc)
                #expect(try HandStack.stored(app).map(\.facts.name).sorted() == ["D3 and K2", "Zinc"])
                for (code, draft) in [(Hand.unknown, vitamins), (Hand.shake, zinc)] {
                    let found = try #require(try Hand.ask(app, code, "supplement").supplement)
                    #expect(found.name == draft.name && found.stack == draft.id && found.take != nil)
                }
            }
        }

        /// S24: what was read from a label says so, for as long as it's kept: each line is to be checked against it.
        @Test func eachSaysWhereItsFrom() throws {
            let scan = HandScan(app: try HandLog.app(catalog: HandLog.usda), kind: "supplement")
            try scan.hold(try DrawnPackage.named("fish oil front").lines(), [Hand.unknown])
            try scan.hold(try DrawnPackage.named("fish oil panel").lines())
            let editor = try #require(try scan.review().supplement)
            #expect(editor.source == "label" && editor.draft.name == "Fish Oil" && editor.canSave && editor.draft.id != scan.id)
            #expect(editor.draft.origin == MacroLabelOrigin(id: "custom:" + editor.draft.id, source: "label", barcode: "0" + Hand.unknown))
            #expect(try HandStack.read(scan.app, editor.draft, "addTime").source == "label")
            try HandStack.save(scan.app, editor.draft)
            let id = try #require(UUID(uuidString: editor.draft.id))
            let kept = try #require(try scan.app.get(Supplement.self, id: id))
            #expect(try HandStack.open(scan.app, kept).source == "label")
            #expect(try HandStack.open(scan.app).source == "custom", "one that's typed in is theirs")
            // One from the database can have another recipe by now, which its editor says for as long.
            try folder { folder in
                let app = try Hand.app(in: folder)
                let start = MacroSupplementEditorRequest(start: MacroSupplementStart(label: "dsld:1"), mark: ".")
                let listed = try #require(try HandStack.editor(app, start))
                #expect(try listed.source == "dsld" && HandStack.read(app, listed.draft, "addTime").source == "dsld")
                try HandStack.save(app, listed.draft)
                #expect(try HandStack.editor(app, start)?.source == "dsld")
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
