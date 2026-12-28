import Foundation

// "Your numbers", a food's name and numbers put right for the amount on screen, and its star, as Kotlin sends and gets them. The rules are
// FoodLogging's (`FoodNumbers`, `FoodSave`).
//
// The words of the notes, of the catalogs and of what's wrong are Kotlin's, from its resources. The answers have a point for their mark, and
// what's typed says which mark it has.

/// A food's name and numbers as they're typed.
struct MacroFoodTyped: Codable, Equatable {
    var name: String
    var brand: String
    var kcal: String
    var protein: String
    var carbs: String
    var fat: String
    /// The decimal mark the numbers are written with: "1,000" is a thousand where that's a point, and one where it's a comma.
    var mark: String
}

/// What the numbers screen asks for as it opens and as somebody types.
struct MacroFoodEditorRequest: Codable, Equatable {
    /// The amount on the sheet under it, with its state and without a key. The numbers are for that much of the food.
    var amount: MacroAmountRequest
    /// What the screen opened with (`MacroFoodEditor.copy`), which the answer has again: a food that's changed somewhere else while somebody
    /// types stays the one they opened, and the save finds that out. Nil as it opens.
    var copy: String?
    /// Nil as it opens.
    var typed: MacroFoodTyped?
}

struct MacroFoodEditorScreen: Codable, Equatable {
    /// Nil when the food has gone: the screen closes.
    var editor: MacroFoodEditor?
}

struct MacroFoodEditor: Codable, Equatable {
    /// Which food it is, as it was when the screen opened. A save sends it back (`MacroFoodSave.copy`).
    var copy: String
    /// As it was sent, or what the fields open with, with a point for the mark.
    var typed: MacroFoodTyped
    /// What the heading calls it: "Banana", in "Logging · Banana".
    var short: String
    /// Of the name as it's typed.
    var marker: String
    /// What the numbers are for: "1 serving · 28 g".
    var per: String
    /// Whether it's one of the person's own, which is changed in place, and not a catalog's, which gets a correction.
    var own: Bool
    /// The catalog whose numbers it can have again, a `FoodSource` raw value: "usda", "off". Nil for a food nobody corrected, and while that
    /// catalog isn't on the phone.
    var catalog: String?
    /// The numbers typed that aren't numbers, each a `MacroFoodField` raw value, in the fields' order.
    var refused: [String]
    /// Whether every field reads and it still can't be saved, since no food has that much in so little (`FoodNumbers.tooMuch`).
    var tooMuch: Bool
    var canSave: Bool
}

/// The numbers of a food that can be typed.
enum MacroFoodField: String, CaseIterable {
    case kcal, protein, carbs, fat
}

/// A save of a food's numbers.
struct MacroFoodSave: Codable, Equatable {
    /// The tap, a UUID: sent again it's done once.
    var action: String
    /// As the screen had it (`MacroFoodEditorRequest.amount`).
    var amount: MacroAmountRequest
    /// `MacroFoodEditor.copy`.
    var copy: String
    /// Nil for the catalog's numbers again.
    var typed: MacroFoodTyped?
}

struct MacroFoodSaved: Codable, Equatable {
    /// A `MacroFoodSavedKind` raw value.
    var kind: String
    /// The amount sheet under it as it stands now, for the numbers screen as well: `editor`'s are for this much. Nil when the food has gone.
    var amount: MacroAmount?
    /// The food as it is now, for "tooLate" alone, and nil with that when it has gone.
    var editor: MacroFoodEditor?
    /// As of this answer: a save moves the revision, and every page is asked for again.
    var status: MacroAppStatus
}

enum MacroFoodSavedKind: String, CaseIterable {
    /// The food says what was typed, or has the catalog's numbers again. Also when an answer before this one was lost.
    case saved
    /// Nothing was changed, so nothing was written.
    case unchanged
    /// The food was changed somewhere else since the screen opened, and nothing was written over that.
    case tooLate
    /// It can't be saved as it's typed, or the store has a copy from a newer version.
    case notSaved
}

/// Whether a food is to have a star. It asks for how it should be and not for a turn, so that a tap sent twice comes to the same.
struct MacroFavoriteChange: Codable, Equatable {
    /// `MacroLoggerRow.food`, or the amount sheet's.
    var food: String
    var on: Bool
}

/// Whether a food has a star now.
struct MacroFavorite: Codable, Equatable {
    var food: String
    var on: Bool
    /// As of this answer.
    var status: MacroAppStatus
}
