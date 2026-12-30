import BridgeSupport
import FoodLogging
import Foundation
import NutritionEngine
import SystemCore
import Testing

@testable import FoodDatabase
@testable import MacroCore

extension MacroCoreSuites {
    /// A package filmed, a picture at a time over the bridge. When a value counts is FoodDatabase's (`PackageScan`), and tested there.
    @Suite("Macro's scan")
    struct MacroScanTests {
        typealias Hand = HandCatalogs

        private func scan(_ kind: String = "food") throws -> HandScan {
            HandScan(app: try HandLog.app(catalog: HandLog.usda), kind: kind)
        }

        /// The demo of the iPhone's scanner: the front three times, with the barcode, and down the panel, which is taller than a picture.
        @Test func aLabelFillsInFrameByFrame() throws {
            let scan = try scan()
            let front = try DrawnPackage.named("oat front").lines()
            var screen = try scan.see(front)
            #expect(screen.scan == scan.id && screen.hint == MacroScanHint(kind: "point", values: []) && screen.name == nil)
            #expect(!screen.panelSeen && !screen.isReading && !screen.canReview && screen.sure == 0 && screen.serving == nil)
            #expect(screen.core.map(\.key) == ["kcal", "fat", "carbs", "protein"] && screen.core.allSatisfy { $0.amount == nil && !$0.sure })
            #expect(screen.others.isEmpty && screen.more == 0 && screen.newBarcode == nil && screen.missing.isEmpty && screen.found == nil)
            screen = try scan.see(front, [Hand.unknown])
            #expect(screen.name == "Oat Crunch" && screen.newBarcode == nil, "once isn't enough for a code")
            screen = try scan.see(front, [Hand.unknown])
            #expect(screen.newBarcode == Hand.unknown && screen.hint.kind == "newBarcode" && screen.isReading && !screen.canReview)

            var (sure, hints) = (0, [String]())
            for picture in try DrawnPackage.named("oat panel").pan() {
                screen = try scan.see(picture)
                #expect(screen.panelSeen && screen.isReading && screen.canReview && screen.sure >= sure)
                #expect(screen.core.filter(\.sure).count + screen.others.filter(\.sure).count <= screen.sure)
                sure = screen.sure
                if hints.last != screen.hint.kind { hints.append(screen.hint.kind) }
            }
            #expect(hints == ["stillReading", "readyExcept", "ready"], "\(hints)")
            #expect(screen.ready && screen.sure == 11 && screen.name == "Oat Crunch" && screen.newBarcode == Hand.unknown)
            #expect(screen.serving == MacroReadServing(label: "2/3 cup", amount: MacroQuantity(value: 55, unit: "g")))
            func value(_ key: String, _ amount: Double, _ unit: String) -> MacroReadValue {
                MacroReadValue(key: key, amount: MacroQuantity(value: amount, unit: unit), sure: true)
            }
            #expect(screen.core == [value("kcal", 230, "kcal"), value("fat", 8, "g"), value("carbs", 37, "g"), value("protein", 3, "g")])
            #expect(
                screen.others == [value("saturatedFat", 1, "g"), value("sodium", 160, "mg"), value("fiber", 4, "g"), value("sugar", 12, "g")])
            #expect(screen.more == 3, "vitamin D, calcium and iron")
            #expect(screen.supplementLines.isEmpty && screen.linesAbove == 0 && screen.found == nil)
        }

        /// Every drawn label, held level and a little off, its words cut where the columns are, comes to what it says.
        @Test(arguments: DrawnPackage.all, [0.0, -4, 7]) func eachDrawnLabelComesToWhatItSays(package: DrawnPackage, tilt: Double) throws {
            let scan = try scan(package.kind)
            var frame = scan.frame(package.lines(tilt: tilt))
            (frame.width, frame.height) = (Int(package.width), Int(package.height))
            try scan.see(frame)
            let screen = try scan.see(frame)
            #expect(screen.panelSeen == package.reads.panel && screen.name == package.reads.name)
            let opened = try scan.review()
            guard package.reads.panel else {
                #expect(screen.sure == 0 && !screen.canReview && opened == MacroLabelOpened())
                return
            }
            if package.kind == "supplement" {
                let editor = try #require(opened.supplement)
                let lines = try #require(package.reads.lines)
                #expect(editor.draft.lines.map { DrawnPackage.Line(name: $0.name, amount: Double($0.amount) ?? -1, unit: $0.unit) } == lines)
                #expect(Double(editor.draft.serving) == package.reads.servingCount && editor.draft.unit == package.reads.unit)
                #expect(screen.sure == lines.count && screen.linesAbove == lines.count - 6 && screen.core.isEmpty && screen.serving == nil)
                #expect(
                    screen.supplementLines.map { DrawnPackage.Line(name: $0.name, amount: $0.amount.value, unit: $0.amount.unit) } == lines.suffix(6))
                #expect(screen.supplementLines.allSatisfy(\.sure) && opened.review == nil)
                return
            }
            let amounts = try #require(package.reads.amounts)
            let reading = try #require(opened.review).draft.reading
            let estimated = package.reads.unread?.contains("kcal") == true
            #expect(screen.sure == amounts.count && reading.estimatedCalories == estimated && reading.warnings.isEmpty)
            // Of what's kept of a label, the four that a food always has are 0 where it didn't say.
            #expect(reading.amounts.filter { !reading.missing.contains($0.key) && (!estimated || $0.key != "kcal") } == amounts)
            #expect(reading.servingLabel == package.reads.serving && reading.servingGrams == package.reads.grams)
            #expect(reading.servingMilliliters == package.reads.milliliters && opened.supplement == nil)
        }

        /// The one thing to do next, in each case there is.
        @Test func theHintsAreTheScans() throws {
            let food = try scan()
            for _ in 1...12 { #expect(try food.see().hint == MacroScanHint(kind: "point", values: [])) }
            #expect(try food.see().hint.kind == "closer")
            #expect(try food.hold([], [Hand.unknown]).hint.kind == "newBarcode")
            #expect(try food.hold("Calories 120", "Total Fat 5g").hint == MacroScanHint(kind: "stillReading", values: ["carbs", "protein"]))
            #expect(
                try food.hold("Total Carb. 12g", "Protein 9g", "Sodium 110mg").hint
                    == MacroScanHint(kind: "readyExcept", values: ["saturatedFat", "fiber", "sugar"]))
            #expect(try food.hold("Saturated Fat 1g", "Dietary Fiber 2g", "Total Sugars 3g").hint == MacroScanHint(kind: "ready", values: []))
            var bottle = food
            (bottle.id, bottle.kind) = (UUID().uuidString, "supplement")
            #expect(try bottle.see(DrawnPackage(["Supplement Facts", "Zinc 11 mg"]).lines()).hint.kind == "downThePanel")
            #expect(try bottle.hold("Supplement Facts", "Zinc 11 mg", "Copper 2 mg").hint == MacroScanHint(kind: "readyForMoreLines", values: []))
        }

        /// Swift holds the latest, and nothing of one goes into the next.
        @Test func aSecondScanStartsAnew() throws {
            let first = try scan()
            try first.hold(try DrawnPackage.named("oat front").lines(), [Hand.unknown])
            try first.hold(try DrawnPackage.named("oat panel").lines())
            var second = first
            second.id = UUID().uuidString
            let screen = try second.see([], [Hand.unknown])
            #expect(screen.scan == second.id && screen.name == nil && screen.newBarcode == nil && screen.sure == 0 && !screen.panelSeen)
            #expect(try first.review() == MacroLabelOpened(), "the first isn't held any more")
            #expect(try second.review() == MacroLabelOpened(), "and there's nothing in the second yet")
            #expect(try first.see().sure == 0, "a picture of it after that begins it again")
        }

        /// A code two pictures agree on ends the scan with what it is.
        @Test func aKnownPackageEndsIt() throws {
            let folder = try Hand.folder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let app = try Hand.app(in: folder)
            let food = HandScan(app: app)
            #expect(try food.see([], [Hand.oatBar]).found == nil)
            // Seen past a code that nothing knows, too.
            let found = try food.see([], [Hand.unknown, Hand.oatBar])
            #expect(found.found == (try Hand.ask(app, Hand.oatBar)) && found.found?.food?.id == Hand.id(Hand.oatBar))
            #expect(!found.isReading && found.newBarcode == nil)
            #expect(try food.hold([], [Hand.shot]) == found, "the first one it was")
            #expect(try food.review() == MacroLabelOpened(), "there's no label to look at")
            let turned = HandScan(app: app)
            try turned.hold(try DrawnPackage.named("oat panel").lines())
            #expect(try turned.hold([], [Hand.oatBar]).found?.food?.id == Hand.id(Hand.oatBar), "its label first, and then its barcode")
            #expect(try turned.review() == MacroLabelOpened(), "it's known, whatever was read")
            let bottle = HandScan(app: app, kind: "supplement")
            #expect(try bottle.hold([], [Hand.shot]).found?.supplement?.label == "dsld:1")
            #expect(try HandScan(app: app, kind: "supplement").hold([], [Hand.oatBar]).found == nil, "a food is no answer for a bottle")
        }

        /// Of an 8-digit code, the scanner says whose it is: the same digits are a tin's by one way of writing them, and a chewing gum's by the
        /// other.
        @Test func aShortCodeIsWhatTheScannerSays() throws {
            let folder = try Hand.folder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let code = "01234565"
            let foods: [HandCatalogs.Packaged] = [
                .init(code: "012345000065", name: "By UPC-E"), .init(code: code, name: "By EAN-8"),
            ]
            let app = try HandLog.app(catalog: HandLog.usda)
            _ = try Hand.open(app, foods: Hand.write(foods, in: folder), labels: Hand.write(Hand.labels, in: folder))
            func name(_ symbology: MacroSymbology) throws -> String? {
                let id = try HandScan(app: app).hold([], [code], symbology).found?.food?.id
                return id.flatMap { app.catalog.food(id: $0)?.name }
            }
            #expect(try name(.ean8) == "By EAN-8" && name(.upcE) == "By UPC-E")
        }

        /// A code that nothing here knew is asked about again while a list that may know it isn't here, and one that's new isn't.
        @Test func aCodeIsAskedAgainWhenItsListIsHere() throws {
            let folder = try Hand.folder()
            defer { try? FileManager.default.removeItem(at: folder) }
            let scan = try scan()
            var screen = try scan.hold([], [Hand.oatBar])
            #expect(screen.newBarcode == Hand.oatBar && screen.missing == ["foods", "supplements"] && screen.found == nil)
            #expect(try scan.hold([], [Hand.unknown]).missing == ["foods", "supplements"])
            screen = try scan.hold([], [Hand.oatBar])
            _ = try Hand.open(scan.app, foods: Hand.write(in: folder), labels: Hand.write(Hand.labels, in: folder))
            #expect(try scan.see([], [Hand.unknown + "0"]).found == nil, "another code isn't it")
            screen = try scan.see([], [Hand.oatBar])
            #expect(screen.found?.food?.id == Hand.id(Hand.oatBar))

            let new = HandScan(app: scan.app)
            #expect(try new.hold([], [Hand.unknown]).missing.isEmpty)
            // Nothing says so but the count of what the list was asked: it can't be read any more, and it isn't.
            _ = try Hand.open(
                scan.app, foods: Hand.write(in: folder, as: "broken.db", then: "ALTER TABLE foods RENAME COLUMN popularity TO gone;"),
                labels: Hand.write(Hand.labels, in: folder, as: "labels.db"))
            #expect(try new.hold([], [Hand.unknown]).missing.isEmpty && scan.app.catalog.failures == 0)
        }

        /// The person looks at what was read for as long as they like, and asks for it as often.
        @Test func aReviewIsTheSameEachTime() throws {
            let scan = try scan()
            #expect(try scan.review() == MacroLabelOpened(), "nothing has begun")
            try scan.hold(try DrawnPackage.named("oat front").lines(), [Hand.unknown])
            #expect(try scan.review() == MacroLabelOpened(), "a front is no label")
            #expect(try scan.see().hint.kind == "newBarcode", "and the scan goes on")
            try scan.hold(try DrawnPackage.named("oat panel").lines())
            let review = try #require(try scan.review().review)
            #expect(review.draft.id != scan.id && review.draft.barcode == Hand.unknown && review.canSave)
            #expect(
                review.draft.typed == MacroFoodTyped(name: "Oat Crunch", brand: "", kcal: "230", protein: "3", carbs: "37", fat: "8", mark: "."))
            #expect(review.per == MacroReadServing(label: "2/3 cup") && review.notes == [MacroLabelNote(kind: "check", values: [])])
            // Pictures that were on their way.
            try scan.hold("Calories 999", "Total Fat 9g")
            #expect(try scan.review().review == review)
            #expect(try HandScan(app: scan.app).review() == MacroLabelOpened(), "another scan has read nothing")
        }

        @Test func aWordWithoutAPlaceIsLeftOut() throws {
            let scan = try scan()
            var frame = scan.frame(DrawnPackage(["Nutrition Facts", "Calories 120", "Total Fat 5g", "Protein 9g"]).lines())
            frame.lines[1].words[1].corners.removeLast()
            frame.lines[2].words[2].text = " "
            frame.lines.append(MacroReadLine(words: []))
            try scan.see(frame)
            var screen = try scan.see(frame)
            #expect(screen.core.map { $0.amount?.value } == [nil, nil, nil, 9] && screen.sure == 1)
            // A picture without a size says nothing of where its words are, and it was a picture all the same.
            (frame.width, frame.scan) = (0, UUID().uuidString)
            for _ in 1...12 { try scan.see(frame) }
            screen = try scan.see(frame)
            #expect(!screen.panelSeen && screen.hint.kind == "closer")
        }

        /// It's in memory alone, with the records it asks: an erase takes it, and so does a restore, and room made for others doesn't.
        @Test func whatsReadGoesWithTheRecords() throws {
            let scan = try scan()
            let panel = try DrawnPackage.named("oat panel").lines()
            #expect(try scan.hold(panel).sure == 11)
            scan.app.releaseMemory()
            #expect(try scan.see().sure == 11)
            scan.app.letGo(of: .scan, after: .restore)
            #expect(scan.app.scan == nil)
            #expect(try scan.hold(panel).sure == 11)
            _ = try HandData.erase(scan.app)
            #expect(scan.app.scan == nil)
            #expect(try scan.see().sure == 0)
        }

        @Test func whatIsntAScanIsRefused() throws {
            let scan = try scan()
            try scan.see()
            func refused(_ change: (inout MacroScanFrame) -> Void) -> Bool {
                var frame = scan.frame([], [Hand.oatBar])
                change(&frame)
                do { try scan.see(frame) } catch MacroCoreError.invalidRequest { return true } catch { return false }
                return false
            }
            #expect(refused { $0.scan = "mine" } && refused { $0.kind = "pet" } && refused { $0.kind = "supplement" })
            #expect(refused { $0.codes[0].symbology = "qr" } && !refused { $0.codes[0].symbology = "other" })
            #expect(throws: MacroCoreError.self) { try scan.review(mark: "") }
        }

        /// What can't be asked just now is said to have failed, and what was read before it counts.
        @Test func aFailedReadKeepsWhatWasRead() throws {
            let scan = try scan()
            let panel = try DrawnPackage.named("oat panel").lines()
            try scan.see(panel, [Hand.unknown])
            scan.app.stale = true
            scan.app.beforeRead = { .storage("locked") }
            #expect(throws: MacroCoreError.self) { try scan.see(panel, [Hand.unknown]) }
            scan.app.beforeRead = nil
            let screen = try scan.see(panel, [Hand.unknown])
            #expect(screen.sure == 11 && screen.newBarcode == Hand.unknown)
        }
    }
}
