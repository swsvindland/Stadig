import Foundation
import Testing

@testable import FoodDatabase

/// The made-up labels of `labels.json`, laid out as they're drawn.
struct DrawnLabel: Decodable, CustomTestStringConvertible {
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
        /// Printed on it, and not read yet.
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

    static func all() throws -> [DrawnLabel] {
        struct File: Decodable { var labels: [DrawnLabel] }
        let url = try #require(Bundle.module.url(forResource: "labels", withExtension: "json", subdirectory: "Fixtures"))
        return try JSONDecoder().decode(File.self, from: Data(contentsOf: url)).labels
    }

    static func named(_ label: String) throws -> DrawnLabel { try #require(try all().first { $0.label == label }) }

    /// What a recogniser gives for a picture of it, held `tilt` degrees off level: a piece's box is as high as its letters, and as wide as so
    /// many of them are.
    func text(tilt: Double = 0) -> LabelText {
        let turn = tilt * .pi / 180
        var baseline = 110.0
        var boxes: [TextBox] = []
        for row in rows {
            for piece in row.pieces {
                let long = Double(piece.text.count) * row.size * (row.bold ? 0.53 : 0.48)
                let (left, top) = (piece.end == true ? piece.x - long : piece.x, baseline - 0.75 * row.size)
                let corners = [(left, top), (left + long, top), (left + long, baseline), (left, baseline)].map { x, y in
                    TextBox.Point(x: x * cos(turn) - y * sin(turn), y: x * sin(turn) + y * cos(turn))
                }
                if let box = TextBox(text: piece.text, corners: corners, width: width, height: height) { boxes.append(box) }
            }
            baseline += row.size * spacing
        }
        return LabelText(boxes)
    }
}
