import Foundation

// The Log tab's day, and what logging, repeating, deleting and undoing answer with, as Kotlin receives them. `MacroContract.swift`
// says how the contract is kept; Kotlin's mirror of these is `:macro:shared`'s `LogContract.kt`.

// MARK: - The day

/// Which day the Log tab shows, and which visit to it this is.
struct MacroLogRequest: Codable, Equatable {
    /// "2026-12-14", or nil for today, whichever day that is by now.
    var day: String?
    /// Raised each time the tab is left or the app goes to the background: the Now row's chips are taken once for each, and
    /// hold still until the next.
    var visit: Int
}

/// A day of the Log tab: the strip of days over it, its line, and its cards in order.
struct MacroLogDay: Codable, Equatable {
    var day: String
    /// How the composer names it, as in "Add food to Tuesday": a `NearDay` raw value, "today", "weekday" or, for one said by its date,
    /// "date".
    var named: String
    var today: String
    /// Whether the day is over, which gives it a foot of its own: what was left open, and that day's trackers.
    var past: Bool
    /// What the store's writes and the finished analyses had come to (`MacroAppStatus`) when this was made.
    var revision: Int
    var analysis: Int
    /// Five days back to tomorrow.
    var week: [MacroStripDay]
    var summary: MacroDaySummary
    /// Everything a past day has still to catch up, in one tap; nil unless there's more than one meal of it.
    var catchUpAll: MacroCatchUpAll?
    var items: [MacroDayItem]
    /// The `id` of the item the day opens at.
    var opening: String?
    /// Whether a past day's logging is done. Today's is on Today (`MacroTodayMore`), and a day to come has none.
    var dayState: MacroDayState?
}

/// A day of the strip.
struct MacroStripDay: Codable, Equatable {
    var day: String
    /// Whether it has any food in it, food for later included.
    var logged: Bool
}

/// The day's line (`DaySummary`, field for field): "1,601 kcal · 102 g protein left".
struct MacroDaySummary: Codable, Equatable {
    var kcal: Int
    /// A `DaySummary.Reading` raw value: "left", "over", "eaten", "logged" or "planned".
    var reading: String
    /// Grams left of the target, or over it when `proteinOver`. Nil without a target.
    var protein: Int?
    var proteinOver: Bool
    /// Today's food for later. Nil on any other day.
    var planned: Int?
    /// How much of the calorie target is counted, 0 to 1. Nil without one.
    var fraction: Double?
}

struct MacroCatchUpAll: Codable, Equatable {
    /// The `MacroUsualMeal`s a tap logs.
    var ids: [String]
    var meals: Int
    var kcal: Int
}

/// One piece of the day (`DayItem`), with what its kind has and nothing of the others.
struct MacroDayItem: Codable, Equatable {
    var id: String
    /// "meal"; "held", an hour with usual meals to catch up; "now", the hour it is; "hours", open hours in a row.
    var kind: String
    /// Where its + logs.
    var timeMillis: Int64
    /// A meal's card.
    var meal: MacroMealCard?
    /// A held hour's meals.
    var usual: [MacroUsualMeal]
    /// The Now row's.
    var chips: [MacroNowChip]
    /// The open hours.
    var hours: MacroHours?
}

struct MacroMealCard: Codable, Equatable {
    /// The saved meal it is, else "Breakfast", "Lunch", "Dinner", "Snack" or "Drink".
    var title: String
    var startMillis: Int64
    var kcal: Int
    var protein: Int
    /// Nil for a person who has carbs and fat hidden (`MacroSettings.showAllMacros`): then a card has its protein alone.
    var carbs: Int?
    var fat: Int?
    /// Whether all of it is still to come.
    var later: Bool
    /// In the order eaten.
    var foods: [MacroFoodRow]
    /// What its foods are to the saved meals, for its menu.
    var save: MacroMealSave
    /// How long it was after the meal before it that day: only while meal timing is on, on a day whose log can be trusted.
    var gap: MacroGap?
}

struct MacroGap: Codable, Equatable {
    var lasted: MacroDuration
    /// A `GapBand` raw value, for its colour.
    var band: String
    /// "3–5 h".
    var label: String
}

/// A food logged.
struct MacroFoodRow: Codable, Equatable {
    var id: String
    /// As it's said: "Greek yogurt, nonfat".
    var name: String
    /// As the catalog has it: "Yogurt, Greek, plain, nonfat".
    var fullName: String
    /// Its amount: "170 g".
    var caption: String
    var marker: String
    var kcal: Int
    /// Whether its numbers are a guess ("≈").
    var estimate: Bool
    /// Whether its time is still to come.
    var later: Bool
    /// The macro giving most of its calories, "protein", "carbs" or "fat", and its grams. Nil for a food with none.
    var leadMacro: String?
    var leadGrams: Int?
    var timeMillis: Int64
}

/// A day within a sentence, as in "Same as yesterday".
struct MacroRelativeDay: Codable, Equatable {
    var day: String
    /// A `RelativeDay` raw value: "today" and "yesterday", or "date" for one said by its date.
    var said: String
}

/// A usual time with nothing logged near it yet, and what was last eaten then.
struct MacroUsualMeal: Codable, Equatable {
    /// What says which it is to `logAgain`. It's another once what's offered then is.
    var id: String
    /// "Lunch".
    var title: String
    /// Where a tap logs it.
    var timeMillis: Int64
    /// The day it was last eaten.
    var sameAs: MacroRelativeDay
    var kcal: Int
    /// What it was: the saved meal's name, the food's when it was one, else its biggest foods ("Fish, potatoes and oil").
    var name: String
    /// The same for a screen reader, and for saying that it couldn't be saved: a food alone as the catalog has it.
    var fullName: String
    /// The markers of its first three foods.
    var foods: [String]
}

/// A tap from logging something again, on the Now row.
struct MacroNowChip: Codable, Equatable {
    /// What says which it is to `logAgain`, within its visit.
    var id: String
    /// "sameAs", what was eaten around now on a recent day; "meal", a saved one; "food".
    var kind: String
    var name: String
    /// What it is in full, for TalkBack: the food's whole name, or the names of the foods.
    var detail: String?
    /// How many foods a tap logs.
    var foods: Int
    /// The day a "sameAs" was eaten.
    var sameAs: MacroRelativeDay?
    var kcal: Int
}

/// Open hours in a row, each by when it starts, which is where a tap on it logs.
struct MacroHours: Codable, Equatable {
    /// The few offered before the rest are asked for.
    var offered: [Int64]
    /// Whether there are others, for More beside those offered.
    var more: Bool
    /// All of them, by where they fall against the hours the Log tab shows.
    var earlier: [Int64]
    var shown: [Int64]
    var later: [Int64]
}

// MARK: - Actions

/// Something to log again.
struct MacroAgainRequest: Codable, Equatable {
    /// A UUID made for the tap: sent again with the same one, a request is answered again and not done again.
    var action: String
    /// The day on screen; nil is today.
    var day: String?
    var visit: Int
    /// A `MacroAgainKind` raw value.
    var kind: String
    var ids: [String]
    /// When it was eaten. Nil is now, or for a food on another day that day at this time. For a `usual` it's the meal's own time, and only
    /// Kotlin reads it: here the meal goes by its id, at the time it was offered for.
    var toMillis: Int64?
}

/// What a `MacroAgainRequest` logs. Kotlin's names for them are `MacroAgain`, and `macro-again-kinds.json` holds the two to one list.
enum MacroAgainKind: String, CaseIterable {
    /// `ids` are foods, logged on the day on screen.
    case food
    /// `ids` are a meal's foods, logged now.
    case meal
    /// `ids` is the one chip of the `visit`, logged now as that visit was offered it, though it may be over.
    case chip
    /// `ids` is the one `MacroUsualMeal`, logged at its time as the page offered it, whatever its day has had since. Kotlin sends that
    /// time as `toMillis`, to tell its row by, and Swift doesn't read it.
    case usual
    /// The same for the `ids` of a `MacroCatchUpAll`, in one write. Those that are all in already are left alone.
    case allUsual
}

/// Foods to delete.
struct MacroFoodsRequest: Codable, Equatable {
    /// As in `MacroAgainRequest`.
    var action: String
    var ids: [String]
}

/// What an action did, for the line that says so, and what takes it back.
struct MacroReceipt: Codable, Equatable {
    /// A `MacroReceiptKind` raw value.
    var kind: String
    /// The one food's or the meal's; nil for several foods.
    var name: String?
    /// How many foods it did this to, or for "notSaved" and "notUndone" how many it didn't.
    var foods: Int
    /// How many the meal has, when some of them were left out on purpose.
    var of: Int?
    /// How many more there were to do that the store passed over, when it took the rest.
    var unsaved: Int?
    var meals: Int?
    var kcal: Int
    /// Milligrams, in place of the calories of a drink with next to none.
    var caffeine: Int?
    /// Where a move or a copy went: to a day, at its foods' own times or at `toMillis`, to `toNow` or to `toDays`, how many. The day's
    /// `said` is a `PlacedDay` raw value, which has "tomorrow" too.
    var toDay: MacroRelativeDay?
    var toMillis: Int64?
    var toNow: Bool
    var toDays: Int?
    /// The `unsaved` foods of a move, which are where they were and stay picked out.
    var left: [String]?
    var weight: MacroWeight?
    /// What a glass of water or a dose came to.
    var tracker: MacroTrackerNews?
    /// What logging or moving food did to a fast.
    var fast: MacroFastChange?
    /// The calories left of the day it was logged on, for a package logged under the camera, where the page behind can't be seen. Below 0
    /// for what's over. Nil for all else, and without a target.
    var dayLeft: Int?
    /// What `undo` takes to take it back; nil when there's nothing to.
    var undo: Int?
    /// For what was refused, whether trying the same again may do it. Nil for what was done, and when there was nothing to do.
    var canRetry: Bool?
    /// Whether the action had been answered before, and this is that answer again: it has been said.
    var repeated = false
    var status: MacroAppStatus
}

struct MacroFastChange: Codable, Equatable {
    /// A `MacroFastChangeKind` raw value.
    var kind: String
    /// How long the fast ran: "ended".
    var lasted: MacroDuration?
}

enum MacroFastChangeKind: String, CaseIterable {
    case ended
    /// It runs again: the meal that had ended it was moved away.
    case running
}

/// What an action did. Kotlin's names for them are `MacroReceipts`, and `macro-receipt-kinds.json` holds the two to one list.
enum MacroReceiptKind: String, CaseIterable {
    case logged, loggedAgain, loggedMeal, loggedMeals, moved, copied, deleted, mealSaved, mealUpdated, mealDeleted, weighedIn, water
    /// Doses with a time of day's "Take all".
    case dosesTaken
    /// One outside the plan.
    case extraTaken
    case fastStarted
    /// By hand. A fast that food ended is said with the food (`MacroReceipt.fast`).
    case fastEnded
    /// What its own row or button shows (an amount or a time, a weigh-in ignored, used again or deleted, a day marked, a dose tapped, a
    /// fast's goal or start): it has no line of its own and no Undo.
    case saved
    case undone
    /// There was nothing to do: it's in, gone or taken back already.
    case nothing
    /// The store took none of it, or there was no amount to save, and trying again wouldn't change that.
    case notSaved
    /// The store took none of what an Undo would have brought back. The Undo can still be taken, once the store would have it.
    case notUndone
    /// It can't be done any more: the food it was for has been deleted meanwhile, or changed by anything but the amount's own sheet since
    /// that opened, or what an Undo would take back has been changed by something newer, or it's too long ago.
    case tooLate

    /// Whether what was refused may be done when it's tried again. Nil for what isn't a refusal.
    var canRetry: Bool? {
        switch self {
        case .notUndone: true
        case .notSaved, .tooLate: false
        default: nil
        }
    }

    var wrote: Bool { self != .nothing && canRetry == nil }

    /// Those no call answers with yet, and that Kotlin has no words for: it would do them and say nothing. `once` holds the calls to
    /// this and Kotlin's ReceiptTextTest the words, over `macro-receipt-kinds-unsent.json`. A call that brings one takes it out of here.
    static let unsent: Set<MacroReceiptKind> = []
}

/// A weight as it's shown, with a point for its mark.
struct MacroWeight: Codable, Equatable {
    var text: String
    /// "kg" or "lb".
    var unit: String
}
