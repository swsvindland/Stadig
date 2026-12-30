import Foundation

// What a barcode turns out to be, as Kotlin receives it. The mirror of `:macro:shared`'s `ScanContract.kt`, held to it as
// `MacroContract.swift` is, by the same rules.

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
