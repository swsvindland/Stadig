import FoodDatabase
import Foundation
import SystemCore
import Testing

@testable import MacroTrack

/// What the scanner says and keeps of what it reads: the hint for each moment, the product's name, the lines for the model.
@MainActor
struct LiveScanModelTests {
    private func scan(_ kind: LiveScan.Kind = .food) -> LiveScan { LiveScan(kind: kind, lookup: { _, _ in nil }, finish: { _ in }) }

    private func text(_ lines: [String] = [], largest: String? = nil) -> LabelText {
        var boxes = lines.enumerated().map { TextBox(text: $1, x: 0.05, y: 0.02 * Double($0), width: 0.4, height: 0.015) }
        if let largest { boxes.append(TextBox(text: largest, x: 0.05, y: 0.8, width: 0.9, height: 0.1)) }
        return LabelText(boxes)
    }

    private func see(_ scan: LiveScan, _ amounts: [String: Double], panel: Bool = true, times: Int = 1) {
        for _ in 0..<times { scan.add(text(), parsed: .food(LabelFrame(amounts: amounts, isPanel: panel)), aspect: 0.5625) }
    }

    private func see(_ scan: LiveScan, bottle: SupplementFacts?, times: Int = 1) {
        for _ in 0..<times { scan.add(text(), parsed: .supplement(bottle), aspect: 0.5625) }
    }

    private func bottle(_ ingredients: [(String, Double, String)], unit: String = "serving") -> SupplementFacts {
        SupplementFacts(
            id: "custom:bottle", name: "", unit: unit, ingredients: ingredients.map { SupplementIngredient(name: $0.0, amount: $0.1, unit: $0.2) },
            source: .label)
    }

    @Test func theHintForAFood() {
        let scan = scan()
        #expect(scan.hint == "Point at the barcode or the Nutrition Facts.")
        see(scan, [:], panel: false, times: 12)
        #expect(scan.hint == "Point at the barcode or the Nutrition Facts.")
        see(scan, [:], panel: false)
        #expect(scan.hint == "Get closer to the Nutrition Facts, hold steady and fill the frame with it.")
        scan.barcodeSeen("036000291452", .upcA)
        #expect(scan.hint == "New to the database. Now the Nutrition Facts panel.")
        see(scan, ["kcal": 230])
        #expect(scan.hint == "Keep going: still reading calories, fat, carbs, and protein.")
        see(scan, ["kcal": 230, "fat": 8])
        #expect(scan.hint == "Keep going: still reading fat, carbs, and protein.")
        see(scan, ["fat": 8, "protein": 3])
        #expect(scan.hint == "Keep going: still reading carbs and protein.")
        see(scan, ["carbs": 37], times: 2)
        #expect(scan.hint == "Got it. Review, or keep going for saturated fat, sodium, fiber, and sugar.")
        see(scan, ["saturatedFat": 1, "sodium": 160, "fiber": 4], times: 2)
        #expect(scan.hint == "Got it. Review, or keep going for sugar.")
        see(scan, ["sugar": 12], times: 2)
        #expect(scan.hint == "Got it. Review when you're ready.")
    }

    @Test func theHintForABottle() {
        let scan = scan(.supplement)
        #expect(scan.hint == "Point at the barcode or the Supplement Facts.")
        see(scan, bottle: nil, times: 13)
        #expect(scan.hint == "Get closer to the Supplement Facts, hold steady and fill the frame with it.")
        scan.barcodeSeen("036000291452", .upcA)
        #expect(scan.hint == "New to the database. Now the Supplement Facts panel.")
        see(scan, bottle: bottle([("Zinc", 11, "mg")]))
        #expect(scan.hint == "Move slowly down the panel, line by line.")
        see(scan, bottle: bottle([("Zinc", 11, "mg"), ("Vitamin C", 90, "mg")]))
        see(scan, bottle: bottle([("Vitamin C", 90, "mg")]))
        #expect(scan.hint == "Got it. Review, or keep going for the rest of the lines.")
    }

    @Test func theNameIsTheLargestWordsSeenTwice() {
        let scan = scan()
        let front = ["Whole grain oats", "Baked in small batches", "Good source of fiber"]
        func see(_ name: String) { scan.add(text(front, largest: name), parsed: .food(LabelFrame(amounts: [:], isPanel: false)), aspect: 0.5625) }
        see("Oat Crunch")
        #expect(scan.name == nil, "once could be anything")
        see("Honey Oats")
        see("Honey Oats")
        #expect(scan.name == "Honey Oats")
        see("Oat Crunch")
        #expect(scan.name == "Honey Oats", "as often as each other: the first by the alphabet, not whichever comes up")
        see("Oat Crunch")
        #expect(scan.name == "Oat Crunch")
    }

    /// Each line once, however it's capitalised, the panel's apart from the rest, and no more than the model could take.
    @Test func theLinesKeptForTheModel() {
        let scan = scan()
        func see(_ lines: [String], panel: Bool) {
            // One at a time: rows close together would be joined.
            for line in lines { scan.add(text([line]), parsed: .food(LabelFrame(amounts: [:], isPanel: panel)), aspect: 0.5625) }
        }
        see(["Oat Crunch", "OAT CRUNCH", "Honey almond"], panel: false)
        see(["Total Fat 8g", "total fat 8g", "Honey almond"], panel: true)
        #expect(scan.panelLines == ["Total Fat 8g"] && scan.otherLines == ["Oat Crunch", "Honey almond"])
        see((0..<220).map { "Panel \($0)" }, panel: true)
        see((0..<80).map { "Front \($0)" }, panel: false)
        #expect(scan.panelLines.count == 200 && scan.panelLines.last == "Panel 198")
        #expect(scan.otherLines.count == 60 && scan.otherLines.last == "Front 57")
    }

    @Test func aCodeIsAskedAboutUntilItsKnownToBeNew() {
        var asked: [String] = []
        var ended = 0
        let known = SupplementFacts(id: "custom:known", name: "Known", ingredients: [], source: .custom)
        let scan = LiveScan(
            kind: .food,
            lookup: { digits, _ in
                asked.append(digits)
                return digits == "012345678905" ? .supplementLabel(known, barcode: nil) : nil
            }, finish: { _ in ended += 1 })
        scan.barcodeSeen("0 36000 29145 2", .upcA)
        scan.barcodeSeen("036000291452", .upcA)
        scan.barcodeSeen("036000291453", .upcA)
        scan.barcodeSeen("", .upcA)
        #expect(asked == ["036000291452"], "asked once, and never about a code whose check digit is wrong")
        #expect(scan.newBarcode == "036000291452" && !scan.finished)
        scan.barcodeSeen("012345678905", .upcA)
        #expect(asked == ["036000291452", "012345678905"] && scan.finished && ended == 1)
        scan.barcodeSeen("098765432105", .upcA)
        see(scan, ["kcal": 230])
        #expect(asked.count == 2 && ended == 1 && !scan.panelSeen, "nothing counts after the end")
    }

    /// The demo draws the labels FoodDatabase's tests and the Android app read, so what's seen here is what's tested there.
    @Test func theDemosLabelsAreTheSharedOnes() throws {
        struct File: Decodable { var labels: [Label] }
        struct Label: Decodable {
            var label: String
            var width: Int
            var spacing: Double
            var minHeight: Int
            var rows: [Row]
        }
        struct Row: Decodable {
            var size: Double
            var bold: Bool
            var pieces: [Piece]
        }
        struct Piece: Decodable, Equatable {
            var text: String
            var x: Double
            var end: Bool?
        }
        let url = URL(filePath: #filePath).deletingLastPathComponent()
            .appending(path: "../../../Packages/FoodDatabase/Tests/FoodDatabaseTests/Fixtures/labels.json")
        let labels = try JSONDecoder().decode(File.self, from: Data(contentsOf: url)).labels
        for (name, demo, spacing, minHeight) in [
            ("oat front", LiveScanDemo.oatFront, 1.75, LiveScanDemo.frameHeight), ("oat panel", LiveScanDemo.oatPanel, 2.7, 0),
            ("fish oil front", LiveScanDemo.oilFront, 1.75, LiveScanDemo.frameHeight), ("fish oil panel", LiveScanDemo.oilPanel, 2.9, 0),
        ] {
            let label = try #require(labels.first { $0.label == name }, "\(name)")
            #expect(label.width == LiveScanDemo.width && label.spacing == spacing && label.minHeight == minHeight, "\(name)")
            try #require(label.rows.count == demo.count, "\(name)")
            for (row, (text, right, size, bold)) in zip(label.rows, demo) {
                #expect(row.size == Double(size) && row.bold == bold, "\(text)")
                #expect(row.pieces == [Piece(text: text, x: 40)] + (right.map { [Piece(text: $0, x: 660, end: true)] } ?? []))
            }
        }
    }
}
