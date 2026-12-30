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
    /// The analyses it has finished, from 0: they're read again when this moves too, since food logged for later comes due with
    /// nothing written.
    var analysis: Int
    /// Today in the zone the call named, as "2026-12-14".
    var today: String
    /// Whether supplements have a tab of their own.
    var supplements: Bool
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
    /// Whether what's typed isn't a height a person could be, and the shortest and the tallest that are, in the length unit.
    var heightRefused: Bool
    var shortestHeight: Int
    var tallestHeight: Int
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

// MARK: - Today

/// Today for a moment: the day, where it is in the plan, what's left of it, and its week. The facts are NutritionEngine's
/// (`TodayFacts.swift`), rounded there; Kotlin words them.
struct MacroTodayScreen: Codable, Equatable {
    /// Today in the zone the call named, as "2026-12-14".
    var day: String
    var place: MacroTodayPlace
    var hero: MacroTodayHero
    var week: MacroTodayWeek
}

/// Where the day is in the plan, or whose targets it has: what's said after the date.
struct MacroTodayPlace: Codable, Equatable {
    /// `TodayPlace`'s case: "none", "ownTargets", "assessment", "assessing", "phase", "miniCutMaintenance", "dietBreak",
    /// "deloadWeek", "crunch", "ill" or "vacation".
    var kind: String
    /// The phase's name, "Cut"; only a phase has one.
    var label: String?
    /// The assessment's day or the phase's week, and how many there are; nil for the rest.
    var number: Int?
    var of: Int?
}

/// What's left today: calories, then each macro.
struct MacroTodayHero: Codable, Equatable {
    /// Left of the target or over it; the day's own without a target.
    var calories: Int
    /// A `TodayHeroFacts.Reading` raw value: "left", "over", "eaten" or "logged".
    var reading: String
    var eaten: Int
    /// Food logged for later; nil when there's none to say.
    var planned: Int?
    /// Nil without a target to draw a ruler to, and `fraction` with it: how much of it is counted, 0 to 1.
    var target: Int?
    var fraction: Double?
    /// The targets' own note, while they aren't the phase's.
    var note: String?
    /// Protein, carbs and fat; protein alone while the other two are off.
    var macros: [MacroTodayGrams]
}

/// One macro in whole grams.
struct MacroTodayGrams: Codable, Equatable {
    /// "protein", "carbs" or "fat".
    var kind: String
    /// Left of the target or over it; the day's own without a target.
    var grams: Int
    /// "left" or "over", or "logged" without a target.
    var reading: String
    /// What's left as it's said aloud, never below 0; nil without a target.
    var leftToSay: Int?
    var target: Int?
    /// How much of the target is counted, 0 to 1; 0 without one.
    var fraction: Double
}

/// The week under way: a ruler for each day, Monday to Sunday, and the week's average day.
struct MacroTodayWeek: Codable, Equatable {
    var line: MacroWeekLine
    var days: [MacroWeekDay]
    /// Nil until a day says something.
    var average: MacroWeekAverage?
}

/// What the line across the week's rulers is.
struct MacroWeekLine: Codable, Equatable {
    /// "none", "one" (one target all week, `kcal`) or "eachDay".
    var kind: String
    var kcal: Int?
}

/// One day of the week. Its shares are of its ruler's height, 0 to 1, on one scale all week.
struct MacroWeekDay: Codable, Equatable {
    var day: String
    /// A `WeekDay.Timing` raw value: "past", "today" or "ahead".
    var timing: String
    var eaten: Int
    /// Still to come; nil when there's none to say.
    var planned: Int?
    /// Whether anything with calories has been eaten, however little `eaten` rounds to.
    var logged: Bool
    var target: Int?
    /// What's eaten, above 0 once anything is.
    var eatenShare: Double
    /// What's eaten and still to come.
    var totalShare: Double
    /// Where the target's line goes.
    var targetShare: Double?
}

/// The week's average day, over the days that say something.
struct MacroWeekAverage: Codable, Equatable {
    var kcal: Int
    /// How many of its days are over and logged, and how many still planned.
    var logged: Int
    var planned: Int
    var protein: Int
    /// Nil when those days had no protein target.
    var proteinTarget: Int?
}

// MARK: - Debug

/// The debug entry: which of iOS's launch arguments fill an empty store. `-seedSampleData` comes first, and without it the others
/// do nothing, but for `-seedLongHistory`, which is a person of its own.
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
    /// `-seedUpcoming`: with food logged for later today and the next two days.
    var upcoming: Bool
    /// `-seedOwnFoods`: with two foods of their own, two starred, and a banana at a package's numbers. With `longHistoryYears` it's two foods
    /// a day they've corrected since. iOS has no such argument.
    var ownFoods: Bool
    /// `-seedCheckIn`, with `plan`: as if the plan had begun ten days ago, so the week's check-in is new.
    var checkIn: Bool
    /// `-seedManagedCut`: three weeks into a cut Stadig Macro runs, with a tape.
    var managedCut: Bool
    /// `-seedCutDecision`: that cut in the week the data ends it.
    var cutDecision: Bool
    /// `-seedFinishLine`: that cut in the week it reaches its finish line.
    var finishLine: Bool
    /// `-seedGoalsChanged`: that cut, with the goals changed since it was made.
    var goalsChanged: Bool
    /// `-seedPlanCheck`: ten days into a lean bulk of their own, gaining faster than it's paced for. iOS has no such argument.
    var planCheck: Bool
    /// `-seedTrip`: with a week's vacation three weeks from today.
    var trip: Bool
    /// `-seedPhase`: on a phase of their own from today, a `PhaseKind` raw value; nil without the argument.
    var phase: String?
    /// `-seedSupplements`: with four supplements, two weeks of them taken, and drinks.
    var supplements: Bool
    /// `-seedOverLimit`: with one whose vitamin D is over the safe upper limit, taken daily for two weeks. iOS has no such argument.
    var overLimit: Bool
    /// `-seedMealTiming`: with meal timing on, and a night's fast of 16 hours earlier in the week.
    var mealTiming: Bool
    /// `-seedFast`: the same, with a fast of 24 hours running since the last meal.
    var fast: Bool
    /// `-reminders`: with the reminders of doses turned on. iOS has no such argument: a seeded launch reminds of nothing there.
    var reminders: Bool
    /// `-remindersAt <minutes>`: the same, with the next of them that long after the launch, 1 to 1439; nil without the argument.
    var remindersAt: Int?
    /// `-seedLongHistory`: the person with this many years of log, in place of the sample; nil without the argument.
    var longHistoryYears: Int?
}
