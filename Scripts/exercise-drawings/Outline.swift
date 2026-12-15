// Reads a one-path SVG into a CGPath, cuts and re-poses pieces of it, and writes one clean path back.
import CoreGraphics
import Foundation

typealias Point = (CGFloat, CGFloat)

let folder = URL(filePath: #filePath).deletingLastPathComponent()

/// One of the set's drawings, from `source`: its fill rule evened out and the tracing's specks dropped.
func source(_ name: String, speck: CGFloat = 5) -> CGPath {
    let svg = try! String(contentsOf: folder.appending(path: "source/\(name).svg"), encoding: .utf8)
    let path = CGMutablePath()
    for match in svg.matches(of: #/<path[^>]*\sd="([^"]*)"/#) { path.addPath(parse(String(match.1))) }
    return path.normalized(using: .evenOdd).withoutSpecks(speck)
}

/// An SVG path's data as a path.
func parse(_ data: String) -> CGPath {
    let path = CGMutablePath()
    let text = Array(data.utf8)
    var at = 0
    var current = CGPoint.zero
    var start = CGPoint.zero
    var control = CGPoint.zero
    var command: UInt8 = 0
    var last: UInt8 = 0

    func skipSeparators() { while at < text.count, [32, 44, 10, 9, 13].contains(text[at]) { at += 1 } }
    func number() -> CGFloat {
        skipSeparators()
        let begin = at
        if text[at] == 45 || text[at] == 43 { at += 1 }
        var dot = false
        while at < text.count {
            if (48...57).contains(text[at]) {
                at += 1
            } else if text[at] == 46, !dot {
                dot = true
                at += 1
            } else if text[at] == 101 || text[at] == 69 {
                at += 1
                if text[at] == 45 || text[at] == 43 { at += 1 }
            } else {
                break
            }
        }
        return CGFloat(Double(String(decoding: text[begin..<at], as: UTF8.self))!)
    }

    /// An arc's flag: one digit, which the next number may follow with nothing between.
    func flag() -> Bool {
        skipSeparators()
        at += 1
        return text[at - 1] == UInt8(ascii: "1")
    }

    while true {
        skipSeparators()
        if at >= text.count { break }
        if (65...90).contains(text[at]) || (97...122).contains(text[at]) {
            command = text[at]
            at += 1
        } else if command == UInt8(ascii: "M") {
            command = UInt8(ascii: "L")
        } else if command == UInt8(ascii: "m") {
            command = UInt8(ascii: "l")
        }
        let relative = command >= 97
        let origin = relative ? current : .zero
        func point() -> CGPoint {
            let x = number()
            let y = number()
            return CGPoint(x: origin.x + x, y: origin.y + y)
        }
        /// The last curve's control point mirrored, for the shorthand curves.
        func mirrored(after commands: String) -> CGPoint {
            commands.utf8.contains(last) ? CGPoint(x: 2 * current.x - control.x, y: 2 * current.y - control.y) : current
        }
        let kind = command & 0xDF
        switch Character(UnicodeScalar(kind)) {
        case "M":
            current = point()
            start = current
            path.move(to: current)
        case "L":
            current = point()
            path.addLine(to: current)
        case "H":
            current.x = number() + origin.x
            path.addLine(to: current)
        case "V":
            current.y = number() + origin.y
            path.addLine(to: current)
        case "C", "S":
            let first = kind == UInt8(ascii: "C") ? point() : mirrored(after: "CS")
            control = point()
            current = point()
            path.addCurve(to: current, control1: first, control2: control)
        case "Q", "T":
            control = kind == UInt8(ascii: "Q") ? point() : mirrored(after: "QT")
            current = point()
            path.addQuadCurve(to: current, control: control)
        case "A":
            let radii = CGSize(width: number(), height: number())
            let turn = number() * .pi / 180
            let large = flag()
            let sweep = flag()
            let to = point()
            path.addArc(from: current, to: to, radii: radii, turn: turn, large: large, sweep: sweep)
            current = to
        case "Z":
            path.closeSubpath()
            current = start
        default: fatalError("No support for the path command \(Character(UnicodeScalar(command)))")
        }
        last = kind
    }
    return path
}

extension CGMutablePath {
    /// An SVG arc: part of an ellipse between two points, worked out as a circle's on a page squashed to fit.
    func addArc(from: CGPoint, to: CGPoint, radii: CGSize, turn: CGFloat, large: Bool, sweep: Bool) {
        guard from != to, radii.width > 0, radii.height > 0 else { return addLine(to: to) }
        let squash = CGAffineTransform(rotationAngle: turn).scaledBy(x: radii.width, y: radii.height)
        let a = from.applying(squash.inverted())
        let b = to.applying(squash.inverted())
        let half = hypot(b.x - a.x, b.y - a.y) / 2
        // Radii too small to reach are grown until they do.
        let radius = max(1, half)
        let height = (radius * radius - half * half).squareRoot() * (large == sweep ? -1 : 1)
        let center = CGPoint(
            x: (a.x + b.x) / 2 - (b.y - a.y) / (2 * half) * height, y: (a.y + b.y) / 2 + (b.x - a.x) / (2 * half) * height)
        addArc(
            center: center, radius: radius, startAngle: atan2(a.y - center.y, a.x - center.x), endAngle: atan2(b.y - center.y, b.x - center.x),
            clockwise: !sweep, transform: squash)
    }
}

// MARK: Shapes

/// A closed shape through these points, its corners sharp or smoothed.
func area(_ points: [Point], smooth: Bool = false) -> CGPath {
    let points = points.map { CGPoint(x: $0.0, y: $0.1) }
    if smooth { return curve(points, closed: true) }
    let path = CGMutablePath()
    path.addLines(between: points)
    path.closeSubpath()
    return path
}

/// A smooth curve through every point.
func curve(_ points: [CGPoint], closed: Bool = false) -> CGPath {
    let path = CGMutablePath()
    let count = points.count
    path.move(to: points[0])
    for i in 0..<(closed ? count : count - 1) {
        let before = closed ? points[(i + count - 1) % count] : points[max(0, i - 1)]
        let from = points[i]
        let to = points[(i + 1) % count]
        let after = closed ? points[(i + 2) % count] : points[min(count - 1, i + 2)]
        path.addCurve(
            to: to, control1: CGPoint(x: from.x + (to.x - before.x) / 6, y: from.y + (to.y - before.y) / 6),
            control2: CGPoint(x: to.x - (after.x - from.x) / 6, y: to.y - (after.y - from.y) / 6))
    }
    if closed { path.closeSubpath() }
    return path
}

/// A drawn line, as the shape of its ink.
func line(_ points: [Point], _ width: CGFloat = 4.4, smooth: Bool = true) -> CGPath {
    let points = points.map { CGPoint(x: $0.0, y: $0.1) }
    if smooth { return edge(curve(points), width) }
    let path = CGMutablePath()
    path.addLines(between: points)
    return edge(path, width)
}

/// A shape's outline, as the shape of its ink.
func edge(_ path: CGPath, _ width: CGFloat = 4.2) -> CGPath {
    path.copy(strokingWithWidth: width, lineCap: .round, lineJoin: .round, miterLimit: 4).normalized(using: .winding)
}

/// A short muscle or cloth line: thick in the middle, nothing at its ends.
func flick(_ from: Point, _ middle: Point, _ to: Point, _ width: CGFloat = 3.4) -> CGPath {
    let length = hypot(to.0 - from.0, to.1 - from.1)
    let normal = ((to.1 - from.1) / length * width, -(to.0 - from.0) / length * width)
    let control = (2 * middle.0 - (from.0 + to.0) / 2, 2 * middle.1 - (from.1 + to.1) / 2)
    let path = CGMutablePath()
    path.move(to: CGPoint(x: from.0, y: from.1))
    path.addQuadCurve(to: CGPoint(x: to.0, y: to.1), control: CGPoint(x: control.0 + normal.0, y: control.1 + normal.1))
    path.addQuadCurve(to: CGPoint(x: from.0, y: from.1), control: CGPoint(x: control.0 - normal.0, y: control.1 - normal.1))
    path.closeSubpath()
    return path.normalized(using: .winding)
}

/// A limb between two joints: at each step along it, how far the skin is to the left and to the right.
func limb(_ from: Point, _ to: Point, _ widths: [(CGFloat, CGFloat, CGFloat)]) -> CGPath {
    let along = (to.0 - from.0, to.1 - from.1)
    let length = hypot(along.0, along.1)
    func skin(_ step: CGFloat, _ out: CGFloat) -> CGPoint {
        CGPoint(x: from.0 + along.0 * step + along.1 / length * out, y: from.1 + along.1 * step - along.0 / length * out)
    }
    return curve(widths.map { skin($0.0, $0.1) } + widths.reversed().map { skin($0.0, -$0.2) }, closed: true).normalized(using: .winding)
}

/// An open hand, palm out with its fingers up: the wrist's middle at `wrist`, the thumb on the right unless flipped.
func hand(_ wrist: Point, tilt: CGFloat, flip: Bool, size: CGFloat) -> (lines: CGPath, body: CGPath) {
    let outline: [Point] = [
        (-9, 2), (-10, -8), (-12, -18), (-12.5, -30), (-10.5, -36), (-7.5, -34.5), (-6, -40), (-2, -41.5), (0.5, -39), (3.5, -42), (7, -39.5),
        (8, -33), (8.5, -25), (9.5, -19), (14, -24), (18, -26), (19, -22.5), (15.5, -14), (11, -6), (9, 2),
    ]
    let lines = line(outline, 4).plus(line([(-6.4, -32), (-5.4, -21)], 1.9)).plus(line([(0.6, -35), (0.8, -21)], 1.9))
        .plus(line([(5, -19), (9, -11)], 1.9))
    let place: (CGPath) -> CGPath = { $0.turn(tilt, at: (0, 0), move: wrist, scale: (flip ? -size : size, size)) }
    return (place(lines), place(area(outline, smooth: true)))
}

/// A bare foot from in front and above: its ankle at `ankle`, its toes down the page.
func foot(_ ankle: Point, turn: CGFloat, flip: Bool) -> (skin: CGPath, lines: CGPath) {
    let outline: [Point] = [
        (-10.5, -10), (-11, 2), (-13, 12), (-17, 26), (-17.5, 36), (-12, 41.5), (-3, 43), (6, 42), (12, 38.5), (13, 31), (11, 17), (11.5, 5),
        (10.5, -10),
    ]
    let toes = line([(-11, 33), (-9.5, 39)], 1.8).plus(line([(-5.5, 34.5), (-4.5, 40.5)], 1.8)).plus(line([(0, 34.5), (0.6, 40.5)], 1.8))
        .plus(line([(5, 32.5), (6, 39)], 1.8))
    let tendons = flick((-7, 2), (-9, 7), (-8, 13), 2.6).plus(flick((5, 0), (3, 9), (4, 20), 2.4))
    let place: (CGPath) -> CGPath = { $0.turn(turn, at: (0, 0), move: ankle, scale: (flip ? -0.98 : 0.98, 0.98)) }
    return (place(area(outline, smooth: true)).normalized(using: .winding), place(toes.plus(tendons)))
}

// MARK: Cutting and joining

extension CGPath {
    func keep(_ other: CGPath) -> CGPath { intersection(other, using: .winding) }
    func cut(_ other: CGPath) -> CGPath { subtracting(other, using: .winding) }
    func plus(_ other: CGPath) -> CGPath { union(other, using: .winding) }

    /// Puts a shape in front of the drawing: its inside hides what's behind, and its edge is drawn.
    func front(_ shape: CGPath) -> CGPath { cut(shape).plus(edge(shape)) }

    /// Turned about a point (clockwise, in degrees), scaled from it, then moved.
    func turn(_ degrees: CGFloat, at center: Point, move: Point = (0, 0), scale: Point = (1, 1)) -> CGPath {
        var transform = CGAffineTransform(translationX: center.0 + move.0, y: center.1 + move.1).rotated(by: degrees * .pi / 180)
            .scaledBy(x: scale.0, y: scale.1).translatedBy(x: -center.0, y: -center.1)
        return copy(using: &transform)!
    }

    func moved(_ x: CGFloat, _ y: CGFloat) -> CGPath { turn(0, at: (0, 0), move: (x, y)) }

    /// Everything inside the outer lines, to hide what's behind it.
    var solid: CGPath {
        pieces.reduce(CGMutablePath()) { $0.union($1.normalized(using: .winding), using: .winding) }
    }

    /// Spurs thinner than twice `radius` shaved off, and the rest put back to size.
    func shaved(_ radius: CGFloat) -> CGPath {
        let core = cut(edge(self, 2 * radius))
        return core.plus(edge(core, 2 * radius))
    }

    /// Dots and pinholes smaller than `size` across dropped.
    func withoutSpecks(_ size: CGFloat) -> CGPath {
        let path = CGMutablePath()
        for piece in pieces where hypot(piece.boundingBoxOfPath.width, piece.boundingBoxOfPath.height) > size { path.addPath(piece) }
        return path
    }

    /// Each closed line on its own.
    private var pieces: [CGPath] {
        var pieces: [CGMutablePath] = []
        applyWithBlock { element in
            let points = element.pointee.points
            switch element.pointee.type {
            case .moveToPoint:
                pieces.append(CGMutablePath())
                pieces.last?.move(to: points[0])
            case .addLineToPoint: pieces.last?.addLine(to: points[0])
            case .addQuadCurveToPoint: pieces.last?.addQuadCurve(to: points[1], control: points[0])
            case .addCurveToPoint: pieces.last?.addCurve(to: points[2], control1: points[0], control2: points[1])
            case .closeSubpath: pieces.last?.closeSubpath()
            @unknown default: break
            }
        }
        return pieces
    }

    /// The path's data for an SVG, to a tenth of a point.
    var data: String {
        var data = ""
        func number(_ value: CGFloat) -> String {
            let rounded = (value * 10).rounded() / 10
            return rounded == rounded.rounded() ? "\(Int(rounded))" : "\(rounded)"
        }
        applyWithBlock { element in
            let points = element.pointee.points
            func write(_ command: String, _ count: Int) {
                data += command + (0..<count).map { number(points[$0].x) + " " + number(points[$0].y) }.joined(separator: " ")
            }
            switch element.pointee.type {
            case .moveToPoint: write("M", 1)
            case .addLineToPoint: write("L", 1)
            case .addQuadCurveToPoint: write("Q", 2)
            case .addCurveToPoint: write("C", 3)
            case .closeSubpath: write("Z", 0)
            @unknown default: break
            }
        }
        return data
    }
}

// MARK: The asset catalog

/// Writes an exercise's drawings into Stadig Lift's asset catalog, numbered from 1, cropped to one
/// frame they share so the figure keeps its size and place from step to step.
func write(_ exercise: String, _ drawings: [CGPath]) {
    let drawings = drawings.map { $0.withoutSpecks(6) }
    let frame = drawings.map(\.boundingBoxOfPath).reduce(CGRect.null) { $0.union($1) }.insetBy(dx: -6, dy: -6).integral
    let guides = folder.appending(path: "../../Apps/LiftTrack/iOS/Resources/Assets.xcassets/Guides").standardizedFileURL
    for (index, drawing) in drawings.enumerated() {
        let name = "\(exercise)-\(index + 1)"
        let set = guides.appending(path: "\(name).imageset")
        let size = "width=\"\(Int(frame.width))\" height=\"\(Int(frame.height))\" viewBox=\"0 0 \(Int(frame.width)) \(Int(frame.height))\""
        let svg = "<svg xmlns=\"http://www.w3.org/2000/svg\" \(size)><path d=\"\(drawing.moved(-frame.minX, -frame.minY).data)\"/></svg>\n"
        let contents = """
            {
              "images" : [ { "filename" : "\(name).svg", "idiom" : "universal" } ],
              "info" : { "author" : "xcode", "version" : 1 },
              "properties" : { "preserves-vector-representation" : true, "template-rendering-intent" : "template" }
            }

            """
        try! FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
        try! svg.write(to: set.appending(path: "\(name).svg"), atomically: true, encoding: .utf8)
        try! contents.write(to: set.appending(path: "Contents.json"), atomically: true, encoding: .utf8)
    }
    print("\(exercise): \(drawings.count) drawings, \(Int(frame.width)) by \(Int(frame.height))")
}
