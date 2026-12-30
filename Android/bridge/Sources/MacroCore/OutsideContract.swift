import Foundation

// What Stadig Macro shows outside its window, as Kotlin receives it: the reminders to come, the fast that runs, and what the widgets say. The
// mirror of `:macro:shared`'s `OutsideContract.kt`, held to it as `MacroContract.swift` is, by the same rules. All of it is said ahead, up to
// where nothing changes any more by itself, and Kotlin writes it down: an alarm, a restart and a widget look it up without Swift. Phases,
// milestones and the times of day are NutritionEngine's words and cross as they are; a number is a number, with its unit beside it.

struct MacroOutside: Codable, Equatable {
    var revision: Int
    var reminders: MacroReminders
    /// The fast that runs, whether or not its reminders are on. Nil when none does, and while meal timing is off.
    var fast: MacroFastNotice?
    var widgets: MacroWidgetReadings
}

// MARK: - Reminders

/// The reminders. One whose time has come isn't among those to come any more, given or not: a phone that's late with it knows by what it was
/// told before, and gives it only if it's still true.
struct MacroReminders: Codable, Equatable {
    /// Those still to come, today's and the next two days', soonest first. Empty while they're off.
    var doses: [MacroDoseReminder]
    /// The running fast's still to come, soonest first. Empty while they're off.
    var fast: [MacroFastReminder]
    /// Yesterday's and today's that have something open still, come or not, with what's open now. One that's in the shade and isn't here is
    /// taken down. One that's late is given as it is here, never naming a dose that's been marked, and not at all when it isn't here.
    var open: [MacroDoseReminder]
    /// Whether they're on. `doses` can't say it, being empty as well with nothing to come, and `open` is as full while they're off: one
    /// that's late isn't given any more once they've been turned off.
    var saysDoses: Bool
    /// The same of the fast's.
    var saysFast: Bool
}

struct MacroDoseReminder: Codable, Equatable {
    /// "dose-2026-12-29-morning", as on iOS. The same when its time of day has been moved to another hour.
    var id: String
    var day: String
    /// When it comes, on the clock of that day, wherever the phone is then.
    var minutes: Int
    /// Until when it's worth giving late, in minutes past the same midnight: about when the next time of day comes. Past 1440 it's the next
    /// day's.
    var untilMinutes: Int
    /// "Morning supplements".
    var title: String
    /// What's open then, which its "Taken" marks.
    var doses: [MacroReminderDose]
    /// The time of day, a `DoseTime` raw value: with it and its `day`, "Taken" is that time's "Take all" (`MacroDoseMark`).
    var time: String
}

/// A dose of a reminder. Its name and its amount are apart, as the phone's decimal mark goes into the amount alone.
struct MacroReminderDose: Codable, Equatable {
    /// The two that name it (`MacroDoseID`).
    var supplement: String
    var dose: String
    var name: String
    var serving: MacroServing
}

struct MacroFastReminder: Codable, Equatable {
    /// As on iOS, with its time in it.
    var id: String
    /// The fast, and which of its hours it is: "phase-12", "goal-16". It's by these two together that a phone knows it's been said, as the id
    /// is another once the fast's start has moved. One that's here is still to come, so it's said again if it was said at an earlier start.
    var fast: String
    var hour: String
    var atMillis: Int64
    /// Until when it's worth giving late: the next one's time, or when the fast is over.
    var untilMillis: Int64
    var title: String
    var text: String
}

// MARK: - The fast

/// The fast that runs, up to when it's over if nobody says anything more: at a meal logged for later, or twelve hours past its goal.
struct MacroFastNotice: Codable, Equatable {
    var id: String
    var overMillis: Int64
    /// From the one now on. There's always one.
    var faces: [MacroFastFace]
}

/// What's shown of a fast from a moment on.
struct MacroFastFace: Codable, Equatable {
    var fromMillis: Int64
    /// From when it counts, and its goal. Both are later in a face from dessert's time on, when some is logged for later.
    var startMillis: Int64
    var goalMillis: Int64
    /// "Fat burning".
    var phase: String
    /// The next one and when it begins. Neither in the last.
    var next: String?
    var nextMillis: Int64?
}

// MARK: - The widgets

struct MacroWidgetReadings: Codable, Equatable {
    var today: MacroLeftDay
    var tomorrow: MacroLeftDay
    /// On any day after that, until the app has been opened.
    var after: MacroLeftReading
    /// How long since the last meal, or into a fast, from now on. Empty with nothing to count from.
    var fast: [MacroFastReading]
    /// While it's off, the fast's widget says so.
    var tracksMealTiming: Bool
}

struct MacroLeftDay: Codable, Equatable {
    var day: String
    /// The day's own first, then one from each time that food logged for later changes it.
    var readings: [MacroLeftReading]
}

/// What's left of a day (`LeftTodayReading`).
struct MacroLeftReading: Codable, Equatable {
    /// Nil for the day's first.
    var fromMillis: Int64?
    /// A `MacroLeftKind` raw value, of the number `kcal` is.
    var kind: String
    var kcal: Int
    var target: Int?
    /// The day's calories, with what's logged for later.
    var eaten: Int
    /// How much of the target that is, for the ruler. Nil without one.
    var fraction: Double?
    /// What `eaten` says: "eaten", or "logged" with some still to come.
    var counted: String
    /// Protein always, carbs and fat where they have a target.
    var macros: [MacroLeftMacro]
    /// "Day 5 of 21".
    var badge: String?
    /// Whether there's been a weigh-in that day.
    var weighed: Bool
}

struct MacroLeftMacro: Codable, Equatable {
    /// "protein", "carbs" or "fat".
    var key: String
    /// A `MacroLeftKind` raw value, never "over".
    var kind: String
    var grams: Int
    var fraction: Double?
}

/// NutritionEngine's `LeftTodayReading.Kind`.
enum MacroLeftKind: String, CaseIterable {
    case left, over, eaten, logged
}

/// What the fast's widget counts from a moment on (`FastReading`). The hours are the phone's to count.
struct MacroFastReading: Codable, Equatable {
    var fromMillis: Int64
    /// Until when, if there's nothing to count from after it. Nil when the next takes over, or it goes on.
    var untilMillis: Int64?
    /// A `MacroFastReadingKind` raw value.
    var kind: String
    var countsFromMillis: Int64
    /// What the ruler ends at.
    var towardMillis: Int64
    /// The fast's goal. Nil between meals.
    var goalHours: Int?
    /// "Fat burning". Nil between meals.
    var phase: String?
    /// iOS's name of its picture.
    var symbol: String
}

/// NutritionEngine's `FastReading.Kind`.
enum MacroFastReadingKind: String, CaseIterable {
    /// Into a fast that was started.
    case fasting
    /// Since the last meal.
    case since
}
