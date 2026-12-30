import Foundation

// What a barcode turns out to be, and what a scan has read of a package, as Kotlin receives them. The mirror of `:macro:shared`'s
// `ScanContract.kt`, held to it as `MacroContract.swift` is, by the same rules.

/// A barcode somebody typed.
struct MacroBarcodeAsk: Codable, Equatable {
    var typed: String
    /// What's being logged or added, a `PackageScan.Kind` raw value: a "food" can turn out to be a supplement, and a "supplement" is one or
    /// nothing. Kotlin's names for them are `MacroPackageKinds`.
    var kind: String
}

struct MacroBarcodeAnswer: Codable, Equatable {
    /// A `MacroBarcodeMeaning` raw value.
    var meaning: String
    /// The code as it's shown, and as a food made from the label keeps it.
    var digits: String
    /// For a "food".
    var food: MacroScannedFood?
    /// For a "supplement".
    var supplement: MacroScannedSupplement?
    /// For "notHereYet": the `MacroCatalogName`s of those that could have known it.
    var missing: [String]
}

/// Kotlin's names for them are `MacroBarcodeMeanings`.
enum MacroBarcodeMeaning: String, CaseIterable {
    case food, supplement
    /// Everything that could know the code was asked, and nothing does.
    case unknown
    /// Nothing that's here knows it, and one that isn't, or that couldn't be read just now, may.
    case notHereYet
    /// No product has such a number: there are too many digits or too few, or the last one doesn't fit the others.
    case notABarcode
}

/// A food that was found. Its name, its numbers and its usual amount are the amount's (`MacroAmountRequest.food`), which the card asks for.
struct MacroScannedFood: Codable, Equatable {
    var id: String
    /// Nil when there's none, or the name says the same.
    var brand: String?
    /// Whether it's one of the person's foods.
    var loggedBefore: Bool
}

/// A supplement that was found: one of the person's, or a label that isn't in their stack yet.
struct MacroScannedSupplement: Codable, Equatable {
    /// Its id in the stack. Nil for a label.
    var stack: String?
    /// The label's id, "dsld:12345". Nil for one of the person's.
    var label: String?
    var name: String
    var brand: String?
    /// A `SupplementForm` raw value, for its picture.
    var form: String
    /// When it's taken, as the stack has it, of a paused one too. Empty for a label.
    var schedule: [MacroSchedule]
    /// Whether it's paused, which is said in place of when it's taken.
    var paused: Bool
    /// What "Take … now" takes (`MacroExtraRequest`). Nil for a label, which is added to the stack first, and while it's paused.
    var take: MacroServing?
}

// MARK: - A scan

/// What a recogniser reads in one of the camera's pictures. The picture itself stays where it was taken.
struct MacroScanFrame: Codable, Equatable {
    /// A UUID, made as the scanner opens. Swift holds one scan, the latest: a frame of another starts anew. The page makes a new one each time
    /// the scanner comes back to the front after a review, and never keeps it in saved state: a scan that has ended takes nothing more, and its
    /// review is the first package's again.
    var scan: String
    /// As `MacroBarcodeAsk.kind`.
    var kind: String
    /// Whether a photo is being framed meanwhile. Nothing that's seen then counts, or is looked up.
    var paused: Bool
    /// The size of the picture in pixels, the right way up.
    var width: Int
    var height: Int
    var lines: [MacroReadLine]
    var codes: [MacroReadCode]
}

/// A line of text as the recogniser has it, which can run over two columns.
struct MacroReadLine: Codable, Equatable {
    var words: [MacroReadWord]
}

struct MacroReadWord: Codable, Equatable {
    var text: String
    /// The x and the y of its four corners, in pixels, clockwise from the text's own top left. A word without them is left out.
    var corners: [Double]
}

/// A barcode in the picture.
struct MacroReadCode: Codable, Equatable {
    var value: String
    /// A `MacroSymbology` raw value.
    var symbology: String
}

/// What kind of barcode the scanner says it is: an 8-digit one can be two products', by which it is. Kotlin's names for them are
/// `MacroSymbologies`.
enum MacroSymbology: String, CaseIterable {
    case ean8, ean13, upcA, upcE, itf14, other
}

/// What the scan has read so far, and the one thing to do next.
struct MacroScanScreen: Codable, Equatable {
    var scan: String
    var hint: MacroScanHint
    /// What the package's front calls it, or nil.
    var name: String?
    /// A barcode that was seen and that nothing here knows. It's kept with what's made of the label.
    var newBarcode: String?
    /// For a `newBarcode` that may not be new: the `MacroCatalogName`s of those that could have known it and aren't here, or couldn't be read.
    var missing: [String]
    /// Whether the panel has been in view.
    var panelSeen: Bool
    /// Whether there's a card to show, of the panel or for the new barcode.
    var isReading: Bool
    /// Whether enough is sure for a food, or a supplement.
    var ready: Bool
    /// Whether there's something to review.
    var canReview: Bool
    /// How many values are sure. One more is one to feel.
    var sure: Int
    var serving: MacroReadServing?
    /// Calories, fat, carbs and protein, in the panel's order. Empty for a supplement.
    var core: [MacroReadValue]
    /// Saturated fat, sodium, fiber and sugar, those that have been read.
    var others: [MacroReadValue]
    /// How many more nutrients have been read.
    var more: Int
    /// A supplement's last lines, in the label's order, and how many there are above them.
    var supplementLines: [MacroReadSupplementLine]
    var linesAbove: Int
    /// What the scan has ended with: a "food" or a "supplement" whose barcode was seen.
    var found: MacroBarcodeAnswer?
}

/// The one thing to do next.
struct MacroScanHint: Codable, Equatable {
    /// A `MacroScanHintKind` raw value.
    var kind: String
    /// For "stillReading" and "readyExcept": which values, by key.
    var values: [String]
}

/// Kotlin's names for them are `MacroScanHints`.
enum MacroScanHintKind: String, CaseIterable {
    /// Nothing read yet: point at the barcode or the panel.
    case point
    /// A while without a panel: get closer.
    case closer
    /// The barcode isn't known: now the panel.
    case newBarcode
    /// Of calories, fat, carbs and protein, these are still to be read.
    case stillReading
    /// A Supplement Facts panel, line by line.
    case downThePanel
    /// All of it's there.
    case ready
    /// Enough to review, with these still to be had.
    case readyExcept
    /// Enough of a Supplement Facts panel, which may have more lines.
    case readyForMoreLines
}

/// A serving as it's printed: "2/3 cup", 55 g, or the one of them that was read.
struct MacroReadServing: Codable, Equatable {
    var label: String?
    var amount: MacroQuantity?
}

/// A line of Nutrition Facts.
struct MacroReadValue: Codable, Equatable {
    /// "kcal", "fat", "saturatedFat"…
    var key: String
    /// Nil until it has been read.
    var amount: MacroQuantity?
    /// Whether two pictures agreed on it, and most of those that have it.
    var sure: Bool
}

/// A line of Supplement Facts.
struct MacroReadSupplementLine: Codable, Equatable {
    var name: String
    var amount: MacroQuantity
    var sure: Bool
}

/// Review: the scan ends, with what it has read.
struct MacroScanEnd: Codable, Equatable {
    var scan: String
    /// The phone's decimal mark, which the fields open with.
    var mark: String
}
