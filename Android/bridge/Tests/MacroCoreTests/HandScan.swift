import BridgeSupport
import FoodLogging
import Foundation
import Testing

@testable import FoodDatabase
@testable import MacroCore

/// A made-up package of FoodDatabase's `labels.json`, as a recogniser reads a picture of it: a line for each printed row, whatever stands
/// apart in it, and its words with their corners.
struct DrawnPackage: Decodable, CustomTestStringConvertible {
    struct Row: Decodable {
        struct Piece: Decodable {
            var text: String
            var x: Double
            /// `x` is where it ends.
            var end: Bool?
        }

        var size: Double
        var bold: Bool
        var pieces: [Piece]
    }

    /// What it comes to: a food's numbers per serving, or a bottle's lines.
    struct Reads: Decodable {
        var name: String?
        var panel: Bool
        var serving: String?
        var grams: Double?
        var milliliters: Double?
        var amounts: [String: Double]?
        var unread: [String]?
        var servingCount: Double?
        var unit: String?
        var lines: [Line]?
    }

    struct Line: Decodable, Equatable {
        var name: String
        var amount: Double
        var unit: String

        init(name: String, amount: Double, unit: String) { (self.name, self.amount, self.unit) = (name, amount, unit) }

        init(from decoder: any Decoder) throws {
            var parts = try decoder.unkeyedContainer()
            self.init(name: try parts.decode(String.self), amount: try parts.decode(Double.self), unit: try parts.decode(String.self))
        }
    }

    var label: String
    var kind: String
    var width: Double
    var spacing: Double
    var minHeight: Double
    var rows: [Row]
    var reads: Reads

    var testDescription: String { label }
    var height: Double { max(minHeight, rows.map { $0.size * spacing }.reduce(160, +)) }

    static let all: [DrawnPackage] = {
        struct File: Decodable { var labels: [DrawnPackage] }
        let packages = URL(fileURLWithPath: #filePath).pathComponents.prefix { $0 != "Android" }
        let file = packages.joined(separator: "/") + "/Packages/FoodDatabase/Tests/FoodDatabaseTests/Fixtures/labels.json"
        guard let data = FileManager.default.contents(atPath: String(file.dropFirst())),
            let read = try? JSONDecoder().decode(File.self, from: data)
        else { fatalError("FoodDatabase's drawn labels aren't where they were") }
        return read.labels
    }()

    static func named(_ label: String) throws -> DrawnPackage { try #require(all.first { $0.label == label }) }

    /// One without rows of its own to say, of any text: a line's columns are apart where there's a bar.
    init(_ rows: [String], kind: String = "food", width: Double = 700) {
        let pieces = rows.map { row in
            row.split(separator: "|").enumerated().map { Row.Piece(text: $1.trimmingCharacters(in: .whitespaces), x: 40 + Double($0) * 420) }
        }
        self.init(
            label: rows.first ?? "", kind: kind, width: width, spacing: 1.75, minHeight: 0,
            rows: pieces.map { Row(size: 44, bold: false, pieces: $0) }, reads: Reads(panel: true))
    }

    private init(
        label: String, kind: String, width: Double, spacing: Double, minHeight: Double, rows: [Row], reads: Reads
    ) {
        (self.label, self.kind, self.width, self.spacing, self.minHeight, self.rows, self.reads) = (
            label, kind, width, spacing, minHeight, rows, reads
        )
    }

    /// What's read of it, held `tilt` degrees off level, or `turned` a quarter, half or three quarters round. With a `window` only the rows
    /// that are wholly in it, from its top.
    func lines(tilt: Double = 0, window: ClosedRange<Double>? = nil) -> [MacroReadLine] {
        let turn = tilt * .pi / 180
        var baseline = 110.0
        var lines: [MacroReadLine] = []
        for row in rows {
            let top = baseline - 0.75 * row.size
            if window.map({ $0.contains(top) && $0.contains(baseline) }) ?? true {
                let letter = row.size * (row.bold ? 0.53 : 0.48)
                let words = row.pieces.flatMap { piece -> [MacroReadWord] in
                    var x = piece.end == true ? piece.x - Double(piece.text.count) * letter : piece.x
                    return piece.text.split(separator: " ", omittingEmptySubsequences: false).compactMap { word in
                        let (left, right) = (x, x + Double(word.count) * letter)
                        x = right + letter
                        let up = window?.lowerBound ?? 0
                        let corners = [(left, top - up), (right, top - up), (right, baseline - up), (left, baseline - up)]
                        return word.isEmpty
                            ? nil
                            : MacroReadWord(
                                text: String(word),
                                corners: corners.flatMap { x, y in [x * cos(turn) - y * sin(turn), x * sin(turn) + y * cos(turn)] })
                    }
                }
                lines.append(MacroReadLine(words: words))
            }
            baseline += row.size * spacing
        }
        return lines
    }

    /// The phone moved down it, as somebody films it: pictures as tall as the front's, each under half of one further, and two of every place.
    func pan() -> [[MacroReadLine]] {
        let window = min(height, 1244)
        let steps = max(3, Int(((height - window) / (window * 0.3)).rounded(.up)) + 1)
        return (0..<steps).flatMap { step in
            [0.0, 10].map { shake in
                let top = max(0, min(height - window, Double(step) * (height - window) / Double(steps - 1) + shake))
                return lines(window: top...(top + window))
            }
        }
    }
}

/// A scanner that's open, and what the camera's pictures say to it.
struct HandScan {
    let app: MacroApp
    var id = UUID().uuidString
    var kind = "food"

    func frame(_ lines: [MacroReadLine], _ codes: [String] = [], _ symbology: MacroSymbology = .ean13, paused: Bool = false) -> MacroScanFrame {
        MacroScanFrame(
            scan: id, kind: kind, paused: paused, width: 700, height: 1244, lines: lines,
            codes: codes.map { MacroReadCode(value: $0, symbology: symbology.rawValue) })
    }

    @discardableResult
    func see(_ frame: MacroScanFrame, at millis: Int64 = HandLog.now) throws -> MacroScanScreen {
        try HandLog.decode(app.scanFrameJSON(requestJSON: BridgeJSON.string(frame), nowMillis: millis, zoneID: HandLog.newYork))
    }

    @discardableResult
    func see(_ lines: [MacroReadLine] = [], _ codes: [String] = [], _ symbology: MacroSymbology = .ean13, paused: Bool = false) throws
        -> MacroScanScreen
    {
        try see(frame(lines, codes, symbology, paused: paused))
    }

    /// The same picture twice, which is what it takes for something to be sure.
    @discardableResult
    func hold(_ lines: [MacroReadLine] = [], _ codes: [String] = [], _ symbology: MacroSymbology = .ean13) throws -> MacroScanScreen {
        try see(lines, codes, symbology)
        return try see(lines, codes, symbology)
    }

    @discardableResult
    func hold(_ rows: String...) throws -> MacroScanScreen { try hold(DrawnPackage(rows).lines()) }

    func review(mark: String = ".", at millis: Int64 = HandLog.now) throws -> MacroLabelOpened {
        let end = BridgeJSON.string(MacroScanEnd(scan: id, mark: mark))
        return try HandLog.decode(app.reviewScanJSON(requestJSON: end, nowMillis: millis, zoneID: HandLog.newYork))
    }
}

/// A label's photo, the review of what it says, and the food that's kept.
enum HandLabel {
    static func turn(_ lines: [MacroReadLine], turned: Int = 0, width: Double = 700, height: Double = 1244) -> MacroLabelTurn {
        MacroLabelTurn(turned: turned, width: Int(width), height: Int(height), lines: lines)
    }

    static func read(
        _ app: MacroApp, _ turns: [MacroLabelTurn], kind: String = "food", barcode: String? = nil, mark: String = "."
    ) throws -> MacroLabelOpened {
        let picture = BridgeJSON.string(MacroLabelPicture(kind: kind, barcode: barcode, turns: turns, mark: mark))
        return try HandLog.decode(app.readLabelJSON(requestJSON: picture, nowMillis: HandLog.now, zoneID: HandLog.newYork))
    }

    static func read(
        _ app: MacroApp, _ package: DrawnPackage, tilt: Double = 0, barcode: String? = nil, mark: String = "."
    ) throws -> MacroLabelOpened {
        let turn = turn(package.lines(tilt: tilt), width: package.width, height: package.height)
        return try read(app, [turn], kind: package.kind, barcode: barcode, mark: mark)
    }

    /// The review of a photo of these rows.
    static func review(_ app: MacroApp, _ rows: String..., barcode: String? = nil, mark: String = ".") throws -> MacroLabelReview {
        try #require(try read(app, DrawnPackage(rows), barcode: barcode, mark: mark).review)
    }

    static func check(_ app: MacroApp, _ draft: MacroLabelDraft, mark: String? = nil) throws -> MacroLabelReview {
        let check = MacroLabelCheck(draft: draft, mark: mark ?? draft.typed.mark)
        return try HandLog.decode(app.labelReviewJSON(requestJSON: BridgeJSON.string(check)))
    }

    @discardableResult
    static func save(
        _ app: MacroApp, _ draft: MacroLabelDraft, action: String = UUID().uuidString, at millis: Int64 = HandLog.now
    ) throws -> MacroLabelSaved {
        let request = BridgeJSON.string(MacroLabelSave(action: action, draft: draft))
        return try HandLog.decode(app.saveLabelFoodJSON(requestJSON: request, nowMillis: millis, zoneID: HandLog.newYork))
    }

    /// The person's own foods, as they're stored.
    static func foods(_ app: MacroApp) throws -> [Food] { try app.all(CustomFoodRecord.self).map(\.food) }
}
