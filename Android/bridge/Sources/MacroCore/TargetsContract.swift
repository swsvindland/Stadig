import Foundation
import NutritionEngine

// The targets sheet as Kotlin gets it: the person's own calories and grams as they're changed, with the plan's beside them. The numbers
// are kept in step by NutritionEngine (`TargetsDraft`), so the draft comes with every request and goes back changed. Kotlin only shows it.

/// Calories, and protein, carbs and fat in grams: a `MacroTargets`.
struct MacroTargetNumbers: Codable, Equatable {
    var kcal: Double
    var protein: Double
    var carbs: Double
    var fat: Double
}

/// The same, whole, as they're shown.
struct MacroWholeTargets: Codable, Equatable {
    var kcal: Int
    var protein: Int
    var carbs: Int
    var fat: Int
}

/// The numbers on the sheet, and what's typed in the field someone is in.
struct MacroTargetsDraft: Codable, Equatable {
    var numbers: MacroTargetNumbers
    /// The numbers as they were when the calories began to change (`TargetsDraft.base`).
    var base: MacroTargetNumbers?
    /// A `TargetsDraft.Field` raw value, "kcal", "protein", "carbs" or "fat": the field being typed in. Nil when none is.
    var field: String?
    /// What's in that field, as it's typed. The others show the numbers.
    var text: String?
}

/// One change to the draft.
struct MacroTargetsEdit: Codable, Equatable {
    /// A `MacroTargetsEditKind` raw value.
    var kind: String
    /// The field it's in; nil for "leave" and "reference", which are for them all.
    var field: String?
    /// What the field has now, for "type".
    var text: String?
    /// 1 for + and -1 for −, for "nudge"; otherwise 0.
    var direction: Int
}

enum MacroTargetsEditKind: String, CaseIterable {
    /// Someone is in the field: its number is there to type over.
    case enter
    case type
    /// Nobody is in a field any more.
    case leave
    /// − or +, which takes whoever is in a field out of it.
    case nudge
    /// Start from the numbers beside it.
    case reference
}

/// The sheet as it opens, without a draft, or after `edit`.
struct MacroTargetsRequest: Codable, Equatable {
    /// Setup's answers, for the sheet at the end of it. Nil for Plan's.
    var setup: MacroOnboardingAnswers?
    var draft: MacroTargetsDraft?
    var edit: MacroTargetsEdit?
}

struct MacroTargetsField: Codable, Equatable {
    /// A `TargetsDraft.Field` raw value.
    var id: String
    var amount: Int
    /// Its share of the calories the grams add up to, 0 to 1, and in whole percent. Nil for the calories.
    var share: Double?
    var percent: Int?
}

struct MacroTargetsScreen: Codable, Equatable {
    var draft: MacroTargetsDraft
    /// The calories, protein, carbs and fat, in that order.
    var fields: [MacroTargetsField]
    /// Why these can't be saved, in a line. Nil when they can.
    var problem: String?
    /// The numbers beside them, and where those are from, an `OwnTargets.Source` raw value: "plan", "maintenance" (the assessment's so
    /// far) or "startingPoint" (setup's).
    var reference: MacroWholeTargets
    var source: String
    /// How many whole calories over the reference these are, under it below 0. At 0 they're "the same as these", whatever the grams.
    var gap: Int
    /// Whether anything differs from the reference, the grams too, so that there's something to start again from.
    var canStartFrom: Bool
    var canSave: Bool
    /// Whether the person's own targets are on, to go back from.
    var canGoBack: Bool
}

/// The person's own targets from today, or without `numbers`, back to the plan's.
struct MacroTargetsSave: Codable, Equatable {
    var action: String
    var numbers: MacroTargetNumbers?
}

/// Setup's answers, with the person's own targets if they set any at the end of it.
struct MacroOnboardingFinish: Codable, Equatable {
    var answers: MacroOnboardingAnswers
    var own: MacroTargetNumbers?
}
