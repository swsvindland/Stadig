import Foundation

// Stadig Macro's app model as Kotlin receives it: `BridgeJSON` of these values, decoded into `:macro:shared`'s
// `MacroContract.kt`, which mirrors them field for field. Internal, so jextract makes no Java for them; the files
// `macro-*.json` in `Android/bridge/Contract` hold the two sides to one shape (MacroContractTests says how to change it).
// The rules for them are Stadig Lift's (`AppContract.swift`): no field has a default value, and an optional is nullable (a
// nil one is left out, and Kotlin reads a missing key as null). Each enum crosses as its Swift `rawValue`, and a day as
// `Day.iso`.

/// Whether the person has set up, and which write and day the answer is for.
struct MacroAppStatus: Codable, Equatable {
    var onboarded: Bool
    /// The writes this handle has made, from 0: Kotlin reads its screens again when it moves.
    var revision: Int
    /// Today in the zone the call named, as "2026-12-14".
    var today: String
}

/// What setup's ViewModel asks for: the step it is on, how far to move, and the answers as they stand.
struct MacroOnboardingRequest: Codable, Equatable {
    /// A `MacroOnboardingStep` raw value. Health's isn't asked on Android yet, so it is refused.
    var step: String
    /// 1 forward, -1 back, 0 stay (a screen for the step as it is).
    var move: Int
    /// Nil on the first request: Swift starts from fresh answers.
    var answers: MacroOnboardingAnswers?
    /// A language tag ("nb-NO"): its region picks the first units. What is typed reads the same in every locale.
    var localeID: String
}

/// Every answer setup collects, the two numbers as they were typed.
struct MacroOnboardingAnswers: Codable, Equatable {
    /// `OutcomeGoal` raw values, in the order picked.
    var goals: [String]
    /// A `WeightUnit` raw value, "kg" or "lb". Lengths follow it, as on iOS: centimetres or inches.
    var weightUnit: String
    /// A `BiologicalSex` raw value.
    var sex: String
    /// Nil until one is picked; the screen's `birthYear` is the one to show, and what finishing saves.
    var birthYear: Int?
    /// As typed, in the length unit; it stays as it is when the units change.
    var heightText: String
    /// 0 to 7.
    var daysPerWeek: Int
    /// A `TrainingExperience` raw value.
    var experience: String
    /// As typed, in the weight unit; it stays as it is when the units change.
    var weightText: String
}

/// One choice in a list: the raw value to send back, and the engine's word for it.
struct MacroChoice: Codable, Equatable {
    var id: String
    var label: String
}

/// Setup's screen for a step: the answers as they are kept, what the step allows, and every list it might show.
struct MacroOnboardingScreen: Codable, Equatable {
    /// A `MacroOnboardingStep` raw value: the one asked for, or where the move reached.
    var step: String
    /// How far through, "2 of 3": the welcome is 0.
    var position: Int
    var count: Int
    var answers: MacroOnboardingAnswers
    var goals: [MacroChoice]
    var sexes: [MacroChoice]
    var experiences: [MacroChoice]
    /// The year to show, and the first and last a person could be born in.
    var birthYear: Int
    var firstYear: Int
    var lastYear: Int
    /// "kg" or "lb", "cm" or "in".
    var weightSymbol: String
    var lengthSymbol: String
    /// Whether what's typed isn't a weight a person could be.
    var weightRefused: Bool
    var canContinue: Bool
    /// Whether the button here ends setup: at the starting point, or at the weight with none typed.
    var finishes: Bool
    /// The starting point, on its own step.
    var start: MacroStart?
}

/// The formula's maintenance for the answers, and how it splits.
struct MacroStart: Codable, Equatable {
    var kcal: Int
    var protein: MacroShare
    var carbs: MacroShare
    var fat: MacroShare
    /// How long the assessment runs.
    var assessmentDays: Int
}

/// One macro of a starting point: its grams, and its part of the calories as a whole percent and as 0 to 1, for the bar.
struct MacroShare: Codable, Equatable {
    var grams: Int
    var percent: Int
    var share: Double
}

/// The debug entry: which of iOS's launch arguments fill an empty store, `-seedSampleData` first, without which the others do
/// nothing.
struct MacroDebugSeed: Codable, Equatable {
    /// `-seedSampleData`: the sample person.
    var sample: Bool
    /// `-seedPlan`: on the plan recommended.
    var plan: Bool
    /// `-seedToday`: with yesterday's food up to 17:00 eaten today as well.
    var today: Bool
    /// `-seedOwnTargets`: with targets a coach set.
    var ownTargets: Bool
    /// `-imperial`: in pounds and inches.
    var imperial: Bool
    /// `-sampleProcessed`: eating the convenient way.
    var processed: Bool
    /// `-sampleEmptyYesterday`: with nothing logged yesterday.
    var emptyYesterday: Bool
    /// `-sampleNoMeals`: with no meals saved.
    var noMeals: Bool
}
