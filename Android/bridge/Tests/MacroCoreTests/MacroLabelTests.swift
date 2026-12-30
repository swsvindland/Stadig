import BridgeSupport
import FoodLogging
import Foundation
import NutritionEngine
import SystemCore
import Testing

@testable import FoodDatabase
@testable import MacroCore

extension MacroCoreSuites {
    /// A label's photo, the review of what it says, and the food it makes. What a panel says is FoodDatabase's, and tested there.
    @Suite("Macro's labels")
    struct MacroLabelTests {
        typealias Hand = HandCatalogs

        private func app() throws -> MacroApp { try HandLog.app(catalog: HandLog.usda) }

        /// Every drawn label from one photo, held level and a little off.
        @Test(arguments: DrawnPackage.all, [0.0, -4, 7]) func aPhotoIsReadAsItStands(package: DrawnPackage, tilt: Double) throws {
            let app = try app()
            var opened = try HandLabel.read(app, package, tilt: tilt, barcode: Hand.unknown)
            guard package.reads.panel else {
                // No label's words upright, so it's asked for turned, and then there's none.
                #expect(opened == MacroLabelOpened(turn: 90))
                let turns = [0, 90, 270].map { HandLabel.turn(package.lines(tilt: tilt), turned: $0) }
                #expect(try HandLabel.read(app, turns, kind: package.kind) == MacroLabelOpened())
                return
            }
            if opened.turn == 90 {
                // Too few of a label's words in English to be sure which way up it is. The same again changes nothing.
                let turns = [0, 90, 270].map { turned in
                    HandLabel.turn(
                        turned == 0 ? package.lines(tilt: tilt) : [], turned: turned, width: package.width, height: package.height)
                }
                opened = try HandLabel.read(app, turns, kind: package.kind, barcode: Hand.unknown)
            }
            if package.kind == "supplement" {
                let editor = try #require(opened.supplement)
                #expect(
                    editor.draft.lines.map { DrawnPackage.Line(name: $0.name, amount: Double($0.amount) ?? -1, unit: $0.unit) } == package.reads.lines
                )
                #expect(editor.draft.name.isEmpty && !editor.canSave && editor.draft.origin?.barcode == "0" + Hand.unknown)
                return
            }
            let review = try #require(opened.review)
            let (reading, typed) = (review.draft.reading, review.draft.typed)
            let amounts = try #require(package.reads.amounts)
            #expect(typed.name.isEmpty && typed.brand.isEmpty && !review.canSave && review.draft.barcode == Hand.unknown, "it's for them to name")
            let kcal = package.reads.unread?.contains("kcal") == true ? reading.amounts["kcal"] : amounts["kcal"]
            for (field, amount) in [
                (typed.kcal, kcal), (typed.protein, amounts["protein"]), (typed.carbs, amounts["carbs"]), (typed.fat, amounts["fat"]),
            ] {
                #expect(Double(field) == amount)
            }
            #expect(reading.servingGrams == package.reads.grams)
        }

        /// Upright first, then turned right, then left, until it reads as a label; the turn that reads most like one is the one.
        @Test func aPictureOnItsSideIsAskedForAgain() throws {
            let app = try app()
            let panel = try DrawnPackage.named("oat panel")
            let noise = DrawnPackage(["calor", "sdnuop"]).lines()
            let sideways = HandLabel.turn(noise)
            #expect(try HandLabel.read(app, []) == MacroLabelOpened(turn: 0))
            #expect(try HandLabel.read(app, [sideways]) == MacroLabelOpened(turn: 90))
            let right = HandLabel.turn(panel.lines(), turned: 90, height: panel.height)
            let read = try #require(try HandLabel.read(app, [sideways, right]).review)
            #expect(read.draft.reading.amounts["kcal"] == 230)
            #expect(try HandLabel.read(app, [sideways, HandLabel.turn(noise, turned: 90)]) == MacroLabelOpened(turn: 270))
            let left = HandLabel.turn(panel.lines(), turned: 270, height: panel.height)
            #expect(try HandLabel.read(app, [sideways, HandLabel.turn([], turned: 90), left]).review?.draft.reading == read.draft.reading)
            // Settled by the first, whatever was sent after it.
            let short = DrawnPackage(["Nutrition Facts", "Calories 120", "Total Fat 5g", "Total Carb. 12g", "Protein 9g", "Sodium 40mg"])
            let upright = HandLabel.turn(short.lines(), height: short.height)
            let settled = try #require(try HandLabel.read(app, [upright]).review).draft.reading
            #expect(try HandLabel.read(app, [upright, right]).review?.draft.reading == settled && settled.amounts["kcal"] == 120)
            #expect(throws: MacroCoreError.self) { try HandLabel.read(app, [right]) }
            #expect(throws: MacroCoreError.self) { try HandLabel.read(app, [sideways, left]) }
            #expect(throws: MacroCoreError.self) { try HandLabel.read(app, [upright], kind: "pet") }
        }

        /// What's sent to the page and back is what was read, to the last digit: the food is the one the iPhone makes of the same label.
        @Test(arguments: DrawnPackage.all.filter { $0.kind == "food" && $0.reads.panel } + [Self.milk])
        func theReadingComesBackAsItWent(package: DrawnPackage) throws {
            let text = LabelText(lines: package.lines(), width: Int(package.width), height: Int(package.height))
            let reading = try #require(text.nutrition)
            let sent = MacroLabelReading(reading)
            var back = try LabelReading(sent)
            back.fieldsRead = reading.fieldsRead
            #expect(back == reading && MacroLabelReading(back) == sent)
            #expect(package.label != Self.milk.label || sent.servingMilliliters == 240)
            var draft = try #require(try HandLabel.read(app(), package, barcode: Hand.unknown).review?.draft ?? Self.draft(sent))
            draft.typed.name = "Mine"
            let app = try app()
            let id = try #require(try HandLabel.save(app, draft).food)
            var food = reading.food(name: "Mine", brand: nil, barcode: draft.barcode)
            food.id = id
            #expect(try HandLabel.foods(app) == [food])
        }

        /// One that's measured, not weighed.
        private static let milk = DrawnPackage([
            "Nutrition Facts", "Serving size 1 cup (240 mL)", "Calories 120", "Total Fat 5g", "Total Carb. 12g", "Protein 9g",
        ])

        private static func draft(_ reading: MacroLabelReading) -> MacroLabelDraft {
            let field = { (key: String) in MacroSupplementDraft.text(reading.amounts[key] ?? 0) }
            return MacroLabelDraft(
                id: UUID().uuidString, reading: reading, barcode: HandCatalogs.unknown,
                typed: MacroFoodTyped(
                    name: "", brand: "", kcal: field("kcal"), protein: field("protein"), carbs: field("carbs"), fat: field("fat"), mark: "."))
        }

        /// The next time it's scanned it's found, by the code it was photographed for and by one the camera had seen.
        @Test func theCodeStaysWithTheFood() throws {
            let folder = try Hand.folder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try Hand.app(in: folder)
            var draft = try HandLabel.review(
                app, "Nutrition Facts", "Calories 120", "Total Fat 5g", "Protein 9g", "Sodium 40mg", barcode: Hand.unknown
            )
            .draft
            draft.typed.name = "Tin of beans"
            let saved = try HandLabel.save(app, draft)
            #expect(saved.receipt.kind == "saved" && saved.refused.isEmpty)
            let found = try Hand.ask(app, Hand.unknown)
            #expect(found.meaning == "food" && found.food?.id == saved.food)
            // And it's logged as any food of theirs, by its label.
            let sheet = try AmountSheet(app, food: saved.food)
            #expect(sheet.amount.kcal == 120)
            #expect(try sheet.save(record: UUID().uuidString, source: .label).kcal == 120)

            let scan = HandScan(app: app)
            let code = "2000000009995"
            try #require(Barcode.isValid(code))
            try scan.hold(try DrawnPackage.named("oat front").lines(), [code])
            try scan.hold(try DrawnPackage.named("oat panel").lines())
            let review = try #require(try scan.review().review)
            let oats = try HandLabel.save(app, review.draft)
            #expect(try HandScan(app: app).hold([], [code]).found?.food?.id == oats.food)
            #expect(try HandLabel.foods(app).map(\.barcode).sorted { $0 ?? "" < $1 ?? "" } == ["0" + Hand.unknown, "0" + code])
        }

        /// A number is read by the mark it was typed with, and typed anew when the phone has another by then.
        @Test func aThousandIsAThousand() throws {
            let app = try app()
            let rows = ["Nutrition Facts", "Serving size 1 tray", "Calories 1,250", "Total Fat 0.25g", "Total Carb. 112.5g", "Protein 9g"]
            func review(_ mark: String) throws -> MacroLabelReview {
                try #require(try HandLabel.read(app, DrawnPackage(rows), mark: mark).review)
            }
            let (point, comma) = (try review("."), try review(","))
            #expect(point.draft.typed == MacroFoodTyped(name: "", brand: "", kcal: "1250", protein: "9", carbs: "112.5", fat: "0.25", mark: "."))
            #expect(comma.draft.typed == MacroFoodTyped(name: "", brand: "", kcal: "1250", protein: "9", carbs: "112,5", fat: "0,25", mark: ","))

            func saved(_ draft: MacroLabelDraft, kcal: String) throws -> Double? {
                var draft = draft
                (draft.id, draft.typed.name, draft.typed.kcal) = (UUID().uuidString, "Tray", kcal)
                let id = try HandLabel.save(app, draft).food
                return try HandLabel.foods(app).first { $0.id == id }?.nutrients.kcal
            }
            #expect(try saved(point.draft, kcal: "1,000") == 1000 && saved(point.draft, kcal: "1.000") == 1)
            #expect(try saved(comma.draft, kcal: "1.000") == 1000 && saved(comma.draft, kcal: "1,000") == 1)

            var typed = point.draft
            (typed.typed.kcal, typed.typed.protein, typed.typed.name) = ("1,000", "9 or so", "1,5 a day")
            let anew = try HandLabel.check(app, typed, mark: ",")
            #expect(anew.draft.typed.kcal == "1000" && anew.draft.typed.carbs == "112,5" && anew.draft.typed.mark == ",")
            #expect(anew.draft.typed.protein == "9 or so" && anew.draft.typed.name == "1,5 a day" && anew.refused == ["protein"])
            #expect(try HandLabel.check(app, typed).draft == typed, "with the same mark it's as it was typed")
            #expect(throws: MacroCoreError.self) { try HandLabel.check(app, typed, mark: "") }
        }

        /// What isn't a number holds Save, and it's said which it is; an empty one is none of it.
        @Test func whatIsntANumberIsSaidByField() throws {
            let app = try app()
            var draft = try HandLabel.review(app, "Nutrition Facts", "Calories 120", "Total Fat 5g", "Protein 9g", "Total Carb. 12g").draft
            draft.typed.name = "Beans"
            #expect(try HandLabel.check(app, draft).canSave)
            (draft.typed.fat, draft.typed.kcal, draft.typed.protein) = ("a bit", "12.3.4", "")
            let review = try HandLabel.check(app, draft)
            #expect(review.refused == ["kcal", "fat"] && !review.canSave && review.draft == draft)
            let saved = try HandLabel.save(app, draft)
            #expect(saved.receipt.kind == "notSaved" && saved.food == nil && saved.refused == ["kcal", "fat"])
            #expect(try HandLabel.foods(app).isEmpty)
            (draft.typed.fat, draft.typed.kcal) = ("1½", "99999999")
            #expect(try HandLabel.check(app, draft).refused == ["kcal"], "more than anybody eats")
            draft.typed.kcal = "130"
            let food = try #require(try HandLabel.save(app, draft).food)
            let kept = try #require(try HandLabel.foods(app).first { $0.id == food })
            #expect(kept.nutrients == Nutrients(kcal: 130, protein: 0, carbs: 12, fat: 1.5) && kept.source == .label)
        }

        /// The store that takes nothing loses nothing: the same tap again makes the food.
        @Test func aFailedSaveKeepsTheReview() throws {
            let app = try app()
            var draft = try HandLabel.review(app, "Nutrition Facts", "Calories 120", "Total Fat 5g", "Protein 9g", "Sodium 40mg").draft
            draft.typed.name = "Beans"
            let action = UUID().uuidString
            HandLog.failNextSave(app)
            #expect(throws: MacroCoreError.self) { try HandLabel.save(app, draft, action: action) }
            #expect(try HandLabel.foods(app).isEmpty && HandLabel.check(app, draft).canSave)
            let saved = try HandLabel.save(app, draft, action: action)
            #expect(saved.receipt.kind == "saved" && !saved.receipt.repeated)
            // Its answer lost, and sent again: that answer.
            let again = try HandLabel.save(app, draft, action: action)
            #expect(again.receipt.repeated && again.food == saved.food && again.receipt.kind == "saved")
            #expect(try HandLabel.foods(app).count == 1)
            // One the store passes over, as it does a number that isn't one, is said by its name.
            var infinite = draft
            infinite.id = UUID().uuidString
            infinite.reading.amounts["iron"] = .greatestFiniteMagnitude
            infinite.reading.servingGrams = 0.001
            let refused = try HandLabel.save(app, infinite)
            #expect(refused.receipt.kind == "notSaved" && refused.receipt.name == "Beans" && refused.food == nil && refused.refused.isEmpty)
            #expect(refused.receipt.canRetry == false, "it would be passed over again")
        }

        /// It's what they have before them, so it's kept also when the food, or all there was, has gone meanwhile.
        @Test func whatWasDeletedMeanwhileIsKeptAgain() throws {
            let app = try app()
            var draft = try HandLabel.review(app, "Nutrition Facts", "Calories 120", "Total Fat 5g", "Protein 9g", "Sodium 40mg").draft
            draft.typed.name = "Beans"
            let id = try HandLabel.save(app, draft).food
            let record = try #require(UUID(uuidString: draft.id))
            try app.delete(CustomFoodRecord.self, ids: [record], HandLog.moment())
            #expect(try HandLabel.foods(app).isEmpty)
            #expect(try HandLabel.save(app, draft).food == id && HandLabel.foods(app).count == 1)
            _ = try HandData.erase(app)
            #expect(try HandLabel.save(app, draft).food == id && HandLabel.foods(app).count == 1)
        }

        /// A bottle's label opens the editor, filled in, with its smallest amounts as printed, and the stack has it as it was read.
        @Test func aBottleOpensInTheEditor() throws {
            let app = try app()
            let rows = ["Supplement Facts", "Serving Size 2 Capsules", "Vitamin B12 0.0024 mg", "Zinc 11 mg", "Calories 5"]
            let editor = try #require(try HandLabel.read(app, DrawnPackage(rows, kind: "supplement"), barcode: Hand.unknown, mark: ",").supplement)
            #expect(editor.source == "label" && editor.draft.isNew && editor.draft.origin?.id == "custom:" + editor.draft.id)
            #expect(editor.draft.lines.map(\.amount) == ["0,0024", "11", "5"] && editor.draft.serving == "2" && editor.draft.unit == "capsule")
            #expect(editor.draft.doses.map(\.count) == [2], "as many as a serving, in the morning")
            var draft = editor.draft
            draft.name = "B12 and zinc"
            // Typed over in between, and still the label's.
            let typed = try HandStack.read(app, draft)
            #expect(typed.source == "label" && typed.canSave && typed.draft.origin == draft.origin)
            #expect(try HandStack.save(app, typed.draft).kind == "saved")
            let bottle = try #require(UUID(uuidString: draft.id))
            let stored = try #require(try app.get(Supplement.self, id: bottle))
            #expect(stored.facts.barcode == "0" + Hand.unknown && stored.facts.source == .label && stored.facts.id == draft.origin?.id)
            #expect(stored.facts.ingredients.map(\.amount) == [0.0024, 11, 5])
            #expect(try HandScan(app: app, kind: "supplement").hold([], [Hand.unknown]).found?.supplement?.stack == draft.id)
            // From the stack it's known without its origin, and what's typed can't give it another.
            var open = try HandStack.open(app, stored).draft
            #expect(try open.origin == nil && HandStack.read(app, open).source == "label")
            open.origin = MacroLabelOrigin(id: "dsld:1", source: "dsld")
            open.name = "B12"
            try HandStack.save(app, open)
            #expect(try app.get(Supplement.self, id: stored.id)?.facts.source == .label)

            // One of the list's, not in the stack yet, stays that label.
            var listed = draft
            (listed.id, listed.origin) = (UUID().uuidString, MacroLabelOrigin(id: "dsld:4", source: "dsld"))
            try HandStack.save(app, listed)
            let id = try #require(UUID(uuidString: listed.id))
            let facts = try #require(try app.get(Supplement.self, id: id)).facts
            #expect(facts.id == "dsld:4" && facts.source == .dsld && facts.barcode == nil)

            var wrong = draft
            wrong.id = UUID().uuidString
            wrong.origin?.source = "a friend"
            #expect(throws: MacroCoreError.self) { try HandStack.read(app, wrong) }
            #expect(try HandStack.open(app).draft.origin == nil, "one that's typed in has none")
        }

        @Test func whatIsntAReviewIsRefused() throws {
            let app = try app()
            let draft = try HandLabel.review(app, "Nutrition Facts", "Calories 120", "Total Fat 5g", "Protein 9g", "Sodium 40mg").draft
            func refused(_ change: (inout MacroLabelDraft) -> Void) -> Bool {
                var draft = draft
                change(&draft)
                do { _ = try HandLabel.check(app, draft, mark: ".") } catch MacroCoreError.invalidRequest { return true } catch { return false }
                return false
            }
            #expect(!refused { $0.typed.name = "Beans" })
            #expect(refused { $0.id = "mine" } && refused { $0.typed.mark = "" } && refused { $0.reading.warnings = ["odd"] })
            #expect(throws: MacroCoreError.self) { try HandLabel.save(app, draft, action: "again") }
        }
    }
}
