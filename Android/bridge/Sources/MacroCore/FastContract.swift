import Foundation

// A fast as Kotlin receives it: one to start, or the one that runs, with what the app has to say about either. The mirror of
// `:macro:shared`'s `FastContract.kt`, held to it as `MacroContract.swift` is, by the same rules. The sentences are NutritionEngine's and
// cross whole: who shouldn't fast for long, when to stop and how to break one are said in the same words on every phone.

// MARK: - Reading

struct MacroFastRequest: Codable, Equatable {
    /// The new fast as it's been set up so far. Nil when the sheet opens.
    var draft: MacroFastDraft?
}

/// A fast that's being set up. What comes back is what a tap on Start sends: held to what can be started.
struct MacroFastDraft: Codable, Equatable {
    var goalHours: Int
    /// From the end of the last meal, while there's one to start from.
    var fromLastMeal: Bool
    /// The start picked by hand, which stands while `fromLastMeal` is off or there's no meal. Nil for when the sheet opened.
    var startMillis: Int64?
    /// "I've read this".
    var read: Bool
}

/// The fast's sheet. `new` or `running`, and neither while meal timing is off.
struct MacroFastScreen: Codable, Equatable {
    var today: String
    var revision: Int
    var analysis: Int
    /// When any of this next reads differently though nothing is written: a minute of the fast, a meal logged for later, midnight.
    var asksAgainMillis: Int64?
    var new: MacroNewFast?
    var running: MacroRunningFast?
    /// Why nothing over a day is offered to this person.
    var block: String?
    /// The notes to read once before a fast of over a day, only while they're to be read.
    var safety: MacroFastSafety?
    var phases: [MacroFastPhase]
    var caveat: String
    /// Newest first.
    var past: [MacroPastFast]
}

struct MacroNewFast: Codable, Equatable {
    var draft: MacroFastDraft
    var goal: MacroGoal
    var chips: [MacroGoal]
    /// The stepper's next goals, in hours. Nil at its ends.
    var less: Int?
    var more: Int?
    /// Whether there's a meal in the last day to start from.
    var hasMeal: Bool
    var start: MacroMoment
    /// The earliest start that can be picked.
    var earliestMillis: Int64
    /// What a goal this long works against.
    var notes: [String]
    var salt: String?
    /// Who asks a doctor first. Nil while there's `safety` to read instead.
    var caution: String?
    var canStart: Bool
}

struct MacroRunningFast: Codable, Equatable {
    var id: String
    var lasted: MacroDuration
    /// On the ruler, from 0 to 1.
    var fraction: Double
    var goal: MacroGoal
    /// Nil once the goal is reached.
    var toGo: MacroDuration?
    /// The stepper's next goals, in hours. Nil at its ends.
    var less: Int?
    var more: Int?
    var start: MacroMoment
    /// The earliest start that can be picked.
    var earliestMillis: Int64
    /// How to break a fast this long, from a day on.
    var breaking: String?
    var salt: String?
}

struct MacroFastSafety: Codable, Equatable {
    var whoShouldnt: [String]
    var stop: String
}

/// What's likely happening, hours into a fast (`FastPhase`).
struct MacroFastPhase: Codable, Equatable {
    /// Its number, from 0.
    var phase: Int
    var title: String
    /// "12–24 h".
    var hours: String
    var detail: String
    /// A `MacroPhaseState` raw value.
    var state: String
}

enum MacroPhaseState: String, CaseIterable {
    case passed
    case now
    /// All of them for a fast that hasn't started.
    case ahead
}

struct MacroPastFast: Codable, Equatable {
    var id: String
    var lasted: MacroDuration
    var goal: MacroGoal
    var start: MacroMoment
    /// The day it started on.
    var day: String
    var reached: Bool
}

// MARK: - Starting, ending and changing one

/// Starts the fast that was set up. Its id is the action's, so that it's started once whatever becomes of the answer.
struct MacroFastStart: Codable, Equatable {
    var action: String
    var draft: MacroFastDraft
    /// When it was tapped: tried again later, it's still from then.
    var atMillis: Int64
}

struct MacroFastEnd: Codable, Equatable {
    var action: String
    var id: String
    /// When it was tapped: tried again later, the fast still ends then.
    var atMillis: Int64
}

struct MacroFastEdit: Codable, Equatable {
    var action: String
    /// The fast's. Nil for "read", which is about no one fast.
    var id: String?
    /// A `MacroFastEditKind` raw value.
    var kind: String
    var goalHours: Int?
    var startMillis: Int64?
}

enum MacroFastEditKind: String, CaseIterable {
    /// Another goal, `goalHours`.
    case goal
    /// Another start, `startMillis`.
    case start
    /// The notes for a fast of over a day have been read.
    case read
}

/// Takes a fast that's over off the record.
struct MacroFastDelete: Codable, Equatable {
    var action: String
    var id: String
}
