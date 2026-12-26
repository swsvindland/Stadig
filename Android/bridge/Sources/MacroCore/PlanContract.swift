import Foundation

// The Plan tab, Replan, "Choose a different phase" and the weekly check-ins as Kotlin receives them: the mirror of
// `:macro:shared`'s `PlanContract.kt`, held to it as `MacroContract.swift` is, by the same rules. Every sentence in them is
// NutritionEngine's, as on iOS; what is only a number, a day or a name of a case is worded by Kotlin. A day is `Day.iso`, and a
// pace is a percent of body weight a week with its sign, to two decimals.

/// The Plan tab. With a plan it has `phase`, `targets`, `year` and `nextCheckIn`; without one, the `assessment` and the
/// `recommendation`, with the `targets` only when they're the person's own. Before setup there's none of it.
struct MacroPlanScreen: Codable, Equatable {
    /// What the store's writes and the finished analyses had come to (`MacroAppStatus`) when this was made.
    var revision: Int
    var analysis: Int
    var place: MacroPlanPlace
    /// Whether there's a plan for Replan to plan again.
    var canReplan: Bool
    /// "Planned for Leaner; your goals are now Stronger."; nil while the plan is for the goals as they are.
    var goals: String?
    /// What the plan's decision week decided, while it runs.
    var decision: MacroPlanDecision?
    /// The change the week's check-in found. Never together with `next`.
    var check: MacroOffer?
    /// What comes after a finished plan.
    var next: MacroOffer?
    var phase: MacroPhaseCard?
    var targets: MacroTargetsCard?
    var year: MacroYear?
    var nextCheckIn: MacroNextCheckIn?
    /// The waist cuts run to, with Leaner among the goals and a tape to tell how far it is.
    var finishLine: MacroFinishLine?
    var assessment: MacroAssessment?
    var maintenance: MacroMaintenance?
    var recommendation: MacroOffer?
    /// The life modes that run or are ahead, with a plan and without. Nil before setup.
    var life: [MacroLifeRow]?
}

/// What the line over the page's title says.
struct MacroPlanPlace: Codable, Equatable {
    /// "phase" (its first and last day, `start` and `end`), "assessment" (`day` of `of`) or "plan".
    var kind: String
    var start: String?
    var end: String?
    var day: Int?
    var of: Int?
}

/// What the plan's decision week decided, and why.
struct MacroPlanDecision: Codable, Equatable {
    /// The plan's id, for what is answered to it.
    var plan: String
    /// "After this week".
    var title: String
    var detail: String
    /// Whether Keep cutting is offered.
    var keepCutting: Bool
}

/// A plan put before the person, to start or to leave.
struct MacroOffer: Codable, Equatable {
    /// The offer's own, made when it was worked out: it isn't the plan's id, since a plan check has the running plan's. Starting
    /// names it, so what starts is what was on screen.
    var id: String
    /// "recommended", "early" (the assessment isn't over, so there's nothing to start yet), "finished" (what follows a plan
    /// that's over), "check" (the change the week's check-in found) or "replan".
    var kind: String
    /// The id of the week's check-in that found a check, which Keep my plan is for (`MacroPlanChange.of`). Nil for any other.
    var checkIn: String?
    var headline: String
    /// The goals it's for, which Replan alone says.
    var goals: String?
    /// The phases to show; a check's are those still to run.
    var phases: [MacroPhaseChip]
    /// The plan's long view; nil for a check, which doesn't say it.
    var arc: String?
    var reasons: [String]
    var confidence: String?
    /// Whether starting it puts the plan's targets in place of the person's own today (`MacroAnalysis.ownTargetsGiveWay`).
    var givesWay: Bool
}

/// One phase of an offer.
struct MacroPhaseChip: Codable, Equatable {
    var label: String
    var weeks: Int
    /// Nil for a phase that holds weight.
    var percent: Double?
    /// A `PhaseKind.Energy` raw value, for its colour: "deficit", "maintenance" or "surplus".
    var energy: String
}

/// The phase in force.
struct MacroPhaseCard: Codable, Equatable {
    var label: String
    /// Which week today is in, from 1, and how many there are.
    var week: Int
    var weeks: Int
    /// The pace, 0 included ("0% a week"); nil when it has none to show.
    var percent: Double?
    /// A ruler a week, each 0 to 1.
    var filled: [Double]
    /// The weeks with a label, from 1.
    var labels: [Int]
    /// Whether weeks without one are among them, so that a label can run on over its neighbours.
    var sparse: Bool
    /// The phase next week starts, from the Sunday its check-in is made.
    var next: MacroNextPhase?
    /// How far the finish line is: "6 cm to your finish line".
    var progress: String?
}

/// "Lean bulk from Monday".
struct MacroNextPhase: Codable, Equatable {
    var label: String
    var day: String
}

/// Today's targets as Plan has them: the plan's, or the person's own over it or over the assessment.
struct MacroTargetsCard: Codable, Equatable {
    /// Whether there's a plan behind them, whose `reasons` "Why?" shows.
    var hasPlan: Bool
    /// Nil on a day without a target.
    var kcal: Int?
    /// Whether carbs and fat are shown beside protein.
    var allMacros: Bool
    /// Grams; nil where the day has no target. Carbs and fat are nil too when they aren't shown.
    var protein: Int?
    var carbs: Int?
    var fat: Int?
    var nextWeek: MacroNextWeek?
    /// Nil while the targets are the plan's.
    var own: MacroOwnLine?
    /// Why the day's targets aren't the phase's: a trip, an illness.
    var note: String?
    var trend: MacroTrend
    var reasons: [String]
    var confidence: String?
}

/// Next week's numbers, from the Sunday its check-in is made: those said, the others nil.
struct MacroNextWeek: Codable, Equatable {
    /// The day they start.
    var day: String
    var kcal: Int?
    var protein: Int?
    var carbs: Int?
    var fat: Int?
}

/// The line under the person's own targets.
struct MacroOwnLine: Codable, Equatable {
    /// Nil when they're from today.
    var since: String?
    /// An `OwnTargetsLine`. "plan": the plan would set `kcal` and `protein`. "maintenance": the assessment sets none, and `kcal` is
    /// maintenance so far.
    var source: String
    var kcal: Int
    var protein: Int?
}

/// The weight's trend, and how that sits against what's aimed for.
struct MacroTrend: Codable, Equatable {
    /// "none" (weigh in and it shows), "change" (with `verdict` and `words` once there's one to give) or "aims" (the person's own
    /// targets aim for `aim`, or to hold when that's nil).
    var kind: String
    /// A week's, with its sign: "-0.40".
    var change: MacroWeight?
    var aim: MacroWeight?
    /// A `PhasePace.Verdict` raw value, for its colour: "onPace", "faster", "slower" or "offCourse".
    var verdict: String?
    /// The verdict in words: "On pace."
    var words: String?
}

/// The phases from today on, on one line.
struct MacroYear: Codable, Equatable {
    /// The day the last one ends, said as its month; nil when there's only one.
    var until: String?
    var parts: [MacroYearPart]
    var arc: String
}

struct MacroYearPart: Codable, Equatable {
    var label: String
    /// Today is in it.
    var now: Bool
    var weeks: Int
    /// Its share of the line, against the others'.
    var weight: Double
    var start: String
    /// Whether it starts soon enough to say the day, and not only the month.
    var near: Bool
}

/// When the next weekly check-in is.
struct MacroNextCheckIn: Codable, Equatable {
    var day: String
    /// A `NextCheckInFacts.When` raw value: "today", "week" (said as its weekday) or "later" (as its date).
    var when: String
    /// Whether it leaves the person's own targets as they are.
    var keepsYours: Bool
}

/// The assessment while it runs, and once it's over until a plan starts.
struct MacroAssessment: Codable, Equatable {
    var day: Int
    var of: Int
    /// How far through it is, 0 to 1.
    var fraction: Double
    var learned: [String]
    /// Whether the person eats to their own targets through it.
    var own: Bool
}

/// What a day burns, and how sure that is.
struct MacroMaintenance: Codable, Equatable {
    var kcal: Int
    var low: Int
    var high: Int
    /// "Getting there".
    var label: String
    /// A `MaintenanceEstimate.Sureness` raw value, for the label's colour: "good", "fair" or "wide".
    var sureness: String
    /// A `MaintenanceEstimate.Basis` raw value: "formula", "blended" or "data" (`days` complete days of it).
    var basis: String
    var days: Int
    var bar: MacroRangeBar
}

/// The likely range on a ruler, each place on it 0 to 1.
struct MacroRangeBar: Codable, Equatable {
    var low: Double
    var high: Double
    var value: Double
    /// Where the formula's guess is.
    var formula: Double
}

// MARK: - Replan and the chooser

struct MacroReplanRequest: Codable, Equatable {
    /// The offer the sheet already has, to get it again (a rotation). Nil as it opens, which plans again.
    var held: String?
}

struct MacroReplanScreen: Codable, Equatable {
    /// Nil when there's nothing to plan from.
    var offer: MacroOffer?
}

struct MacroChooserRequest: Codable, Equatable {
    /// The offer the phase is chosen over.
    var over: String
}

/// "Choose a different phase", and a mini-cut's lengths behind it.
struct MacroChooserScreen: Codable, Equatable {
    /// The offer these are for: the one asked about, or what's on offer now when that one isn't any more.
    var over: String
    /// Whether the person's own targets are on, which a plan's take over from.
    var own: Bool
    var kinds: [MacroPhaseKind]
    var lengths: [MacroCutLength]
}

/// A phase that can be chosen.
struct MacroPhaseKind: Codable, Equatable {
    /// A `PhaseKind` raw value.
    var id: String
    var label: String
    var recommended: Bool
    /// Whether choosing it asks how long it runs, one of the screen's `lengths`, before it starts.
    var asksLength: Bool
}

/// How long a mini-cut can run, from today.
struct MacroCutLength: Codable, Equatable {
    /// "trip", or "weeks.4".
    var id: String
    /// "Until your trip · 3 weeks", or "4 weeks".
    var label: String
    var end: String
    /// Whether it runs to the day before the person's trip.
    var trip: Bool
    /// The one chosen to begin with.
    var chosen: Bool
}

// MARK: - Starting a plan

/// Starts what's on offer, or a phase chosen over it.
struct MacroPlanStart: Codable, Equatable {
    /// The tap's own. Another tap has another, and only trying the same one again sends it once more.
    var action: String
    /// The offer's id.
    var offer: String
    /// What was chosen over it: a `MacroPhaseKind`'s id, or for one that asks how long, a `MacroCutLength`'s. Nil starts the offer.
    var choice: String?
}

/// What a tap that changes the plan, or the week's check-in under it, came to.
enum MacroPlanResultKind: String, CaseIterable {
    /// The change is in.
    case saved
    /// There was nothing to do: the very same has been done already, and it stands.
    case nothing
    /// What was tapped isn't there any more, after a new day, another zone, other numbers, another plan or another check-in, or since
    /// the app was ended. Nothing was saved, and the page has what there is.
    case changed
    /// The store has a copy from a newer version of the app, and kept it. Trying again would come to the same.
    case notSaved
}

struct MacroPlanResult: Codable, Equatable {
    /// A `MacroPlanResultKind` raw value.
    var result: String
    /// The actions of earlier changes that stopped half way and have nothing left to save now, as they were sent: the rest of a start
    /// goes in before any later change, whatever becomes of that one. What was said of their failing is over.
    var finished: [String]
    /// As it is after it.
    var status: MacroAppStatus
}

// MARK: - Changing a plan

/// What a button on a card of Plan's or Today's asks for.
enum MacroPlanChangeKind: String, CaseIterable {
    /// Keep my plan, over the change the week's check-in found.
    case keepPlan
    /// Got it: the week's check-in put away on Today.
    case gotIt
    /// Keep cutting, over a decision the data made.
    case keepCutting
    /// Not now, to changing the goal at the finish line.
    case notNow
    /// Change goal, at the finish line.
    case changeGoal
}

/// A tap on one of those buttons.
struct MacroPlanChange: Codable, Equatable {
    /// The tap's own, as `MacroPlanStart`'s is.
    var action: String
    /// A `MacroPlanChangeKind` raw value.
    var kind: String
    /// What it was tapped on: the check-in's id for `keepPlan` and `gotIt`, the plan's for the rest.
    var of: String
}

// MARK: - The weekly check-ins

/// The weekly check-ins as Plan lists them, under what a day burns.
struct MacroCheckInsScreen: Codable, Equatable {
    /// What the store's writes and the finished analyses had come to (`MacroAppStatus`) when this was made.
    var revision: Int
    var analysis: Int
    /// Nil before setup.
    var maintenance: MacroMaintenance?
    /// The last eight, newest first.
    var rows: [MacroCheckInRow]
    /// There were others before them.
    var more: Bool
}

/// One week's.
struct MacroCheckInRow: Codable, Equatable {
    var id: String
    var day: String
    /// Whether its numbers are the person's own.
    var own: Bool
    var kcal: Int
    var reason: String
    /// How the week felt, as it was answered: "Hunger: A lot · Keep going: Yes". Nil without an answer, and on the one with `questions`.
    var said: String?
    /// On the one that can still be answered, while a cut asks.
    var questions: MacroWeekQuestions?
}

/// How the week felt, to be answered on a check-in.
struct MacroWeekQuestions: Codable, Equatable {
    /// The check-in's id.
    var checkIn: String
    var questions: [MacroWeekQuestion]
}

struct MacroWeekQuestion: Codable, Equatable {
    /// "hunger", "tiredness" or "keepGoing".
    var id: String
    /// "How hungry were you?"
    var text: String
    /// Said before each answer by a screen reader: "How hungry".
    var spoken: String
    var choices: [MacroChoice]
    /// The answer given, one of the `choices`' ids.
    var chosen: String?
}

/// One answer to one question.
struct MacroWeekAnswer: Codable, Equatable {
    /// The tap's own, as `MacroPlanStart`'s is.
    var action: String
    /// The id of the check-in it was given on.
    var checkIn: String
    /// A `MacroWeekQuestion`'s id.
    var question: String
    /// The answer wanted, not the chip that was tapped, so that a second tap can't take it back. Nil takes it back.
    var choice: String?
}
