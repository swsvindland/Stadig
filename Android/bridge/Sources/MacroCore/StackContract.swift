import Foundation

// The stack of supplements, the editor one is typed into, the cut-back on caffeine, and the switches of what's tracked, as Kotlin receives
// them. The mirror of `:macro:shared`'s `StackContract.kt`, held to it as `MacroContract.swift` is, by the same rules. The days of a dose, the
// times of day and a nutrient's name are NutritionEngine's words and cross as they are; a number is a number, with its unit beside it.

// MARK: - The stack

/// What the person keeps, with what's paused apart. Both are by name.
struct MacroSupplementsScreen: Codable, Equatable {
    var today: String
    var revision: Int
    var analysis: Int
    /// Whether supplements are on: the person's choice, or until they've made one, whether there's a stack.
    var isOn: Bool
    /// Everything that's kept, and how many of it are paused.
    var count: Int
    var pausedCount: Int
    var active: [MacroStackItem]
    var paused: [MacroStackItem]
}

struct MacroStackItem: Codable, Equatable {
    var id: String
    var name: String
    var brand: String?
    /// A `SupplementForm` raw value, for its picture.
    var form: String
    /// When it's taken, morning first. Of a paused one too, though it says no more than that it's paused.
    var schedule: [MacroSchedule]
    var paused: Bool
}

/// As many at some times of day, on the same days: "1 tablet · morning and evening".
struct MacroSchedule: Codable, Equatable {
    var serving: MacroServing
    /// As they're said in a sentence: "morning".
    var times: [String]
    /// The same: "training days", "mon, thu". Nil for every day.
    var days: String?
}

// MARK: - Finding one

/// What's typed to find a bottle by, of its name or its brand.
struct MacroSupplementSearch: Codable, Equatable {
    var text: String
}

struct MacroSupplementMatches: Codable, Equatable {
    /// Whether the label database was there to look in. Without it, and when it couldn't be read just now, only the person's own are here, and
    /// nothing is said of what's in it.
    var isHere: Bool
    /// Whether the database was looked in and there's nothing to show, of the person's own neither: "No labels match". It's not so of a single
    /// letter, which is too little to look for.
    var noMatches: Bool
    /// The person's own first, and then the database's, 30 at most.
    var matches: [MacroSupplementMatch]
}

struct MacroSupplementMatch: Codable, Equatable {
    /// Of one of the person's: its id, to open. Nil for a label that isn't in the stack.
    var stack: String?
    /// Of a label that isn't: "dsld:12345", to open the editor on. Nil for one of the person's.
    var label: String?
    var name: String
    var brand: String?
    var serving: MacroServing
    /// Two at most: caffeine before all, and then what gives the most of a day's need.
    var highlights: [MacroNutrientAmount]
}

// MARK: - The editor

/// The editor as it opens, or what's to be said of what has been typed in it by now, with an `edit` done to it.
struct MacroSupplementEditorRequest: Codable, Equatable {
    /// The supplement to open. Nil for a new one, and with a `draft`, which has its own.
    var id: String?
    /// What's known of a new one as it opens. Nil for a blank one, and with an `id` or a `draft`.
    var start: MacroSupplementStart?
    /// Nil as it opens.
    var draft: MacroSupplementDraft?
    var edit: MacroSupplementEdit?
    /// The phone's decimal mark, as it is now. The editor opens with it, and a draft with another has its numbers written anew.
    var mark: String
}

/// What a new supplement opens with: a label of the database's, or else what the person has typed in looking for one.
struct MacroSupplementStart: Codable, Equatable {
    /// "dsld:12345". Of one that's in the stack already, that one opens. Nothing else goes with it.
    var label: String?
    /// The bottle's, which nothing knew: it's kept with what's typed in, and known the next time.
    var barcode: String?
    /// What was searched for.
    var name: String?
}

/// A supplement as it's being typed. It's the page's own: Swift keeps nothing of it, and an answer has what the page sent, but for what an
/// `edit` did, the day a new "every other day" counts from, and the numbers when the phone's `mark` is another by now.
struct MacroSupplementDraft: Codable, Equatable {
    /// Made with the draft, so that however often it's saved, and also when the app was ended meanwhile, it's one supplement.
    var id: String
    /// Whether it wasn't in the stack when it opened.
    var isNew: Bool
    var name: String
    var brand: String
    /// How many of `unit` the label's amounts are for.
    var serving: String
    var unit: String
    var lines: [MacroLineDraft]
    /// The next line's id: a deleted line's isn't given again.
    var nextLine: Int
    var doses: [MacroDoseDraft]
    var paused: Bool
    /// Whether every line is shown, however many there are.
    var showsAll: Bool
    /// The decimal mark the numbers are written with: "1,000" is a thousand where that's a point, and one where it's a comma.
    var mark: String
    /// For a new one that came with a label: where that's from. Nil for one that's typed in, and for one in the stack, which knows it itself.
    var origin: MacroLabelOrigin?
}

/// Where a new supplement's label is from.
struct MacroLabelOrigin: Codable, Equatable {
    /// The label's own: "dsld:12345", or "custom:" and a UUID.
    var id: String
    /// A `SupplementFacts.Source` raw value.
    var source: String
    /// The bottle's, as the stack keeps it: the next time it's scanned it's found by it.
    var barcode: String?
}

/// A line of the label.
struct MacroLineDraft: Codable, Equatable {
    var id: Int
    var name: String
    var amount: String
    var unit: String
}

struct MacroDoseDraft: Codable, Equatable {
    var id: String
    /// A `DoseTime` raw value.
    var time: String
    var count: Double
    var days: MacroDoseDays
}

/// The days a dose is due (`DoseDays`).
struct MacroDoseDays: Codable, Equatable {
    /// A `MacroDoseDaysKind` raw value.
    var kind: String
    /// 1 for Monday to 7 for Sunday, for "weekdays", and none for the rest. All seven come back as "everyDay".
    var weekdays: [Int]
    /// The day "everyOtherDay" counts from. Nil when it's just been chosen: then it's today, and the answer has it.
    var from: String?
}

enum MacroDoseDaysKind: String, CaseIterable {
    case everyDay, weekdays, everyOtherDay, trainingDays, restDays
}

/// What a button in the editor does to the draft it's sent with.
struct MacroSupplementEdit: Codable, Equatable {
    /// A `MacroSupplementEditKind` raw value.
    var kind: String
    /// The dose that "more" and "less" are of.
    var id: String?
}

enum MacroSupplementEditKind: String, CaseIterable {
    case addLine, addTime, more, less
}

struct MacroSupplementEditorScreen: Codable, Equatable {
    /// Nil when the supplement has gone: the editor closes.
    var editor: MacroSupplementEditor?
}

struct MacroSupplementEditor: Codable, Equatable {
    var draft: MacroSupplementDraft
    /// Where its label is from, a `SupplementFacts.Source` raw value: "dsld", "label" or "custom".
    var source: String
    var canSave: Bool
    /// The units a serving is in, with the draft's own when that's another, and those of a line, whose own may be another too.
    var units: [String]
    var lineUnits: [String]
    /// The times of day, by their raw values.
    var times: [MacroChoice]
    /// How many of the lines to show, from the first.
    var shownLines: Int
    /// What the lines count as, for those that say something.
    var lineNotes: [MacroLineNote]
    /// Whether `serving` is a number. It can't be saved without.
    var servingReads: Bool
    var doses: [MacroDoseRow]
    /// Whether a dose goes by training or rest days, which has to be explained.
    var usesTrainingDays: Bool
    /// What a serving counts for, as it would be saved: its calories, nil for none, and its nutrients. With neither, it adds no numbers.
    var kcal: Int?
    var counted: [MacroNutrientAmount]
}

/// What's said under a line.
struct MacroLineNote: Codable, Equatable {
    /// The line's id.
    var id: Int
    /// A `MacroLineNoteKind` raw value.
    var kind: String
    /// What it counts as, for "counts": "vitamin C".
    var nutrient: String?
    /// The same for "converts", with how much: 25 µg of "vitamin D".
    var amount: MacroNutrientAmount?
}

enum MacroLineNoteKind: String, CaseIterable {
    /// A nutrient, in the unit it's printed in.
    case counts
    case converts
    /// A part of omega-3.
    case omega3
    /// The calories' protein, carbs, fat or sugar.
    case macros
    /// Nothing that's tracked: it isn't kept.
    case untracked
    /// Its amount isn't a number, and the supplement can't be saved until it is.
    case unread
}

/// How much of a nutrient, by its name in a sentence: 25 µg, "vitamin D".
struct MacroNutrientAmount: Codable, Equatable {
    var amount: MacroQuantity
    var name: String
}

/// A dose of the draft, in words.
struct MacroDoseRow: Codable, Equatable {
    var id: String
    /// "Morning".
    var time: String
    var serving: MacroServing
    /// "Every day", "Mon, Thu".
    var days: String
    var canLess: Bool
    var canMore: Bool
}

struct MacroSupplementSave: Codable, Equatable {
    var action: String
    var draft: MacroSupplementDraft
}

/// Pauses one from the list, or takes it up again.
struct MacroSupplementPause: Codable, Equatable {
    var action: String
    var id: String
    /// How it should be, and not "the other way": a tap sent twice is done once.
    var paused: Bool
}

struct MacroSupplementRemove: Codable, Equatable {
    var action: String
    var id: String
}

// MARK: - Cutting back on caffeine

/// The cut-back's sheet as it opens, with neither, or as it's been set up so far. Milligrams a day.
struct MacroCaffeineRequest: Codable, Equatable {
    var from: Int?
    var goal: Int?
}

/// The cut-back that runs, or one to start.
struct MacroCaffeineScreen: Codable, Equatable {
    var today: String
    var revision: Int
    var analysis: Int
    var running: MacroCutBack?
    /// What's had a day now, and the goal. Nil while one runs.
    var from: MacroStepped?
    var goal: MacroStepped?
    /// The last week's average, once three of its days are known.
    var average: Int?
    var canStart: Bool
    /// The plan these two make. Empty while one runs.
    var weeks: [MacroCutBackWeek]
    /// After midnight.
    var bedtimeMinutes: Int
}

/// A number between − and +, with where each goes. Nil at an end.
struct MacroStepped: Codable, Equatable {
    var value: Int
    var less: Int?
    var more: Int?
}

struct MacroCutBack: Codable, Equatable {
    var start: String
    /// The most a day this week.
    var thisWeek: Int
    var goal: Int
    /// The day the goal holds from.
    var reaches: String
}

struct MacroCutBackWeek: Codable, Equatable {
    /// Its first day.
    var day: String
    var isThis: Bool
    var limit: Int
}

// MARK: - What's tracked

/// Settings' Tracking: what's on, and what each is set to.
struct MacroTracking: Codable, Equatable {
    var today: String
    var revision: Int
    var analysis: Int
    var supplements: Bool
    /// Everything that's kept, and whether all of it is paused.
    var stackCount: Int
    var allPaused: Bool
    var drinks: Bool
    /// Water a day. Nil while drinks are off.
    var water: MacroWaterTarget?
    /// The most caffeine a day. Nil while drinks are off, and while a cut-back says it.
    var caffeineLimit: MacroStepped?
    var mealTiming: Bool
    /// Whether a fast runs, which turning meal timing off ends.
    var fasting: Bool
}

struct MacroWaterTarget: Codable, Equatable {
    var volume: MacroQuantity
    /// What − and + send back, in millilitres. Nil at an end.
    var less: Double?
    var more: Double?
}

/// One change of what's tracked, as it should be and never a turn of what it was. Only what goes with its kind is there.
struct MacroTrackingChange: Codable, Equatable {
    var action: String
    /// A `MacroTrackingKind` raw value.
    var kind: String
    /// For the three that are on or off.
    var on: Bool?
    /// Millilitres for "water", milligrams for "caffeineLimit" and what a "cutBack" starts from, minutes after midnight for "bedtime".
    var value: Double?
    /// A "cutBack"'s.
    var goal: Double?
}

enum MacroTrackingKind: String, CaseIterable {
    case supplements, drinks, mealTiming, water, caffeineLimit, bedtime, cutBack, stopCutBack
}
