import Foundation

// The logger as Kotlin asks for it: what to log about now or for what's typed, the time it's for, and a tap that logs. How the contract is
// kept is in `MacroContract.swift`; Kotlin's mirror of these is `:macro:shared`'s `LoggerContract.kt`.
//
// Every number written out here has a point for its mark, whatever the phone writes, as in `AmountContract.swift`.

/// What's typed in the logger, and what its foods are for.
struct MacroLoggerRequest: Codable, Equatable {
    var text: String
    /// The day on screen, "2026-12-14", or nil for today, whichever day that is by now.
    var day: String?
    /// The time the person picked (`MacroLoggerTime.millis`, or one of the `usualTimes`). Nil is now, or this time on another `day`.
    var pickedMillis: Int64?
    /// Whether to search the catalog for words that have no answer yet. Without it the person's own foods answer, at once, and what was
    /// found before.
    var search: Bool
}

struct MacroLoggerScreen: Codable, Equatable {
    /// The text this is about.
    var text: String
    /// Whether the words have no answer yet, so that asking with `search` would say more.
    var searching: Bool
    /// The day on screen.
    var day: MacroRelativeDay
    /// When a tap logs.
    var time: MacroLoggerTime
    /// Whether the clock says that time, since none of the choices beside it does.
    var clockShows: Bool
    /// Today's choices beside "Now", in minutes ago. Empty on another day.
    var recent: [Int]
    /// The times the person usually eats at, a tap each: another day's all, and today's up to now, which only the clock's page offers.
    var usualTimes: [Int64]
    /// What's left of the day on screen, now and after the best match.
    var header: MacroTypingHeader
    /// The likeliest group first and the likeliest row first in each. On a phone they're laid up from the field.
    var groups: [MacroLoggerGroup]
    /// Whether something's typed that nothing was found for.
    var noMatches: Bool
    /// Whether the packaged foods are among those searched. Without them a food that isn't listed may be one.
    var packagedFoods: Bool
    /// What the words might be going on to be, best first. A tap on one types it.
    var completions: [String]
    /// What quick add opens with, when what's typed is calories.
    var quickAdd: MacroQuickAddDraft?
    /// The meal that food logged at `time` would join.
    var tray: MacroMealTray?
}

/// When food is logged at (`LogTime.Label`).
struct MacroLoggerTime: Codable, Equatable {
    /// A `MacroLoggerTimeKind` raw value.
    var kind: String
    /// How long ago, for "ago": one of `MacroLoggerScreen.recent`.
    var minutes: Int?
    /// The time itself. Picked, it's what's sent back (`MacroLoggerRequest.pickedMillis`).
    var millis: Int64
    /// The day it's on.
    var day: MacroRelativeDay
    /// Whether that's another day than the one on screen, so that the time is said with it: "Sat 11:30 PM".
    var away: Bool
}

enum MacroLoggerTimeKind: String, CaseIterable {
    /// None picked, for today.
    case now
    /// One of the choices beside it.
    case ago
    /// Another time today.
    case at
    /// Any time on another day's page, and one picked today that was last night.
    case onDay
}

/// Rows under a title, or without one where there's nothing to tell them from.
struct MacroLoggerGroup: Codable, Equatable {
    /// A `MacroLoggerGroupKind` raw value; nil for no title.
    var kind: String?
    /// The day of a "sameAs".
    var day: MacroRelativeDay?
    var rows: [MacroLoggerRow]
}

enum MacroLoggerGroupKind: String, CaseIterable {
    /// "Same as yesterday".
    case sameAs
    case myMeals
    case logAgain
    /// "Log again for 12:30 PM", which is the screen's `time`.
    case logAgainFor
    /// The foods the person has starred, and their own.
    case favorites, myFoods
    /// What was found, where saved meals were as well.
    case foods
}

/// Something to log with a tap on its +.
struct MacroLoggerRow: Codable, Equatable {
    /// What a tap on its + sends back (`MacroLoggerAdd.row`): that logs what this row says, whatever has been logged since. It's another
    /// in each answer.
    var id: String
    /// What it's a row of, which is the same in the next answer.
    var key: String
    /// A `MacroLoggerRowKind` raw value.
    var kind: String
    /// The name it's said by.
    var name: String
    /// The rest of the catalog's name, which tells it from the next one.
    var rest: String?
    /// As the catalog has it, for a screen reader and for the line that says it couldn't be saved. Calories have the name they'll have in
    /// the log.
    var fullName: String
    var brand: String?
    /// What the + logs of it. Nil for what isn't one food.
    var amount: String?
    var kcal: Int
    /// Nil where the row doesn't say it.
    var protein: Int?
    /// How many foods, for what isn't one.
    var foods: Int?
    /// When a "usual" was eaten.
    var timeMillis: Int64?
    /// The food's emoji. Nil for what isn't one food.
    var marker: String?
    /// The food whose amount a tap on the row opens (`MacroAmountRequest.food`). Nil for a row that opens nothing.
    var food: String?
    /// The saved meal whose page a tap on the row opens (`MacroMealRequest.saved`). Nil for a row that isn't one.
    var meal: String?
    /// Whether Return logs this one.
    var best: Bool
    /// Whether it's a food the person has starred, which its row has a star for. Never for one from the log, as on iOS.
    var starred: Bool
}

enum MacroLoggerRowKind: String, CaseIterable {
    /// Calories typed as calories, with no food.
    case quickAdd
    /// All that was eaten around this time on another day.
    case usual
    /// A saved meal.
    case meal
    /// A food found for what's typed.
    case food
    /// A food that's eaten around this time, as it was last.
    case again
    case favorite, mine
}

/// The calories typed in the search, for quick add to open with (`MacroQuickAdd`).
struct MacroQuickAddDraft: Codable, Equatable {
    /// Empty when there's nothing but the calories.
    var name: String
    var kcal: String
}

/// The meal so far, over the logger's field.
struct MacroMealTray: Codable, Equatable {
    /// The saved meal it is. Nil for any other, which is said by its time and how many foods it has.
    var name: String?
    var startMillis: Int64
    /// Its foods in the order eaten, each up to its first comma, and as the catalog has them.
    var names: [String]
    var fullNames: [String]
    var kcal: Int
}

/// A tap that logs from the logger: Return, with `text`, or a row's +, with `row`. Never both.
struct MacroLoggerAdd: Codable, Equatable {
    /// A UUID of the tap's own. The same request tried again has the same one, and logs what the first tap would have, on its day and at
    /// its time.
    var action: String
    /// What's typed: the best match for it is logged, searched for now if it hasn't been. With none it's "nothing".
    var text: String?
    /// The `MacroLoggerRow`.
    var row: String?
    /// As in `MacroLoggerRequest`, both.
    var day: String?
    var pickedMillis: Int64?
}

/// A time picked: one on the clock, with `hour` and `minute`, or one of the choices, with `ago`.
struct MacroPickedTime: Codable, Equatable {
    /// The day on screen; nil is today. The answer is on it, but for a time that was last night: 11:30 PM or "30m ago", just after midnight.
    var day: String?
    var hour: Int?
    var minute: Int?
    /// One of `MacroLoggerScreen.recent`, which are for today alone.
    var ago: Int?
}
