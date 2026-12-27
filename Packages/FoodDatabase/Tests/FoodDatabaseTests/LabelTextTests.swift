import Foundation
import Testing

@testable import FoodDatabase

/// Where a recogniser's pieces of text stand: iOS's Vision gives them by the row, Android's ML Kit by the word.
@Suite("A label's words")
struct LabelTextTests {
    typealias Point = TextBox.Point

    // MARK: Rows

    @Test func boxesOnOnePrintedRowAreJoinedLeftToRight() {
        let boxes = [
            TextBox(text: "230", x: 0.7, y: 0.305, width: 0.1, height: 0.04),
            TextBox(text: "Nutrition Facts", x: 0.1, y: 0.1, width: 0.6, height: 0.06),
            TextBox(text: "Calories", x: 0.1, y: 0.3, width: 0.3, height: 0.05),
            TextBox(text: "Total Fat 8g", x: 0.1, y: 0.4, width: 0.4, height: 0.03),
            TextBox(text: "10%", x: 0.8, y: 0.401, width: 0.1, height: 0.03),
        ]
        #expect(LabelText(boxes).lines == ["Nutrition Facts", "Calories 230", "Total Fat 8g 10%"])
    }

    @Test func aTiltedLabelStillReadsRowByRow() {
        // Rows tilted by 6°: a row's right end sits lower than the next row's left end.
        let tilt = 6 * Double.pi / 180
        func box(_ text: String, _ x: Double, _ y: Double, _ width: Double) -> TextBox {
            let (dx, dy) = (cos(tilt) * width, sin(tilt) * width)
            let (hx, hy) = (-sin(tilt) * 0.03, cos(tilt) * 0.03)
            let top = Point(x: x, y: y + x * tan(tilt))
            return TextBox(
                text: text, topLeft: top, topRight: Point(x: top.x + dx, y: top.y + dy), bottomLeft: Point(x: top.x + hx, y: top.y + hy),
                bottomRight: Point(x: top.x + dx + hx, y: top.y + dy + hy))
        }
        let boxes = [
            box("Calories", 0.05, 0.30, 0.3), box("230", 0.8, 0.30, 0.1),
            box("Total Fat 8g", 0.05, 0.345, 0.4), box("10%", 0.8, 0.345, 0.1),
        ]
        #expect(LabelText(boxes).lines == ["Calories 230", "Total Fat 8g 10%"])
    }

    @Test(arguments: [10.0, -10]) func aTiltedFramesRegionsStayOnTheText(degrees: Double) throws {
        // A portrait camera frame held 10° off level, with boxes in height units (x scaled by the aspect).
        let aspect = 0.5625
        let tilt = degrees * Double.pi / 180
        func box(_ text: String, centre: (x: Double, y: Double), width: Double, height: Double = 0.03) -> TextBox {
            let (ux, uy) = (cos(tilt) * width / 2, sin(tilt) * width / 2)
            let (vx, vy) = (-sin(tilt) * height / 2, cos(tilt) * height / 2)
            let c = (x: centre.x * aspect, y: centre.y)
            return TextBox(
                text: text, topLeft: Point(x: c.x - ux - vx, y: c.y - uy - vy), topRight: Point(x: c.x + ux - vx, y: c.y + uy - vy),
                bottomLeft: Point(x: c.x - ux + vx, y: c.y - uy + vy), bottomRight: Point(x: c.x + ux + vx, y: c.y + uy + vy), aspect: aspect)
        }
        let text = LabelText([box("Total Fat 8g", centre: (0.5, 0.5), width: 0.3), box("Protein 3g", centre: (0.8, 0.9), width: 0.15)])
        func isAt(_ region: LabelRegion, _ x: Double, _ y: Double) -> Bool {
            abs(region.x + region.width / 2 - x) < 0.005 && abs(region.y + region.height / 2 - y) < 0.005
        }
        try #require(text.regions.count == 2)
        #expect(isAt(text.regions[0], 0.5, 0.5) && isAt(text.regions[1], 0.8, 0.9), "\(text.regions)")
        #expect(text.regions.allSatisfy { $0.x >= 0 && $0.x + $0.width <= 1 })
        // All of the text is inside: its two ends are higher and lower than its middle.
        #expect(abs(text.regions[0].height - (0.3 * sin(10 * Double.pi / 180) + 0.03 * cos(tilt))) < 1e-9, "\(text.regions)")
        // The parser still gets the rows level.
        #expect(text.lines == ["Total Fat 8g", "Protein 3g"])
        // An empty frame reads as nothing.
        let empty = LabelText([])
        #expect(empty.boxes.isEmpty && empty.lines.isEmpty && empty.regions.isEmpty && empty.headline == nil && empty.nutrition == nil)
    }

    /// Eight pieces of a label, each a little off the others as a recogniser's are, on a picture held at five tilts. The places are the ones
    /// the iPhone's own code gave them before it moved here. "230" and "10%" are so far off that they've left their rows.
    @Test(arguments: [-7, -2.5, 0, 4, 11])
    func thePiecesOfALabelAreLevelled(tilt: Double) {
        let pieces: [(text: String, x: Double, y: Double, width: Double, height: Double, tilt: Double)] = [
            ("Nutrition Facts", 0.06, 0.05, 0.55, 0.06, 0.4), ("Serving size", 0.06, 0.13, 0.2, 0.024, -0.9),
            ("2/3 cup (55g)", 0.43, 0.131, 0.24, 0.026, 0.2), ("Calories", 0.06, 0.2, 0.28, 0.05, -0.3), ("230", 0.56, 0.195, 0.11, 0.062, 6),
            ("Total Fat 8g", 0.06, 0.29, 0.25, 0.025, 0.7), ("10%", 0.61, 0.291, 0.06, 0.024, -8), ("Protein 3g", 0.06, 0.33, 0.21, 0.025, -0.5),
        ]
        let text = LabelText(
            pieces.map { piece in
                Self.turned(
                    TextBox(text: piece.text, x: piece.x, y: piece.y, width: piece.width, height: piece.height), tilt + piece.tilt, aspect: 0.75)
            })
        let places: [(x: Double, y: Double, width: Double, height: Double)] = [
            (0.0786635183592422, 0.05408672485264396, 0.7333333333333334, 0.06),
            (0.08197096059065175, 0.1283167285913034, 0.26666666666666666, 0.024),
            (0.5716299154313712, 0.13579411144534634, 0.32, 0.026), (0.08, 0.2, 0.37333333333333335, 0.05),
            (0.7086480443978124, 0.2611217772538635, 0.14666666666666667, 0.062), (0.07292329420887211, 0.29318262297570574, 1.0 / 3, 0.025),
            (0.8597694159989836, 0.20251675084588844, 0.08, 0.024), (0.08159272383099936, 0.32942195588928125, 0.28, 0.025),
        ]
        #expect(text.boxes.map(\.text) == pieces.map(\.text))
        for (box, place) in zip(text.boxes, places) {
            let off = [box.x - place.x, box.y - place.y, box.width - place.width, box.height - place.height].map(abs)
            #expect(off.allSatisfy { $0 < 1e-12 }, "\(box)")
        }
        #expect(text.lines == ["Nutrition Facts", "Serving size 2/3 cup (55g)", "Calories 10%", "230", "Total Fat 8g", "Protein 3g"])
    }

    // MARK: What a picture is

    @Test func theFrontsLargestWords() {
        func largest(_ rows: (text: String, height: Double)...) -> String? {
            LabelText.headline(rows.enumerated().map { LabelTextBox(text: $1.text, x: 0.1, y: 0.1 * Double($0), width: 0.5, height: $1.height) })
        }
        #expect(largest(("Honey and almond", 0.03), ("Oat Crunch", 0.08), ("20g PROTEIN", 0.05), ("Whole grain oats", 0.03)) == "Oat Crunch")
        #expect(largest(("*Oat Crunch!*", 0.08), ("Whole grain", 0.03), ("Baked", 0.03)) == "Oat Crunch")
        #expect(largest(("Oat Crunch", 0.08), ("Honey Almond", 0.08), ("Whole grain", 0.03), ("Family size", 0.03), ("Baked", 0.03)) == "Oat Crunch")
        #expect(largest((String(repeating: "Oats ", count: 20), 0.08), ("Whole grain", 0.03), ("Baked", 0.03))?.count == 60)
        #expect(largest(("12 Grain Loaf", 0.08), ("Whole grain", 0.03), ("Baked", 0.03)) == "12 Grain Loaf", "a name may have a number in it")
        // Nothing stands out, a panel's words, a claim's, too few letters, too many digits, no words.
        #expect(largest(("Oat Crunch", 0.04), ("Honey and almond", 0.03), ("Whole grain oats", 0.03)) == nil)
        #expect(largest(("Nutrition Facts", 0.08), ("Baked in small batches", 0.03), ("Whole grain", 0.03)) == nil)
        #expect(largest(("20g PROTEIN", 0.08), ("Baked in small batches", 0.03), ("Whole grain", 0.03)) == nil)
        let panels = [
            "Nutrition", "FACTS", "Serving size", "Calories", "Daily Value", "Total Fat", "Protein", "Carbs", "Sodium", "Sugars", "Fiber",
            "INGREDIENTS", "Amount per", "Contains milk", "NET WT", "Vitamins",
        ]
        for words in panels {
            #expect(largest((words, 0.08), ("Baked in small batches", 0.03), ("Whole grain", 0.03)) == nil, "\(words) is no food's name")
        }
        // Three letters are enough, and two digits aren't too many.
        #expect(largest(("Oat", 0.08), ("Baked in small batches", 0.03), ("Whole grain", 0.03)) == "Oat")
        #expect(largest(("Oats 100", 0.08), ("Baked in small batches", 0.03), ("Whole grain", 0.03)) == nil)
        #expect(largest(("OK", 0.08), ("Baked in small batches", 0.03), ("Whole grain", 0.03)) == nil)
        #expect(largest(("Since 1950", 0.08), ("Baked in small batches", 0.03), ("Whole grain", 0.03)) == nil)
        #expect(largest() == nil)
    }

    @Test func aPanelIsReadByPlacesAndElseByLines() throws {
        let boxes = [
            TextBox(text: "Nutrition Facts", x: 0.05, y: 0.05, width: 0.6, height: 0.06),
            TextBox(text: "Serving size 2/3 cup (55g)", x: 0.05, y: 0.15, width: 0.7, height: 0.03),
            TextBox(text: "Calories", x: 0.05, y: 0.25, width: 0.3, height: 0.05), TextBox(text: "230", x: 0.8, y: 0.25, width: 0.15, height: 0.05),
            TextBox(text: "Total Fat 8g", x: 0.05, y: 0.35, width: 0.4, height: 0.03),
            TextBox(text: "10%", x: 0.85, y: 0.35, width: 0.1, height: 0.03),
            TextBox(text: "Total Carbohydrate 37g", x: 0.05, y: 0.42, width: 0.6, height: 0.03),
            TextBox(text: "Dietary Fiber 4g", x: 0.05, y: 0.49, width: 0.35, height: 0.03),
            TextBox(text: "Sugars 12g", x: 0.55, y: 0.49, width: 0.3, height: 0.03),
            TextBox(text: "Protein 3g", x: 0.05, y: 0.56, width: 0.3, height: 0.03),
        ]
        let reading = try #require(LabelText(boxes).nutrition)
        #expect(reading.nutrients.kcal == 230 && reading.nutrients.fat == 8 && reading.nutrients.carbs == 37 && reading.nutrients.protein == 3)
        #expect(reading.servingGrams == 55)
        // By their places the sugars are a line of their own; as a row they're the end of the fiber's.
        #expect(reading.nutrients.sugar == 12)
        #expect(NutritionLabel.parse(lines: LabelText(boxes).lines)?.nutrients.sugar != 12)
        // A value under its name is nobody's by its place, and the name's as the next line.
        let under = LabelText([
            TextBox(text: "Calories", x: 0.05, y: 0.25, width: 0.3, height: 0.05), TextBox(text: "230", x: 0.05, y: 0.35, width: 0.15, height: 0.05),
        ])
        #expect(NutritionLabel.parse(boxes: under.boxes) == nil && under.nutrition?.nutrients.kcal == 230)
        #expect(LabelText([TextBox(text: "Oat Crunch", x: 0.1, y: 0.1, width: 0.5, height: 0.1)]).nutrition == nil)
    }

    /// Two lines so close that they're within half a line of each other are still two when one stands over the other.
    @Test func linesOnTopOfEachOtherArentARow() {
        let over = [
            TextBox(text: "Total", x: 0.1, y: 0.1, width: 0.3, height: 0.05), TextBox(text: "Fat 8g", x: 0.12, y: 0.12, width: 0.3, height: 0.05),
        ]
        #expect(LabelText(over).lines == ["Total", "Fat 8g"])
        let beside = [over[0], TextBox(text: "Fat 8g", x: 0.3, y: 0.12, width: 0.3, height: 0.05)]
        #expect(LabelText(beside).lines == ["Total Fat 8g"], "a third of the way over isn't on top")
    }

    @Test func theTurnWithTheMostWords() {
        /// A picture with this many of a label's words in it.
        func text(_ words: Int, _ name: String) -> LabelText {
            LabelText((0...words).map { TextBox(text: $0 == 0 ? name : "Calories", x: 0.1, y: 0.1 * Double($0), width: 0.3, height: 0.05) })
        }
        /// What each turn reads, by its label's words; the turns read, and the one that was taken.
        func read(_ words: [Int]) -> (turns: [Int], best: String?) {
            var best = LabelText.BestTurn()
            var (turns, next) = ([Int](), Int?.some(0))
            for count in words {
                guard let turn = next else { break }
                turns.append(turn)
                next = best.add(text(count, "turned \(turn)"), turned: turn)
            }
            return (next == nil ? turns : turns + [-1], best.text.lines.first)
        }
        #expect(read([4, 9, 9]) == ([0], "turned 0"))
        #expect(read([3, 4, 9]) == ([0, 90], "turned 90"))
        #expect(read([1, 0, 2]) == ([0, 90, 270], "turned 270"))
        #expect(read([1, 1, 1]) == ([0, 90, 270], "turned 0"))
        #expect(read([0, 0, 0]) == ([0, 90, 270], "turned 0"))
        #expect(LabelText.BestTurn().text.lines.isEmpty)
        // Any of a label's words, in any case; twice in one piece counts once.
        let pieces = ["CALORIES", "Total Fat 8g", "Protein 3g Total Carb. 4g", "Sodium", "2 servings", "Vitamin D", "supplement facts", "Oat Crunch"]
        #expect(LabelText(pieces.map { TextBox(text: $0, x: 0, y: 0, width: 1, height: 1) }).labelWords == 7)
        for words in ["Calories", "Total Fat", "Protein", "Total Carb.", "Sodium", "Serving size", "Vitamin D", "Supplement Facts"] {
            #expect(LabelText([TextBox(text: words, x: 0, y: 0, width: 1, height: 1)]).labelWords == 1, "\(words) is a label's")
        }
    }

    // MARK: Words with their corners

    /// Vision gives shares of the picture with y up, and iOS makes them image heights with y down. ML Kit gives pixels.
    @Test func pixelsAndVisionsPointsAreTheSameBox() throws {
        let (width, height) = (1080.0, 1920.0)
        let corners = [Point(x: 108, y: 480), Point(x: 756, y: 528), Point(x: 750, y: 590), Point(x: 102, y: 542)]
        let box = try #require(TextBox(text: "Total Fat 8g", corners: corners, width: width, height: height))
        let vision = corners.map { Point(x: $0.x / width * (width / height), y: 1 - (1 - $0.y / height)) }
        let expected = [vision[0], vision[1], vision[2], vision[3]]
        for (got, want) in zip([box.topLeft, box.topRight, box.bottomRight, box.bottomLeft], expected) {
            #expect(abs(got.x - want.x) < 1e-12 && abs(got.y - want.y) < 1e-12)
        }
        #expect(box.text == "Total Fat 8g" && box.aspect == 0.5625)
        // A corner can be outside the picture.
        #expect(TextBox(text: "8g", corners: corners.map { Point(x: $0.x - 200, y: $0.y) }, width: width, height: height) != nil)
    }

    @Test func aWordWithoutAPlaceIsLeftOut() {
        let corners = [Point(x: 1, y: 1), Point(x: 9, y: 1), Point(x: 9, y: 4), Point(x: 1, y: 4)]
        #expect(TextBox(text: "8g", corners: corners, width: 10, height: 10) != nil)
        #expect(TextBox(text: "", corners: corners, width: 10, height: 10) == nil)
        #expect(TextBox(text: " \n", corners: corners, width: 10, height: 10) == nil)
        #expect(TextBox(text: "8g", corners: Array(corners.dropLast()), width: 10, height: 10) == nil)
        #expect(TextBox(text: "8g", corners: corners + [corners[0]], width: 10, height: 10) == nil)
        for bad in [Double.nan, .infinity, -.infinity] {
            #expect(TextBox(text: "8g", corners: corners.dropLast() + [Point(x: bad, y: 4)], width: 10, height: 10) == nil)
            #expect(TextBox(text: "8g", corners: corners.dropLast() + [Point(x: 1, y: bad)], width: 10, height: 10) == nil)
            #expect(
                TextBox(text: "8g", corners: corners, width: bad, height: 10) == nil
                    && TextBox(text: "8g", corners: corners, width: 10, height: bad) == nil)
        }
        #expect(
            TextBox(text: "8g", corners: corners, width: 0, height: 10) == nil && TextBox(text: "8g", corners: corners, width: 10, height: 0) == nil)
        #expect(TextBox(text: "8g", corners: corners, width: -10, height: 10) == nil)
    }

    // MARK: A line of words

    /// The words of a line as ML Kit gives them, letters half as wide as they're high. Gaps are in line heights: a space unless `gaps` has the
    /// words before it.
    static func words(_ words: [String], gaps: [String: Double] = [:], y: Double = 0.2, height: Double = 0.03) -> [TextBox] {
        var x = 0.05
        return words.map { word in
            let width = Double(word.count) * height / 2
            defer { x += width + (gaps[word] ?? 0.3) * height }
            return TextBox(text: word, x: x, y: y, width: width, height: height)
        }
    }

    /// A box turned about the picture's corner.
    static func turned(_ box: TextBox, _ degrees: Double, aspect: Double = 1) -> TextBox {
        let turn = degrees * Double.pi / 180
        let at = { (p: Point) in Point(x: p.x * cos(turn) - p.y * sin(turn), y: p.x * sin(turn) + p.y * cos(turn)) }
        return TextBox(
            text: box.text, topLeft: at(box.topLeft), topRight: at(box.topRight), bottomLeft: at(box.bottomLeft), bottomRight: at(box.bottomRight),
            aspect: aspect)
    }

    /// A flat panel's line runs over its columns. "Sugars" counts only where a piece begins, since "Added Sugars" is another, and words like
    /// "Calories from Fat" have the piece they're in left out.
    @Test func aLineOverTwoColumnsIsTwoBoxes() throws {
        let line = Self.words(["Total", "Fat", "8g", "10%", "Sugars", "12g"], gaps: ["8g": 2, "10%": 4])
        let above = Self.words(["Calories", "230", "Calories", "from", "Fat", "70"], gaps: ["230": 5], y: 0.1)
        #expect(LabelText.boxes(words: line).map(\.text) == ["Total Fat 8g", "10%", "Sugars 12g"])
        #expect(LabelText.boxes(words: above).map(\.text) == ["Calories 230", "Calories from Fat 70"])
        let read = NutritionLabel.read(LabelText([above, line].flatMap(LabelText.boxes(words:))).boxes).amounts
        #expect(read == ["kcal": 230, "fat": 8, "sugar": 12])
        let whole = [above, line].map { words in
            TextBox(text: words.map(\.text).joined(separator: " "), x: 0.05, y: words[0].topLeft.y, width: 0.8, height: 0.03)
        }
        #expect(NutritionLabel.read(LabelText(whole).boxes).amounts == ["fat": 8])
    }

    @Test func aLineOfOneRowStaysOne() throws {
        let line = Self.words(["Includes", "10g", "Added", "Sugars"], gaps: ["Includes": 1.4])
        let piece = try #require(LabelText.boxes(words: line).first)
        #expect(LabelText.boxes(words: line).count == 1 && piece.text == "Includes 10g Added Sugars")
        // All of the words' room and no more.
        #expect(abs(piece.topLeft.x - 0.05) < 1e-12 && abs(piece.topRight.x - line[3].topRight.x) < 1e-12)
        #expect(abs(piece.topLeft.y - 0.2) < 1e-12 && abs(piece.bottomRight.y - 0.23) < 1e-12)
        // The gap is counted in the height of the line, by its tallest word.
        #expect(LabelText.boxes(words: Self.words(["Includes", "10g"], gaps: ["Includes": 1.6])).count == 2)
        let small = Self.words(["Calories"], height: 0.02) + [TextBox(text: "230", x: 0.17, y: 0.18, width: 0.1, height: 0.05)]
        #expect(LabelText.boxes(words: small).map(\.text) == ["Calories 230"])
        // Words that overlap are one piece, and one word is as it came.
        #expect(LabelText.boxes(words: Self.words(["Total", "Fat"], gaps: ["Total": -0.5])).map(\.text) == ["Total Fat"])
        let slanted = TextBox(
            text: "8g", topLeft: Point(x: 0.1, y: 0.1), topRight: Point(x: 0.2, y: 0.11), bottomLeft: Point(x: 0.09, y: 0.13),
            bottomRight: Point(x: 0.21, y: 0.15), aspect: 0.6)
        #expect(LabelText.boxes(words: [slanted]) == [slanted])
    }

    /// The piece has room for each of its words, however they stand to each other, and is of the same picture.
    @Test func aPieceHoldsAllItsWords() throws {
        func word(_ text: String, _ left: Double, _ right: Double, _ top: Double, _ bottom: Double) -> TextBox {
            TextBox(
                text: text, topLeft: Point(x: left, y: top), topRight: Point(x: right, y: top), bottomLeft: Point(x: left, y: bottom),
                bottomRight: Point(x: right, y: bottom), aspect: 0.5625)
        }
        // The dagger stands inside the word before it; the next word is close to that one's end and not to the dagger's.
        for tall in 0..<3 {
            let words = [word("Omega", 0.1, 0.4, 0.2, 0.23), word("†", 0.2, 0.21, 0.2, 0.23), word("650mg", 0.43, 0.5, 0.2, 0.23)]
                .enumerated().map { $0 == tall ? word($1.text, $1.topLeft.x, $1.topRight.x, 0.19, 0.24) : $1 }
            let pieces = LabelText.boxes(words: words)
            try #require(pieces.count == 1)
            #expect(pieces[0].topLeft == Point(x: 0.1, y: 0.19) && pieces[0].bottomRight == Point(x: 0.5, y: 0.24), "\(tall)")
            #expect(pieces[0].aspect == 0.5625)
        }
    }

    /// Held off level, sideways or upside down.
    @Test(arguments: [-12, 3, 45, 90, 180, 270])
    func aTiltedLineIsCutTheSame(degrees: Double) {
        let line = Self.words(["Total", "Fat", "8g", "10%", "Protein", "3g"], gaps: ["Fat": 1.4, "8g": 1.6, "10%": 3])
        let level = LabelText.boxes(words: line).map { Self.turned($0, degrees) }
        let tilted = LabelText.boxes(words: line.map { Self.turned($0, degrees) })
        #expect(tilted.map(\.text) == ["Total Fat 8g", "10%", "Protein 3g"])
        for (got, want) in zip(tilted, level) {
            for corner in [\TextBox.topLeft, \.topRight, \.bottomLeft, \.bottomRight] {
                #expect(
                    abs(got[keyPath: corner].x - want[keyPath: corner].x) < 1e-12 && abs(got[keyPath: corner].y - want[keyPath: corner].y) < 1e-12)
            }
        }
    }

    @Test func theOrderDoesntMatter() {
        let line = Self.words(["Total", "Fat", "8g", "10%"], gaps: ["8g": 4])
        let rows = [Self.words(["Calories", "230"], y: 0.1), Self.words(["Protein", "3g"], y: 0.3), Self.words(["Sodium", "160mg"], y: 0.4)]
        let text = LabelText(LabelText.boxes(words: line) + rows.flatMap(LabelText.boxes(words:)))
        #expect(text.lines == ["Calories 230", "Total Fat 8g 10%", "Protein 3g", "Sodium 160mg"])
        var generator = SearchQualityTests.Seeded(state: 7)
        for _ in 0..<20 {
            #expect(LabelText.boxes(words: line.shuffled(using: &generator)) == LabelText.boxes(words: line))
            let shuffled = LabelText((LabelText.boxes(words: line) + rows.flatMap(LabelText.boxes(words:))).shuffled(using: &generator))
            #expect(shuffled.lines == text.lines && shuffled.nutrition == text.nutrition)
        }
    }

    @Test func noWordsAtAll() {
        #expect(LabelText.boxes(words: []).isEmpty)
        // A line whose words have no width has no direction to be cut along.
        let flat = [TextBox(text: "8g", x: 0.1, y: 0.1, width: 0, height: 0), TextBox(text: "10%", x: 0.5, y: 0.1, width: 0, height: 0)]
        #expect(LabelText.boxes(words: flat) == flat)
        #expect(LabelText(flat).lines.count == 1)
    }
}
