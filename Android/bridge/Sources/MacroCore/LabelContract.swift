import Foundation

// A label read from a photo or by a scan, and the food that's made of it, as Kotlin receives them. The mirror of `:macro:shared`'s
// `LabelContract.kt`, held to it as `MacroContract.swift` is, by the same rules. What's read and what's typed is the page's until it's saved:
// Swift keeps nothing of it, and an answer has all it takes to go on from it, also when the app was ended meanwhile.

// MARK: - What was read

/// A photo of a label, as what a recogniser reads in it.
struct MacroLabelPicture: Codable, Equatable {
    /// A `PackageScan.Kind` raw value: a "food" has Nutrition Facts, and a "supplement" Supplement Facts.
    var kind: String
    /// The package's, which is kept with what's made of the label: the one that nothing knew, or the one the camera had seen.
    var barcode: String?
    /// How the picture reads upright, and then turned as far as an answer has asked for (`MacroLabelOpened.turn`), in that order.
    var turns: [MacroLabelTurn]
    /// The phone's decimal mark, which the fields open with.
    var mark: String
}

/// What the picture reads turned this many degrees clockwise: 0, 90 or 270.
struct MacroLabelTurn: Codable, Equatable {
    var turned: Int
    /// The picture's size in pixels, turned as it is.
    var width: Int
    var height: Int
    var lines: [MacroReadLine]
}

/// What was read, to be looked at before it's kept: one of the three, or none, when there's no label in it.
struct MacroLabelOpened: Codable, Equatable {
    /// The picture isn't the right way up: read it again turned this far, and send that along with the turns so far.
    var turn: Int?
    /// Of a food.
    var review: MacroLabelReview?
    /// Of a bottle: the editor, filled in.
    var supplement: MacroSupplementEditor?
}

/// A food's label as it was read, per serving, to go on from.
struct MacroLabelReading: Codable, Equatable {
    /// The measure as the label has it: "2/3 cup".
    var servingLabel: String?
    var servingGrams: Double?
    var servingMilliliters: Double?
    /// By key, in each nutrient's own unit. Of calories, protein, carbs and fat, one that wasn't read is 0 here and among the `missing`.
    var amounts: [String: Double]
    /// Whether the calories were worked out from the rest.
    var estimatedCalories: Bool
    /// `LabelReading.Warning` raw values.
    var warnings: [String]
    var missing: [String]
}

// MARK: - The review

/// A food on its way from its label. The page keeps it, sends it with what's typed by now, and gets it back.
struct MacroLabelDraft: Codable, Equatable {
    /// The food's, made as the review opens: however often it's saved, and also when the app was ended meanwhile, it's one food.
    var id: String
    var reading: MacroLabelReading
    var barcode: String?
    /// The fields, with the decimal mark they're written with.
    var typed: MacroFoodTyped
}

/// The review as it opens, and what's to be said of what's typed in it.
struct MacroLabelReview: Codable, Equatable {
    var draft: MacroLabelDraft
    /// What the numbers are per. Nil for a serving of which the label doesn't say how much it is.
    var per: MacroReadServing?
    var notes: [MacroLabelNote]
    /// The numbers typed that aren't numbers, each a `MacroFoodField` raw value, in the fields' order.
    var refused: [String]
    var canSave: Bool
}

/// Something to look at again, in the order to say it.
struct MacroLabelNote: Codable, Equatable {
    /// A `MacroLabelNoteKind` raw value.
    var kind: String
    /// For "unread": which of the numbers, by key.
    var values: [String]
}

/// Kotlin's names for them are `MacroLabelNoteKinds`.
enum MacroLabelNoteKind: String, CaseIterable {
    /// These weren't read, and are to be filled in.
    case unread
    /// The calories were worked out from the macros.
    case estimated
    /// The calories don't add up from the macros.
    case dontAddUp
    /// A part is more than its total, like sugars over carbs.
    case partOverTotal
    /// The one that's always there: check the numbers against the label.
    case check
}

/// The review with what's typed by now.
struct MacroLabelCheck: Codable, Equatable {
    var draft: MacroLabelDraft
    /// The phone's decimal mark, as it is now. A draft with another has its numbers written anew.
    var mark: String
}

// MARK: - The save

struct MacroLabelSave: Codable, Equatable {
    var action: String
    var draft: MacroLabelDraft
}

struct MacroLabelSaved: Codable, Equatable {
    /// "saved", "nothing" for a food that's stored just so already, or "notSaved".
    var receipt: MacroReceipt
    /// The food, to open the amount on. Nil when it wasn't saved.
    var food: String?
    /// For "notSaved": what's typed that isn't a number, as in a review. With none it's the store that didn't take it, or there's no name or
    /// no calories.
    var refused: [String]
}
