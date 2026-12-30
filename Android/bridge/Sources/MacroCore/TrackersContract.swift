import Foundation

// What's tracked beside the food, as Kotlin receives it: water and caffeine, the day's doses, and when meals were. The mirror of
// `:macro:shared`'s `TrackersContract.kt`, held to it as `MacroContract.swift` is, by the same rules. A number is sent as one, already
// rounded to the digits it's shown with, and beside it the unit or the word it's said with: Kotlin writes both as the phone does.

// MARK: - Shared shapes

/// "3 h 10 m": the parts there are, in this order (`DurationParts`). Kotlin adds the letters.
struct MacroDuration: Codable, Equatable {
    var days: Int?
    var hours: Int?
    var minutes: Int?
}

/// A fast's goal (`FastGoal`): "16 h", or "3 days" when `days` says so.
struct MacroGoal: Codable, Equatable {
    var hours: Int
    var days: Int?
}

/// A time, and whether it's on the day it's said on. On another it's said with its weekday.
struct MacroMoment: Codable, Equatable {
    var millis: Int64
    var onToday: Bool
}

/// How much of a supplement: 2 and "softgels", 0.5 and "tsp". The word is already one or many (`SupplementServing.word`).
struct MacroServing: Codable, Equatable {
    var count: Double
    var unit: String
}

// MARK: - Reading

struct MacroTrackersRequest: Codable, Equatable {
    /// Nil for today.
    var day: String?
}

/// What's tracked on a day. Each is nil while it's off, and all of it on a day ahead.
struct MacroTrackers: Codable, Equatable {
    var revision: Int
    var analysis: Int
    var today: String
    var day: String
    var past: Bool
    /// When any of this next reads differently though nothing is written: a minute of a fast, another time of day, midnight. Nil when
    /// nothing will.
    var asksAgainMillis: Int64?
    var drinks: MacroDrinks?
    var doses: MacroDoses?
    /// Today's alone.
    var lastMeal: MacroLastMeal?
    /// The fast into the day. Nil too when the days it spans aren't logged in full.
    var overnight: MacroOvernight?
}

struct MacroDrinks: Codable, Equatable {
    var total: MacroQuantity
    var target: MacroQuantity
    /// How much of the total is coffee, juice and the like, from the food log. Nil for none.
    var fromDrinks: MacroQuantity?
    /// On the ruler, from 0 to 1.
    var fraction: Double
    /// Today's tile, whose two numbers are in one unit: 1.25 of 3 "L".
    var tileTotal: Double
    var tileTarget: Double
    var tileUnit: String
    var glasses: [MacroGlass]
    /// Today's.
    var caffeine: MacroCaffeineDay?
    /// A past day's milligrams. Nil for none.
    var caffeineTaken: Int?
    /// Today's, when there's something to do.
    var advice: MacroCaffeineAdvice?
    /// Whether a cut-back is running.
    var cuttingBack: Bool
    /// The standard drinks. Empty while the USDA catalog isn't there.
    var quick: [MacroQuickDrink]
    /// The person's own, most logged first.
    var usual: [MacroUsualDrink]
}

/// Water that one tap adds: "Glass", or 8 "oz" for somebody who drinks in ounces.
struct MacroGlass: Codable, Equatable {
    /// What a tap sends back.
    var ml: Double
    var name: String?
    var size: MacroQuantity?
    /// How much it is, for somebody who hears the button.
    var volume: MacroQuantity
}

struct MacroCaffeineDay: Codable, Equatable {
    /// Milligrams.
    var total: Int
    /// The day's limit, or the week's step of a cut-back.
    var limit: Int
    /// On the ruler, from 0 to 1.
    var fraction: Double
    var over: Bool
    var lastMillis: Int64?
    /// Milligrams still active at bedtime, when that's worth a number.
    var atBedtime: Int?
}

/// The one thing to do about today's caffeine (`CaffeineAdvice`).
struct MacroCaffeineAdvice: Codable, Equatable {
    /// A `MacroAdviceKind` raw value.
    var kind: String
    /// The limit that's passed or this week's step, what's left at bedtime, or the week's average.
    var mg: Int
    /// The cut-back's goal, and the day it holds from: "step".
    var goal: Int?
    var day: String?
    /// Bedtime, and the time before which less is left at it: "bedtime".
    var bedtimeMillis: Int64?
    var cutoffMillis: Int64?
}

enum MacroAdviceKind: String, CaseIterable {
    /// Over the day's limit.
    case over
    /// Over the week's step of a cut-back.
    case overStep
    case bedtime
    case step
    case average
}

struct MacroQuickDrink: Codable, Equatable {
    /// What a tap sends back.
    var id: String
    /// Which it is, for its picture: "coffee", "espresso", "tea" or "green-tea".
    var kind: String
    var name: String
}

struct MacroUsualDrink: Codable, Equatable {
    /// What a tap sends back.
    var id: String
    var name: String
    /// As it was logged: "1 can".
    var amount: String
}

/// A day's doses (`SupplementPlan.due`) and what they come to (`DoseSummary`).
struct MacroDoses: Codable, Equatable {
    var taken: Int
    var skipped: Int
    var open: Int
    /// Whether there are doses and all are marked: then `count` is what was taken, and until then what's left to take.
    var allMarked: Bool
    var count: Int
    var times: [MacroDoseTime]
    /// Taken outside the plan.
    var extras: [MacroExtraDose]
    /// The supplements still to take, for the tile, and all of the day's, for the line it folds to.
    var openNames: [String]
    var names: [String]
    /// What an extra dose can be of.
    var canTake: [MacroStackName]
}

struct MacroDoseTime: Codable, Equatable {
    /// A `DoseTime` raw value.
    var time: String
    var label: String
    /// Whether it's the time of day it is now.
    var isNow: Bool
    /// Taken or skipped.
    var done: Int
    var total: Int
    var open: Int
    var doses: [MacroDueDose]
}

struct MacroDueDose: Codable, Equatable {
    /// The two that name it (`MacroDoseID`).
    var supplement: String
    var dose: String
    var name: String
    var serving: MacroServing
    /// A `MacroDoseState` raw value.
    var state: String
    var takenMillis: Int64?
}

struct MacroExtraDose: Codable, Equatable {
    var id: String
    var name: String
    var serving: MacroServing
    var takenMillis: Int64
}

struct MacroStackName: Codable, Equatable {
    var id: String
    var name: String
    /// A `SupplementForm` raw value, for its picture.
    var form: String
}

/// The running fast against its goal, or how long it is since the last meal.
struct MacroLastMeal: Codable, Equatable {
    /// A `MacroMealClock` raw value.
    var kind: String
    /// Nil for "none".
    var lasted: MacroDuration?
    /// The fast on the ruler, from 0 to 1.
    var fraction: Double?
    var goal: MacroGoal?
    var goalReached: Bool
    /// "lunch" or "snack", for "Since lunch" when it's named and "Since your snack" when it isn't.
    var meal: String?
    var isNamed: Bool
}

enum MacroMealClock: String, CaseIterable {
    case fasting
    case since
    /// No meal in the last week.
    case none
}

struct MacroOvernight: Codable, Equatable {
    var lasted: MacroDuration
    var from: MacroMoment
    var toMillis: Int64
}

// MARK: - Marking and logging

/// Marks doses on the day their page showed.
struct MacroDoseMark: Codable, Equatable {
    var action: String
    var day: String
    /// What to mark them, a `MacroDoseState` raw value: "open" takes the mark off.
    var state: String
    var doses: [MacroDoseID]
    /// The time of day whose "Take all" it is, a `DoseTime` raw value. Nil for a tap on one dose.
    var time: String?
}

struct MacroDoseID: Codable, Equatable {
    var supplement: String
    var dose: String
}

enum MacroDoseState: String, CaseIterable {
    /// Not marked, so not known either way.
    case open
    case taken
    case skipped
}

/// One dose more than the plan has.
struct MacroExtraRequest: Codable, Equatable {
    var action: String
    var day: String
    var supplement: String
}

/// Deletes doses taken outside the plan.
struct MacroDosesRequest: Codable, Equatable {
    var action: String
    var ids: [String]
}

struct MacroWaterRequest: Codable, Equatable {
    var action: String
    var day: String
    /// A `MacroGlass`'s.
    var ml: Double
}

/// Logs a drink that was offered: one of the two.
struct MacroDrinkRequest: Codable, Equatable {
    var action: String
    var day: String
    /// A `MacroQuickDrink`'s id.
    var quick: String?
    /// A `MacroUsualDrink`'s id.
    var usual: String?
}

/// What a receipt says of something tracked.
struct MacroTrackerNews: Codable, Equatable {
    /// "water": how much.
    var volume: MacroQuantity?
    /// "dosesTaken": how many, and which time of day's, as it's said in a sentence: "morning".
    var doses: Int?
    var time: String?
    /// "extraTaken": how much of what the receipt names.
    var serving: MacroServing?
    /// "fastStarted": when it began, and toward what.
    var from: MacroMoment?
    var goal: MacroGoal?
    /// "fastEnded": how long it ran.
    var lasted: MacroDuration?
}
