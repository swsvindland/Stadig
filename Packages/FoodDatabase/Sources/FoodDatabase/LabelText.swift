import Foundation

/// A piece of text a recogniser found in a picture, by its corners, with a top-left origin and in image heights: x is scaled by the
/// aspect ratio so angles are true.
public struct TextBox: Hashable, Sendable {
    public struct Point: Hashable, Sendable {
        public var x: Double
        public var y: Double

        public init(x: Double, y: Double) {
            self.x = x
            self.y = y
        }

        var isFinite: Bool { x.isFinite && y.isFinite }
    }

    public var text: String
    public var topLeft: Point
    public var topRight: Point
    public var bottomLeft: Point
    public var bottomRight: Point
    /// Image width over height.
    public var aspect: Double

    var center: Point {
        Point(x: (topLeft.x + topRight.x + bottomLeft.x + bottomRight.x) / 4, y: (topLeft.y + topRight.y + bottomLeft.y + bottomRight.y) / 4)
    }
    var height: Double { hypot(bottomLeft.x - topLeft.x, bottomLeft.y - topLeft.y) }
    var width: Double { hypot(topRight.x - topLeft.x, topRight.y - topLeft.y) }
    var angle: Double { atan2(topRight.y - topLeft.y, topRight.x - topLeft.x) }

    public init(text: String, topLeft: Point, topRight: Point, bottomLeft: Point, bottomRight: Point, aspect: Double = 1) {
        self.text = text
        self.topLeft = topLeft
        self.topRight = topRight
        self.bottomLeft = bottomLeft
        self.bottomRight = bottomRight
        self.aspect = aspect
    }

    public init(text: String, x: Double, y: Double, width: Double, height: Double) {
        self.init(
            text: text, topLeft: Point(x: x, y: y), topRight: Point(x: x + width, y: y), bottomLeft: Point(x: x, y: y + height),
            bottomRight: Point(x: x + width, y: y + height))
    }

    /// Text with its four corners in the picture's pixels, clockwise from the text's own top left, as ML Kit gives them. A corner may be
    /// outside the picture. Nil when there's no text or no telling where it is.
    public init?(text: String, corners: [Point], width: Double, height: Double) {
        guard !text.allSatisfy(\.isWhitespace), corners.count == 4, corners.allSatisfy(\.isFinite), width.isFinite, width > 0, height.isFinite,
            height > 0
        else { return nil }
        let at = corners.map { Point(x: $0.x / height, y: $0.y / height) }
        self.init(text: text, topLeft: at[0], topRight: at[1], bottomLeft: at[3], bottomRight: at[2], aspect: width / height)
    }
}

/// Where a piece of text sits, 0–1 of the picture with a top-left origin.
public struct LabelRegion: Hashable, Sendable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }
}

/// One picture's text, a live frame's or a photo's: levelled boxes for the nutrition panel, printed rows for a Supplement Facts panel and
/// the model, and the picture's largest words, which on a package's front are usually its name.
public struct LabelText: Sendable {
    public var boxes: [LabelTextBox]
    /// Top to bottom, with the boxes of each printed row joined left to right ("Calories" … "230" reads "Calories 230").
    public var lines: [String]
    public var headline: String?
    /// Where each piece of text sits, for showing what's being read.
    public var regions: [LabelRegion]

    public init(_ boxes: [TextBox]) {
        self.boxes = Self.level(boxes)
        lines = Self.rows(boxes)
        // Where the text really is: levelling turns every box about the frame's corner, which keeps
        // the rows for the parser but moves the boxes off the text on screen.
        regions = boxes.map { box in
            let xs = [box.topLeft.x, box.topRight.x, box.bottomLeft.x, box.bottomRight.x].map { $0 / box.aspect }
            let ys = [box.topLeft.y, box.topRight.y, box.bottomLeft.y, box.bottomRight.y]
            let (left, right) = (xs.min() ?? 0, xs.max() ?? 0)
            let (top, bottom) = (ys.min() ?? 0, ys.max() ?? 0)
            return LabelRegion(x: left, y: top, width: right - left, height: bottom - top)
        }
        headline = Self.headline(self.boxes)
    }

    /// The nutrition panel in it. Positions read two-column panels; the lines are the fallback for anything else.
    public var nutrition: LabelReading? { NutritionLabel.parse(boxes: boxes) ?? NutritionLabel.parse(lines: lines) }

    // MARK: Which way up

    private static let keywords = Pattern("calor|total fat|protein|carb|sodium|serving|vitamin|supplement facts", ignoringCase: true)

    /// How many of the pieces have a label's own words in them.
    public var labelWords: Int { boxes.filter { Self.keywords.test($0.text) }.count }

    /// With this many of them a picture is the right way up.
    public static let enoughWords = 4

    /// The turn of a picture that reads most like a label: a label photographed sideways is read again turned each way.
    public struct BestTurn: Sendable {
        /// What the best turn so far reads.
        public private(set) var text = LabelText([])
        private var words = -1

        public init() {}

        /// Takes what the picture reads turned this many degrees clockwise, 0 first. The turn to read next, or nil when that's settled.
        public mutating func add(_ text: LabelText, turned: Int) -> Int? {
            let found = text.labelWords
            if found > words { (self.text, words) = (text, found) }
            if words >= LabelText.enoughWords { return nil }
            return switch turned {
            case 0: 90
            case 90: 270
            default: nil
            }
        }
    }

    // MARK: Rows

    struct Placed {
        var text: String
        var x: Double
        var y: Double
        var width: Double
        var height: Double
        var left: Double { x - width / 2 }
        var right: Double { x + width / 2 }
    }

    /// Box centres with the photo's tilt taken out, using the median angle of the boxes' own lines.
    static func levelled(_ boxes: [TextBox]) -> [Placed] {
        let long = boxes.filter { $0.width > 2 * $0.height }.map(\.angle).sorted()
        let tilt = long.isEmpty ? 0 : long[long.count / 2]
        let (sine, cosine) = (sin(-tilt), cos(-tilt))
        return boxes.map { box in
            let center = box.center
            return Placed(
                text: box.text, x: center.x * cosine - center.y * sine, y: center.x * sine + center.y * cosine, width: box.width,
                height: max(box.height, 1e-4))
        }
    }

    /// Levelled boxes as the nutrition parser takes them: 0–1 of the image, top-left origin.
    static func level(_ boxes: [TextBox]) -> [LabelTextBox] {
        zip(boxes, levelled(boxes)).map { box, placed in
            LabelTextBox(
                text: placed.text, x: placed.left / box.aspect, y: placed.y - placed.height / 2, width: placed.width / box.aspect,
                height: placed.height)
        }
    }

    /// Boxes grouped into printed rows: levelled, then boxes whose centres sit within half a line
    /// of each other share a row.
    static func rows(_ boxes: [TextBox]) -> [String] {
        let placed = levelled(boxes).sorted { $0.y < $1.y }
        var rows: [[Placed]] = []
        for box in placed {
            if let row = rows.last {
                let y = row.map(\.y).reduce(0, +) / Double(row.count)
                let height = row.map(\.height).min() ?? box.height
                // Boxes that overlap side by side are stacked lines, not one row.
                let overlaps = row.contains {
                    min($0.right, box.right) - max($0.left, box.left) > 0.5 * min($0.right - $0.left, box.right - box.left)
                }
                if abs(box.y - y) < 0.5 * min(height, box.height) && !overlaps {
                    rows[rows.count - 1].append(box)
                    continue
                }
            }
            rows.append([box])
        }
        return rows.map { $0.sorted { $0.x < $1.x }.map(\.text).joined(separator: " ") }
    }

    // MARK: A line of words

    /// How wide a gap between two words, in heights of their line, makes them two pieces of text.
    static let widestGap = 1.5

    /// A line's words as one piece of text, or as several where a gap says so. ML Kit gives words, and can run "Total Fat 8g", its "10%" and
    /// the next column's "Sugars 12g" into one line, where the parser wouldn't know the sugars. Vision's pieces come cut there already.
    public static func boxes(words: [TextBox]) -> [TextBox] {
        guard let first = words.first, words.count > 1 else { return words }
        // The way the line runs, by its longest words most: a short one's corners say little of it.
        var (dx, dy) = (0.0, 0.0)
        for word in words {
            dx += word.topRight.x - word.topLeft.x + word.bottomRight.x - word.bottomLeft.x
            dy += word.topRight.y - word.topLeft.y + word.bottomRight.y - word.bottomLeft.y
        }
        let length = hypot(dx, dy)
        guard length > 0 else { return words }
        let (ux, uy) = (dx / length, dy / length)
        // Each word along the line and across it.
        struct Span {
            var text: String
            var start: Double
            var end: Double
            var top: Double
            var bottom: Double
        }
        let spans = words.map { word in
            let corners = [word.topLeft, word.topRight, word.bottomLeft, word.bottomRight]
            let (along, across) = (corners.map { $0.x * ux + $0.y * uy }, corners.map { $0.y * ux - $0.x * uy })
            return Span(text: word.text, start: along.min() ?? 0, end: along.max() ?? 0, top: across.min() ?? 0, bottom: across.max() ?? 0)
        }.sorted { $0.start < $1.start }
        let height = spans.map { $0.bottom - $0.top }.max() ?? 0
        var pieces: [Span] = []
        for span in spans {
            guard let last = pieces.last, span.start - last.end <= widestGap * height else {
                pieces.append(span)
                continue
            }
            pieces[pieces.count - 1] = Span(
                text: "\(last.text) \(span.text)", start: last.start, end: max(last.end, span.end), top: min(last.top, span.top),
                bottom: max(last.bottom, span.bottom))
        }
        let point = { (along: Double, across: Double) in TextBox.Point(x: along * ux - across * uy, y: along * uy + across * ux) }
        return pieces.map { piece in
            TextBox(
                text: piece.text, topLeft: point(piece.start, piece.top), topRight: point(piece.end, piece.top),
                bottomLeft: point(piece.start, piece.bottom), bottomRight: point(piece.end, piece.bottom), aspect: first.aspect)
        }
    }

    // MARK: The front

    private static let panelWords = Pattern(
        "nutrition|facts|serving|calories|daily value|total fat|protein|carb|sodium|sugar|fiber|ingredients|amount per|contains|net wt|vitamin",
        ignoringCase: true)

    /// The tallest text with a few letters that isn't a panel's or a claim's, when it stands out.
    static func headline(_ boxes: [LabelTextBox]) -> String? {
        let words = boxes.filter { box in
            box.text.unicodeScalars.filter(CharacterSet.letters.contains).count >= 3
                && !panelWords.test(box.text.lowercased()) && box.text.filter(\.isNumber).count <= 2
        }
        guard let tallest = words.max(by: { $0.height < $1.height }) else { return nil }
        let heights = boxes.map(\.height).sorted()
        let median = heights[heights.count / 2]
        guard tallest.height >= 1.5 * median else { return nil }
        let text = tallest.text.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        return text.isEmpty ? nil : String(text.prefix(60))
    }
}
