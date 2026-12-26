import Foundation

// What Today has besides its numbers, and the weigh-in, as Kotlin receives them. `MacroContract.swift` says how the contract is kept;
// Kotlin's mirror of these is `:macro:shared`'s `WeightContract.kt`.

// MARK: - Today

/// What Today is asked for with.
struct MacroTodayMoreRequest: Codable, Equatable {
    /// What the person has put away on this phone for some days. Nothing Android offers yet can be, so it's sent empty and isn't read.
    var hidden: [MacroPutAway]
}

/// A row of Up next that's been put away, and until when.
struct MacroPutAway: Codable, Equatable {
    var key: String
    var untilMillis: Int64
}

/// What's waiting on Today, its Weight tile, and whether the day's logging is done. What's waiting changes with the clock as well as
/// with what's written: What fits tonight comes at five.
struct MacroTodayMore: Codable, Equatable {
    /// Two at most, the most important first, and only what a button on Android can see to (`MacroUpNextKind.offered`).
    var upNext: [MacroUpNextItem]
    /// Nil while the person is away and hasn't weighed in.
    var weight: MacroWeightTile?
    /// Nil on a day with no food in it and no mark on it.
    var dayState: MacroDayState?
}

/// One thing waiting (`UpNext.Item`), with what its kind has and nothing of the others.
struct MacroUpNextItem: Codable, Equatable {
    /// For "whatFits", what says which it is to `logFits`.
    var id: String
    /// A `MacroUpNextKind` raw value.
    var kind: String
    /// The engine's own words, for "catchUp" and "protein".
    var title: String?
    var detail: String?
    /// The day "catchUp" is about, which its button shows.
    var day: String?
    /// What a tap logs of "whatFits", what they come to, and what's left of the day after them.
    var foods: [MacroUpNextFood]
    var kcal: Int?
    var leaves: Int?
    /// Whether that's close enough to the target to call it there.
    var onTarget: Bool
}

struct MacroUpNextFood: Codable, Equatable {
    /// "Greek yogurt", for the row.
    var title: String
    /// "Greek yogurt, nonfat", for what's said of the row aloud.
    var short: String
}

/// What waits in Up next. Kotlin's names for them are `MacroUpNextKinds`, and `macro-up-next-kinds.json` holds the two to one list.
enum MacroUpNextKind: String, CaseIterable {
    /// Nothing is logged for yesterday. The button shows it in the Log tab.
    case catchUp
    /// Food to finish the day with, which the button logs.
    case whatFits
    /// The day is behind on protein. The button opens the logger.
    case protein

    /// Those whose button does something on Android by now. The rest are left out before Up next is cut to two.
    static let offered: Set<MacroUpNextKind> = [.catchUp, .whatFits]
}

/// Today's Weight tile (`WeightGlance`).
struct MacroWeightTile: Codable, Equatable {
    /// "weighIn", with the last reading to go by if there is one, or "weighed", with today's.
    var kind: String
    var weight: MacroWeight?
    /// The day of the last reading.
    var day: MacroRelativeDay?
    /// How the trend changes in a week, with its sign: "-0.45". Nil until there's a trend.
    var weekly: MacroWeight?
    /// How that sits against the plan: a `PhasePace.Verdict` raw value for its colour, and in words as the end of a line, "slower than
    /// planned", and where that's too long, "slower". Nil without a `weekly` or a pace to hold it to.
    var verdict: String?
    var pace: String?
    var paceShort: String?
}

/// Whether a day's log is finished.
struct MacroDayState: Codable, Equatable {
    var day: String
    /// The `choices`' id it's marked with. It can be one that isn't among them: a day marked as fasted and then eaten on.
    var chosen: String?
    /// `DayState` raw values with their words.
    var choices: [MacroChoice]
}

/// Marks a day, or takes its mark back. The same asked twice comes to the same, so it has no action's id.
struct MacroDayStateRequest: Codable, Equatable {
    var day: String
    /// A `DayState` raw value, or nil to take the mark back.
    var state: String?
}

/// Logs what a "whatFits" row offered.
struct MacroFitsRequest: Codable, Equatable {
    /// As in `MacroAgainRequest`.
    var action: String
    /// The row's.
    var id: String
}

// MARK: - The weigh-in

/// The weigh-in as it opens, after a key, or after − or +.
struct MacroWeighInRequest: Codable, Equatable {
    /// The day it's for; nil is today.
    var day: String?
    /// What's in the field, as typed. Nil as it opens.
    var text: String?
    /// Steps up from that, or down when below 0: 0.1 kg or 0.2 lb each.
    var nudge: Int
    /// The time picked; nil while it's as it was.
    var dateMillis: Int64?
}

struct MacroWeighInScreen: Codable, Equatable {
    /// What the field has from now on: the last weight as it opens (empty when there's none), and what − or + came to. Nil when it's
    /// what was typed, which stays as it was typed.
    var text: String?
    /// "kg" or "lb".
    var unit: String
    /// When it would be: what was picked, or now, or the morning of another day.
    var dateMillis: Int64
    var canSave: Bool
    /// Whether that's a time to come, which is why it can't be saved.
    var later: Bool
    /// The last ones kept or ignored, the newest first.
    var recent: [MacroWeighInRow]
}

struct MacroWeighInRow: Codable, Equatable {
    var id: String
    var day: String
    var weight: MacroWeight
    /// Whether it came from the phone's health data.
    var health: Bool
    /// Whether it's left out of the trend.
    var ignored: Bool
    /// Whether it was typed here. One from the health data can only be ignored: deleted, it would come back from there.
    var canDelete: Bool
}

/// Saves the weigh-in, or does something to one that's kept.
struct MacroWeighInSave: Codable, Equatable {
    /// As in `MacroAgainRequest`.
    var action: String
    /// A `MacroWeighInKind` raw value.
    var kind: String
    /// For "save": the id the sheet has had for its reading since it opened, so that Save pressed again, when an answer was lost, takes the
    /// place of what the first one saved.
    var record: String?
    /// For "save": the three of the `MacroWeighInRequest` on screen, with the text as it's in the field.
    var day: String?
    var text: String?
    var dateMillis: Int64?
    /// For the rest: the row's.
    var id: String?
}

/// What a `MacroWeighInSave` does. Kotlin's names for them are `MacroWeighIns`, and `macro-weigh-in-kinds.json` holds the two to one list.
enum MacroWeighInKind: String, CaseIterable {
    case save, ignore, use, delete
}
