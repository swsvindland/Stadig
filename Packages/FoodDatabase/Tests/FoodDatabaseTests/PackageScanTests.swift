import Foundation
import SystemCore
import Testing

@testable import FoodDatabase

/// A package read as it's filmed: what counts of each frame, what the scan says next, and what it comes to.
struct PackageScanTests {
    private let nothing = LabelText([])

    private func frame(_ amounts: [String: Double] = [:], panel: Bool = true) -> PackageScan.Parsed {
        .food(LabelFrame(amounts: amounts, isPanel: panel))
    }

    private func bottle(_ lines: [(String, Double)], count: Double = 1, unit: String = "serving") -> PackageScan.Parsed {
        .supplement(
            SupplementFacts(
                id: "custom:read", name: "", servingCount: count, unit: unit,
                ingredients: lines.map { SupplementIngredient(name: $0.0, amount: $0.1, unit: "mg") }, source: .label))
    }

    private func front(_ largest: String, _ others: [String] = ["Whole grain oats", "Baked in small batches", "Made with honey"]) -> LabelText {
        LabelText(
            others.enumerated().map { TextBox(text: $1, x: 0.05, y: 0.1 * Double($0), width: 0.4, height: 0.02) }
                + [TextBox(text: largest, x: 0.05, y: 0.7, width: 0.9, height: 0.1)])
    }

    // MARK: What to do next

    @Test func theHintForEachMoment() {
        var scan = PackageScan(kind: .food)
        #expect(scan.hint == .point)
        for _ in 0..<12 { scan.add(nothing, parsed: frame(panel: false)) }
        #expect(scan.hint == .point)
        scan.add(nothing, parsed: frame(panel: false))
        #expect(scan.hint == .closer)
        scan.isUnknown("036000291452")
        #expect(scan.hint == .newBarcode)
        scan.add(nothing, parsed: frame(["fat": 8]))
        #expect(scan.hint == .stillReading(["kcal", "fat", "carbs", "protein"]), "read once isn't sure yet")
        scan.add(nothing, parsed: frame(["fat": 8, "protein": 3]))
        #expect(scan.hint == .stillReading(["kcal", "carbs", "protein"]))
        for _ in 0..<2 { scan.add(nothing, parsed: frame(["kcal": 230, "carbs": 37])) }
        #expect(scan.hint == .readyExcept(["saturatedFat", "sodium", "fiber", "sugar"]) && scan.ready)
        for _ in 0..<2 { scan.add(nothing, parsed: frame(["saturatedFat": 1, "sodium": 160, "fiber": 4])) }
        #expect(scan.hint == .readyExcept(["sugar"]))
        for _ in 0..<2 { scan.add(nothing, parsed: frame(["sugar": 12])) }
        #expect(scan.hint == .ready)
    }

    @Test func theHintForEachMomentOfABottle() {
        var scan = PackageScan(kind: .supplement)
        #expect(scan.hint == .point)
        for _ in 0..<13 { scan.add(nothing, parsed: .supplement(nil)) }
        #expect(scan.hint == .closer)
        scan.isUnknown("036000291452")
        #expect(scan.hint == .newBarcode)
        scan.add(nothing, parsed: bottle([("Zinc", 11)]))
        #expect(scan.hint == .downThePanel)
        scan.add(nothing, parsed: bottle([("Zinc", 11), ("Vitamin C", 90)]))
        scan.add(nothing, parsed: bottle([("Vitamin C", 90)]))
        #expect(scan.hint == .readyForMoreLines && scan.ready && scan.lockedCount == 2)
    }

    /// The label's card is up from the first sight of a panel or a new barcode.
    @Test func whenThereIsALabelToShow() {
        var scan = PackageScan(kind: .food)
        scan.add(nothing, parsed: frame(panel: false))
        #expect(!scan.isReading && !scan.canReview)
        var known = scan
        known.isUnknown("036000291452")
        #expect(known.isReading && !known.canReview, "a new barcode alone has nothing to review")
        scan.add(nothing, parsed: frame(["fat": 8]))
        #expect(scan.isReading && scan.canReview)
        scan.paused = true
        #expect(!scan.isReading)
        scan.paused = false
        scan.end()
        #expect(!scan.isReading)
        var bottles = PackageScan(kind: .supplement)
        #expect(!bottles.canReview)
        bottles.add(nothing, parsed: bottle([("Zinc", 11)]))
        #expect(bottles.isReading && bottles.canReview)
    }

    // MARK: The front

    @Test func aFrontNamesTheFoodAfterTwoFrames() {
        var scan = PackageScan(kind: .food)
        func see(_ name: String) { scan.add(front(name), parsed: frame(panel: false)) }
        see("Oat Crunch")
        #expect(scan.name == nil)
        see("Honey Oats")
        see("Honey Oats")
        #expect(scan.name == "Honey Oats")
        see("Oat Crunch")
        #expect(scan.name == "Honey Oats", "as often as each other: the first by the alphabet")
        see("Oat Crunch")
        #expect(scan.name == "Oat Crunch")
        scan.checked(name: "Crunchy Oats", brand: "Made Up", values: [:], servingGrams: nil, servingLabel: nil)
        #expect(scan.name == "Crunchy Oats")
        scan.checked(name: nil, brand: nil, values: [:], servingGrams: nil, servingLabel: nil)
        #expect(scan.name == "Oat Crunch", "the last check is the one that counts")
    }

    @Test func theLinesAreKeptOnceAndNotForEver() {
        var scan = PackageScan(kind: .food)
        func see(_ lines: [String], panel: Bool) {
            for line in lines { scan.add(LabelText([TextBox(text: line, x: 0.1, y: 0.1, width: 0.5, height: 0.03)]), parsed: frame(panel: panel)) }
        }
        see(["Oat Crunch", "OAT CRUNCH", "Honey almond"], panel: false)
        see(["Total Fat 8g", "total fat 8g", "Honey almond"], panel: true)
        #expect(scan.panelLines == ["Total Fat 8g"] && scan.otherLines == ["Oat Crunch", "Honey almond"])
        see((0..<220).map { "Panel \($0)" }, panel: true)
        see((0..<80).map { "Front \($0)" }, panel: false)
        #expect(scan.panelLines.count == 200 && scan.panelLines.last == "Panel 198")
        #expect(scan.otherLines.count == 60 && scan.otherLines.last == "Front 57")
    }

    // MARK: Barcodes

    @Test func aPausedScanLooksNothingUp() {
        var scan = PackageScan(kind: .food)
        scan.paused = true
        #expect(scan.sees("036000291452") == nil)
        scan.add(front("Oat Crunch"), parsed: frame(["fat": 8]))
        #expect(scan.frames == 0 && !scan.panelSeen && scan.panelLines.isEmpty)
        scan.paused = false
        #expect(scan.sees("036000291452") == "036000291452")
    }

    @Test func aCodeKnownToBeNewIsntAskedAboutAgain() {
        var scan = PackageScan(kind: .food)
        #expect(scan.sees("0 36000 29145 2") == "036000291452", "as printed, with its spaces")
        #expect(scan.sees("036000291452") == "036000291452", "until there's an answer")
        scan.isUnknown("036000291452")
        #expect(scan.newBarcode == "036000291452" && scan.sees("036000291452") == nil)
        #expect(scan.sees("012345678905") == "012345678905")
        for wrong in ["036000291453", "12345", "", "carrots"] { #expect(scan.sees(wrong) == nil, "\(wrong)") }
    }

    /// Where two frames must agree, a code read once is nothing yet.
    @Test func oneFramesCodeIsntEnough() {
        var scan = PackageScan(kind: .food, agreeing: 2)
        func next() { scan.add(nothing, parsed: frame(panel: false)) }
        next()
        #expect(scan.sees("036000291452") == nil)
        #expect(scan.sees("036000291452") == nil, "the same frame again is still one")
        next()
        #expect(scan.sees("012345678905") == nil, "another code in between")
        next()
        #expect(scan.sees("036000291452") == nil)
        next()
        next()
        #expect(scan.sees("036000291452") == "036000291452", "a frame without a code changes nothing")
        next()
        #expect(scan.sees("036000291452") == "036000291452")
        // A misread that can't be a barcode isn't another code.
        var steady = PackageScan(kind: .food, agreeing: 2)
        #expect(steady.sees("036000291452") == nil)
        steady.add(nothing, parsed: frame(panel: false))
        #expect(steady.sees("036000291453") == nil)
        steady.add(nothing, parsed: frame(panel: false))
        #expect(steady.sees("036000291452") == "036000291452")
    }

    @Test func twoCodesInOneFrame() {
        var scan = PackageScan(kind: .food, agreeing: 2)
        #expect(scan.sees("036000291452") == nil && scan.sees("012345678905") == nil, "one frame's codes don't agree with each other")
        scan.add(nothing, parsed: frame(panel: false))
        #expect(scan.sees("036000291452") == "036000291452" && scan.sees("012345678905") == "012345678905")
    }

    @Test func afterTheEndNothingCounts() {
        var scan = PackageScan(kind: .food)
        scan.add(nothing, parsed: frame(["fat": 8]))
        scan.end()
        #expect(scan.finished && scan.sees("036000291452") == nil)
        scan.isUnknown("036000291452")
        scan.add(front("Oat Crunch"), parsed: frame(["fat": 8, "kcal": 230]))
        #expect(scan.newBarcode == nil && scan.frames == 1 && scan.label.value("fat") == .reading(8) && scan.otherLines.isEmpty)
    }

    /// A label's photo keeps the package's barcode for its food, so the next scan finds it.
    @Test func aLabelShotKeepsTheBarcode() {
        #expect(PackageScan.labelBarcode(missing: "036000291452", seen: nil) == "036000291452", "from the unknown barcode's page")
        #expect(PackageScan.labelBarcode(missing: nil, seen: "012345678905") == "012345678905", "after the camera saw one")
        #expect(PackageScan.labelBarcode(missing: "036000291452", seen: "012345678905") == "036000291452", "the page's is the one asked about")
        #expect(PackageScan.labelBarcode(missing: nil, seen: nil) == nil, "a label with no barcode in sight")
    }

    // MARK: The end

    @Test func whatReviewIsHanded() throws {
        var scan = PackageScan(kind: .food)
        for _ in 0..<2 { scan.add(front("Oat Crunch"), parsed: frame(panel: false)) }
        #expect(scan.scannedLabel.reading == nil && scan.scannedLabel.suggestedName == "Oat Crunch", "no panel yet")
        let line = LabelText([TextBox(text: "Total Fat 8g", x: 0.1, y: 0.1, width: 0.5, height: 0.03)])
        scan.add(line, parsed: frame(["fat": 8]))
        scan.add(nothing, parsed: frame(["fat": 8, "carbs": 37, "protein": 3]))
        let label = scan.scannedLabel
        #expect(label.reading?.nutrients.fat == 8 && label.reading?.estimatedCalories == true)
        #expect(label.suggestedName == "Oat Crunch" && label.brand == nil)
        #expect(label.lines == ["Total Fat 8g", "Whole grain oats", "Baked in small batches", "Made with honey", "Oat Crunch"], "the panel's first")
        scan.checked(name: "Crunchy Oats", brand: "Made Up", values: ["kcal": 230], servingGrams: 55, servingLabel: "2/3 cup")
        let checked = scan.scannedLabel
        #expect(checked.suggestedName == "Crunchy Oats" && checked.brand == "Made Up" && scan.isChecked)
        #expect(checked.reading?.nutrients.kcal == 230 && checked.reading?.servingGrams == 55 && checked.reading?.servingLabel == "2/3 cup")
    }

    @Test func whatABottlesReviewIsHanded() throws {
        var scan = PackageScan(kind: .supplement)
        #expect(scan.supplement(id: "custom:mine") == nil)
        for _ in 0..<2 { scan.add(front("Zinc Plus"), parsed: .supplement(nil)) }
        scan.add(nothing, parsed: bottle([("Zinc", 11)], count: 2, unit: "tablet"))
        var facts = try #require(scan.supplement(id: "custom:mine"))
        #expect(facts.id == "custom:mine" && facts.name == "Zinc Plus" && facts.brand == nil && facts.barcode == nil && facts.source == .label)
        #expect(facts.servingCount == 2 && facts.unit == "tablet" && facts.ingredients.map(\.amount) == [11])
        // Kept as the 14 digits the next scan looks for.
        scan.isUnknown("036000291452")
        let read = SupplementFacts(
            id: "custom:model", name: "Zinc", ingredients: [SupplementIngredient(name: "Copper", amount: 1, unit: "mg")], source: .label)
        scan.checked(name: "Zinc and Copper", brand: "Made Up", facts: read)
        facts = try #require(scan.supplement(id: "custom:mine"))
        #expect(facts.barcode == "00036000291452" && facts.name == "Zinc and Copper" && facts.brand == "Made Up" && scan.isChecked)
        #expect(facts.ingredients.map(\.name) == ["Zinc", "Copper"])
    }

    /// A bottle is read row by row: its calories have no unit, so a 20 on its own says nothing.
    @Test func aBottlesRowIsOneLine() throws {
        let text = LabelText([
            TextBox(text: "Supplement Facts", x: 0.05, y: 0.1, width: 0.8, height: 0.05),
            TextBox(text: "Calories", x: 0.05, y: 0.2, width: 0.2, height: 0.03),
            TextBox(text: "20", x: 0.75, y: 0.2, width: 0.05, height: 0.03),
            TextBox(text: "Vitamin C", x: 0.05, y: 0.3, width: 0.2, height: 0.03),
            TextBox(text: "90 mg", x: 0.7, y: 0.3, width: 0.1, height: 0.03),
        ])
        guard case .supplement(let facts?) = PackageScan.parse(text, as: .supplement) else {
            Issue.record("not read as a bottle")
            return
        }
        #expect(facts.ingredients.map(\.name) == ["Calories", "Vitamin C"] && facts.ingredients.map(\.amount) == [20, 90])
    }

    // MARK: Whole labels

    /// Every drawn label, held level and a little off, comes to what it says: on camera after two frames, and from one photo.
    @Test(arguments: try DrawnLabel.all(), [0.0, -4, 7]) func eachDrawnLabelComesToWhatItSays(label: DrawnLabel, tilt: Double) throws {
        let kind = try #require(PackageScan.Kind(rawValue: label.kind))
        let text = label.text(tilt: tilt)
        var scan = PackageScan(kind: kind)
        for _ in 0..<2 { scan.add(text, parsed: PackageScan.parse(text, as: kind)) }
        #expect(scan.panelSeen == label.reads.panel && scan.name == label.reads.name)
        guard label.reads.panel else {
            #expect(scan.lockedCount == 0 && !scan.canReview)
            return
        }
        switch kind {
        case .food:
            let amounts = try #require(label.reads.amounts)
            let estimated = label.reads.unread?.contains("kcal") == true
            #expect(Dictionary(uniqueKeysWithValues: scan.label.keys.map { ($0, scan.label.value($0)) }) == amounts.mapValues(LiveValue.locked))
            let reading = try #require(scan.scannedLabel.reading)
            #expect(reading.servingLabel == label.reads.serving && reading.warnings.isEmpty && reading.estimatedCalories == estimated)
            #expect(reading.servingGrams == label.reads.grams && reading.servingMilliliters == label.reads.milliliters)
            let photo = try #require(text.nutrition)
            #expect(estimated ? photo.estimatedCalories : photo.nutrients.kcal == amounts["kcal"])
            #expect(photo.nutrients.protein == amounts["protein"] && photo.servingGrams == label.reads.grams)
        case .supplement:
            let facts = try #require(scan.supplement(id: "custom:mine"))
            #expect(facts.servingCount == label.reads.servingCount && facts.unit == label.reads.unit)
            let lines = facts.ingredients.map { DrawnLabel.Line(name: $0.name, amount: $0.amount ?? -1, unit: $0.unit) }
            #expect(lines == label.reads.lines && scan.lockedCount == lines.count)
        }
    }
}
