import BridgeSupport
import FoodDatabase
import Foundation
import SystemCore

// A package read as it's filmed. What a picture's text says, when it's to be believed and what to do next are FoodDatabase's (`PackageScan`);
// here is what's between that and the camera's page. Pictures don't come here, and nothing that was read is written anywhere or logged.

/// A scan as it goes. It's in memory alone: when the app is ended the page starts another.
struct RunningScan {
    let id: UUID
    /// The id of the food or the supplement that's made of it, and never the scan's own: once Swift has let a scan go, the page's next picture
    /// starts another under the id it had, and what that one reads would be saved over the first.
    let made = UUID()
    /// A camera's reader can have one picture's barcode wrong, so it takes two that agree. An iPhone's says a code only once it's sure.
    var package: PackageScan
    /// Of the new barcode: which catalogs could have known it and weren't there to ask.
    var missing: [String] = []
    /// What it has ended with.
    var found: MacroBarcodeAnswer?

    init(id: UUID, kind: PackageScan.Kind) {
        self.id = id
        package = PackageScan(kind: kind, agreeing: 2)
    }

    /// The barcode to look up now, of one that was seen. A new one isn't asked about again, but while something that may know it wasn't there
    /// to ask: that can have come meanwhile, and nobody should fill in by hand what's known.
    mutating func asks(_ code: String) -> String? {
        if let digits = package.sees(code) { return digits }
        guard !package.finished, !missing.isEmpty, let new = package.newBarcode, Barcode.digits(in: code) == new else { return nil }
        return new
    }

    mutating func take(_ answer: MacroBarcodeAnswer) {
        switch MacroBarcodeMeaning(rawValue: answer.meaning) {
        case .food, .supplement:
            found = answer
            package.end()
        case .unknown, .notHereYet:
            package.isUnknown(answer.digits)
            missing = answer.missing
        case .notABarcode, nil: break
        }
    }
}

extension MacroApp {
    /// Takes what one of the camera's pictures reads (a `MacroScanFrame`), and says what the scan has come to, as `BridgeJSON` of a
    /// `MacroScanScreen`. Nothing is saved, and nothing is logged by itself: a food that's found is there to be looked at.
    ///
    /// The pictures come in the order they were taken, one at a time. One that comes while it's paused, or after the scan's end, changes nothing.
    public func scanFrameJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let frame: MacroScanFrame = try Self.decode(requestJSON)
        guard let id = UUID(uuidString: frame.scan), let kind = PackageScan.Kind(rawValue: frame.kind) else {
            throw .invalidRequest("A scan has a UUID, and is of a food or a supplement")
        }
        let codes = frame.codes.map { (value: $0.value, symbology: Barcode.Symbology(rawValue: $0.symbology)) }
        guard codes.allSatisfy({ $0.symbology != nil }) else { throw .invalidRequest("A barcode is of a kind there is") }
        var running = scan.flatMap { $0.id == id ? $0 : nil } ?? RunningScan(id: id, kind: kind)
        guard running.package.kind == kind else { throw .invalidRequest("A scan is of one kind from its start to its end") }
        // Whatever comes of looking a code up, what was read counts.
        defer { scan = running }
        running.package.paused = frame.paused
        if !frame.paused, !running.package.finished {
            let text = LabelText(lines: frame.lines, width: frame.width, height: frame.height)
            running.package.add(text, parsed: PackageScan.parse(text, as: kind))
            for code in codes {
                guard let digits = running.asks(code.value) else { continue }
                running.take(barcode(digits, symbology: code.symbology, for: kind, try records(at: moment), moment))
            }
        }
        return BridgeJSON.string(MacroScanScreen(running))
    }

    /// Ends the scan with what it has read (a `MacroScanEnd`), and opens that for the person to check, as `BridgeJSON` of a
    /// `MacroLabelOpened`. Asked again it's the same. There's nothing in it when nothing was read, when a barcode had ended the scan, and for
    /// one that isn't held any more.
    public func reviewScanJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: MacroScanEnd = try Self.decode(requestJSON)
        let mark = try Self.decimalMark(request.mark)
        guard let running = scan, running.id == UUID(uuidString: request.scan), running.found == nil, running.package.canReview else {
            return BridgeJSON.string(MacroLabelOpened())
        }
        scan?.package.end()
        // However often it's reviewed and saved, it's one food, or one supplement.
        let (id, package) = (running.made, running.package)
        let opened: MacroLabelOpened
        switch package.kind {
        case .food: opened = MacroLabelOpened(review: try review(package.scannedLabel, barcode: package.newBarcode, id: id, mark: mark))
        case .supplement:
            opened = MacroLabelOpened(
                supplement: try package.supplement(id: "custom:\(id.uuidString)").map { facts throws(MacroCoreError) in
                    try editor(on: facts, id: id, mark: mark, moment)
                })
        }
        return BridgeJSON.string(opened)
    }
}

// MARK: - As the page has it

extension LabelText {
    /// The words of a picture, each line of them cut where it runs into the next column. A word that's nowhere is left out: which number
    /// belongs to which nutrient goes by where they stand.
    init(lines: [MacroReadLine], width: Int, height: Int) {
        self.init(
            lines.flatMap { line in
                LabelText.boxes(
                    words: line.words.compactMap { word in
                        guard word.corners.count == 8 else { return nil }
                        let corners = stride(from: 0, to: 8, by: 2).map { TextBox.Point(x: word.corners[$0], y: word.corners[$0 + 1]) }
                        return TextBox(text: word.text, corners: corners, width: Double(width), height: Double(height))
                    })
            })
    }
}

extension MacroScanScreen {
    /// The most of a supplement's lines that the card has.
    static let mostLines = 6

    init(_ running: RunningScan) {
        let package = running.package
        let isFood = package.kind == .food
        let label = package.label
        let read = LiveLabel.secondary.filter { label.value($0).value != nil }
        let shown = Set(LiveLabel.core + LiveLabel.secondary)
        let lines = isFood ? [] : package.supplementLabel.readLines
        self.init(
            scan: running.id.uuidString, hint: MacroScanHint(package.hint), name: package.name, newBarcode: package.newBarcode,
            missing: running.missing, panelSeen: package.panelSeen, isReading: package.isReading, ready: package.ready,
            canReview: package.canReview, sure: package.lockedCount,
            serving: MacroReadServing(label: label.serving.label, grams: label.serving.grams, milliliters: label.serving.milliliters),
            core: isFood ? LiveLabel.core.map { MacroReadValue($0, label.value($0)) } : [], others: read.map { MacroReadValue($0, label.value($0)) },
            more: label.keys.count { !shown.contains($0) },
            supplementLines: lines.suffix(Self.mostLines).map { line in
                MacroReadSupplementLine(
                    name: line.ingredient.name, amount: MacroQuantity(value: line.ingredient.amount ?? 0, unit: line.ingredient.unit),
                    sure: line.locked)
            }, linesAbove: max(0, lines.count - Self.mostLines), found: running.found)
    }
}

extension MacroScanHint {
    init(_ hint: PackageScan.Hint) {
        let (kind, values): (MacroScanHintKind, [String]) =
            switch hint {
            case .point: (.point, [])
            case .closer: (.closer, [])
            case .newBarcode: (.newBarcode, [])
            case .stillReading(let keys): (.stillReading, keys)
            case .downThePanel: (.downThePanel, [])
            case .ready: (.ready, [])
            case .readyExcept(let keys): (.readyExcept, keys)
            case .readyForMoreLines: (.readyForMoreLines, [])
            }
        self.init(kind: kind.rawValue, values: values)
    }
}

extension MacroReadServing {
    /// By weight, else by volume. Nil when there's nothing of it.
    init?(label: String?, grams: Double?, milliliters: Double?) {
        let amount = grams.map { MacroQuantity(value: $0, unit: "g") } ?? milliliters.map { MacroQuantity(value: $0, unit: "ml") }
        guard label != nil || amount != nil else { return nil }
        self.init(label: label, amount: amount)
    }
}

extension MacroReadValue {
    init(_ key: String, _ value: LiveValue) {
        let unit = key == "kcal" ? "kcal" : key == "sodium" ? "mg" : "g"
        self.init(key: key, amount: value.value.map { MacroQuantity(value: $0, unit: unit) }, sure: value.isLocked)
    }
}
