import Foundation
import SystemCore

/// A package read as it's filmed: every frame's text merged into one panel, its barcode when one was seen, and its name from its front.
/// It says what's been read and what to do next; the words for that are the app's, and so is looking a barcode up.
public struct PackageScan: Sendable {
    public enum Kind: String, Sendable { case food, supplement }

    /// What one frame's text says, worked out before it's merged and away from the main thread: a panel is a couple of dozen patterns over
    /// every box, five times a second.
    public enum Parsed: Sendable {
        case food(LabelFrame)
        case supplement(SupplementFacts?)
    }

    /// The one thing to do next.
    public enum Hint: Hashable, Sendable {
        /// Nothing read yet: point at the barcode or the panel.
        case point
        /// A while without a panel: get closer.
        case closer
        /// The barcode isn't known: now the panel.
        case newBarcode
        /// What's still to be read of calories, fat, carbs and protein, by key.
        case stillReading([String])
        /// A Supplement Facts panel, line by line.
        case downThePanel
        /// All of it's there.
        case ready
        /// Enough to review, with these lines still to be had.
        case readyExcept([String])
        /// Enough of a Supplement Facts panel, which may have more lines.
        case readyForMoreLines
    }

    public let kind: Kind
    /// How many frames must have a barcode before it's asked about. An iPhone says a code when it's sure of it, so one is enough there.
    public let agreeing: Int
    public private(set) var label = LiveLabel()
    public private(set) var supplementLabel = LiveSupplementLabel()
    /// A barcode seen that nothing knows; its food is being made from the label.
    public private(set) var newBarcode: String?
    /// Every printed row seen, once, in the order seen: the panel's, and the rest of the package's, for the name.
    public private(set) var panelLines: [String] = []
    public private(set) var otherLines: [String] = []
    public private(set) var finished = false
    /// Held while a photo is being framed: frames already on their way land after it, and a barcode beside the plate isn't to be looked up.
    public var paused = false
    /// The name and brand a model gave the product, once it has checked the text.
    private var checkedName: String?
    private var checkedBrand: String?

    private var seen = Set<String>()
    private var headlines: [String: Int] = [:]
    /// How many frames in a row had each code, by the latest frame with a code in it and by the one before.
    private var codes: [String: Int] = [:]
    private var codesBefore: [String: Int] = [:]
    private var codesFrame: Int?

    public init(kind: Kind, agreeing: Int = 1) {
        self.kind = kind
        self.agreeing = agreeing
    }

    public static func parse(_ text: LabelText, as kind: Kind) -> Parsed {
        switch kind {
        case .food: .food(NutritionLabel.frame(boxes: text.boxes))
        case .supplement: .supplement(SupplementLabel.parse(lines: text.lines))
        }
    }

    // MARK: Frames

    /// A frame's text, with what ``parse(_:as:)`` made of it. Nothing counts while it's paused or once it has ended.
    public mutating func add(_ text: LabelText, parsed: Parsed) {
        guard !finished, !paused else { return }
        if let headline = text.headline { headlines[headline, default: 0] += 1 }
        let panel: Bool
        switch parsed {
        case .food(let frame):
            panel = frame.isPanel
            label.add(frame)
        case .supplement(let facts):
            panel = facts != nil
            supplementLabel.add(facts)
        }
        for line in text.lines where seen.insert(line.lowercased()).inserted {
            if panel {
                if panelLines.count < 200 { panelLines.append(line) }
            } else if otherLines.count < 60 {
                otherLines.append(line)
            }
        }
    }

    /// A barcode in the frame added last: its digits when it's to be looked up now, else nil. The one that's known to be new isn't asked about
    /// again. What the answer was is said with ``isUnknown(_:)`` or ``end()``.
    public mutating func sees(_ code: String) -> String? {
        let digits = code.filter(\.isNumber)
        guard !finished, !paused, Barcode.isValid(digits) else { return nil }
        if codesFrame != frames { (codesBefore, codes, codesFrame) = (codes, [:], frames) }
        let inARow = codes[digits] ?? (codesBefore[digits] ?? 0) + 1
        codes[digits] = inARow
        return inARow >= agreeing && digits != newBarcode ? digits : nil
    }

    /// Nothing knows this barcode, so it's kept for the food the label makes.
    public mutating func isUnknown(_ digits: String) {
        guard !finished else { return }
        newBarcode = digits
    }

    public mutating func end() { finished = true }

    // MARK: A model's check

    /// What a model made of a food's text so far. It takes the place of the last check.
    public mutating func checked(name: String?, brand: String?, values: [String: Double], servingGrams: Double?, servingLabel: String?) {
        label.check(values: values, servingGrams: servingGrams, servingLabel: servingLabel)
        (checkedName, checkedBrand) = (name, brand)
    }

    /// The same of a supplement's.
    public mutating func checked(name: String?, brand: String?, facts: SupplementFacts) {
        supplementLabel.check(facts)
        (checkedName, checkedBrand) = (name, brand)
    }

    public var isChecked: Bool { kind == .food ? label.isChecked : supplementLabel.isChecked }

    // MARK: What's been read

    /// A model's name for the product, else the largest words seen on more than one frame.
    public var name: String? {
        checkedName ?? headlines.filter { $0.value >= 2 }.max { $0.value != $1.value ? $0.value < $1.value : $0.key > $1.key }?.key
    }

    public var ready: Bool { kind == .food ? label.ready : supplementLabel.ready }
    public var lockedCount: Int { kind == .food ? label.lockedCount : supplementLabel.lockedCount }
    public var panelSeen: Bool { kind == .food ? label.panelFrames > 0 : supplementLabel.panelFrames > 0 }
    public var frames: Int { kind == .food ? label.frames : supplementLabel.frames }

    /// Whether there's a label to show being read: from the first sight of a panel or a new barcode to the end, and never while it's paused.
    public var isReading: Bool { !paused && !finished && (panelSeen || newBarcode != nil) }

    public var canReview: Bool { kind == .food ? label.reading != nil : supplementLabel.facts != nil }

    public var hint: Hint {
        guard panelSeen else {
            if newBarcode != nil { return .newBarcode }
            return frames > 12 ? .closer : .point
        }
        if ready {
            guard kind == .food else { return .readyForMoreLines }
            let more = LiveLabel.secondary.filter { !label.value($0).isLocked }
            return more.isEmpty ? .ready : .readyExcept(more)
        }
        guard kind == .food else { return .downThePanel }
        return .stillReading(label.missingCore)
    }

    // MARK: What review is handed

    /// The food's label as read so far, without a reading until a panel has been seen.
    public var scannedLabel: ScannedLabel {
        ScannedLabel(reading: label.reading, lines: panelLines + otherLines, suggestedName: name, brand: checkedBrand)
    }

    /// The bottle as read so far, under an id of the caller's; nil until there's something to show of it.
    public func supplement(id: String) -> SupplementFacts? {
        guard var facts = supplementLabel.facts else { return nil }
        facts.id = id
        facts.name = name ?? ""
        facts.brand = checkedBrand
        if let newBarcode { facts.barcode = Barcode.keys(for: newBarcode).first }
        return facts
    }

    /// The barcode the food of a label's photo is saved with: the one that wasn't found, when the photo was asked for from its page, else one
    /// the camera saw and couldn't find before. Either way it's the package's, so the next scan finds the food.
    public static func labelBarcode(missing: String?, seen: String?) -> String? { missing ?? seen }
}
