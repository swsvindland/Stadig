import Foundation

// Stadig Lift's Plan as Kotlin receives it: `BridgeJSON` of these values, decoded into `:lift:shared`'s `PlanContract.kt`, which
// mirrors them field for field. Internal, so jextract makes no Java for them; `plan-screen.json`, `plan-screen-empty.json`,
// `plan-day-screen.json`, `program-swap-request.json` and `program-swap-screen.json` in `Android/bridge/Contract` hold the two sides
// to one shape (ContractTests says how to change it). The facts are LiftEngine's (`PlanFacts`, `ThisWeek.sessions`, `Replan`,
// `LiftSnapshot`'s stored day), and the sentences made of them are Kotlin's, as `PlanView` words them on iOS. What a package names (a
// split, a kind of block, a part of a session) and what the engine writes (why the block is as it is) cross as they are. A fact with
// nothing to show is left out, so Kotlin repeats no test of its own.

/// What Plan shows for one moment.
struct PlanScreen: Codable, Equatable {
    /// The block running now. Nil: "No block yet", and the rows of `life` under it.
    var block: PlanBlockView?
    /// Set up, with no block at all: the empty card offers to start the assessment.
    var canStartAssessment: Bool
    /// The card about the next block, under this one.
    var prompt: NextBlockPromptView?
    /// The card that says the plan is out of step: only when something is.
    var replan: ReplanPromptView?
    var options: PlanOptionsView
    /// What the block favours. Nil: no card. Empty: a card that says it's balanced.
    var priorities: [PriorityView]?
    /// Nil without a block.
    var week: PlanWeekView?
    /// The life modes under way or to come, block or none.
    var life: [PlanLifeRow]
}

/// The block running now: its card, why it's as it is, and its days.
struct PlanBlockView: Codable, Equatable {
    var id: String
    /// Its first and last day, as vacations leave them.
    var start: String
    var end: String
    /// What the split is called.
    var split: String
    /// The phase a standard block is for ("Maintenance"), said as its focus. Nil for any other, which goes by its `kind`.
    var phase: String?
    /// What the kind of block is called, "Assessment".
    var kind: String
    /// 1-based, of `weeks`.
    var week: Int
    var weeks: Int
    /// Why it deloads when it does, where that isn't as planned.
    var deloadReason: String?
    /// A bar for each of its weeks, in order.
    var bars: [WeekBarView]
    /// Its days, in the program's order.
    var days: [PlanDayCard]
    /// The day that comes next.
    var nextDayID: String?
    /// What a session of it is planned for.
    var minutes: Int
    /// Why this plan.
    var headline: String
    var reasons: [String]
    /// How sure the plan is, when there's little to go on.
    var confidence: String?
}

/// One of the block's weeks (`PlanFacts.WeekBar`).
struct WeekBarView: Codable, Equatable {
    /// 1-based. The deload goes by its name instead.
    var number: Int
    var deload: Bool
    /// Its share of the block's heaviest load, 0 to 1.
    var height: Double
    /// The one thing said under its name: "away", "now", "done" or "heaviest".
    var state: String?
    var current: Bool
    var done: Bool
    /// A vacation falls in it.
    var away: Bool
}

/// A day of the block on its card, as a session now would run it.
struct PlanDayCard: Codable, Equatable {
    var dayID: String
    var name: String
    /// The session's time. Mobility comes after it.
    var minutes: Int
    /// Nil when the day offers none.
    var mobilityMinutes: Int?
    var next: Bool
    var lifts: [PlanLiftView]
    /// What else is in it, but mobility.
    var extras: [PlanExtraView]
    var heat: PlanHeatView?
}

/// A lift on a day's card: "3 × 5–8" in the first week.
struct PlanLiftView: Codable, Equatable {
    var name: String
    var sets: Int
    /// "5–8".
    var reps: String
    /// The weeks it ends in a rest-pause or drop set, or its fast sets, in the engine's words.
    var line: String?
}

/// Another part of a day, by what it's called.
struct PlanExtraView: Codable, Equatable {
    var label: String
    var minutes: Int
}

/// The sauna or steam room after a session, where the gym has one and the session is long enough to end in it.
struct PlanHeatView: Codable, Equatable {
    /// The room, for its page.
    var exerciseID: String
    var name: String
    var minutes: Int
}

/// The card about the next block.
struct NextBlockPromptView: Codable, Equatable {
    /// "waiting" (already planned, with `start` and `headline`), or why it can be planned now: "assessmentDone", "assessmentEarly" or
    /// "wrappingUp".
    var kind: String
    var start: String?
    var headline: String?
}

/// What no longer fits the plan, and what rebuilding it would do.
struct ReplanPromptView: Codable, Equatable {
    /// The next block is the one out of step, not this one.
    var waiting: Bool
    /// This block would be rebuilt from today, not from a later day.
    var fromToday: Bool
    /// A sentence of the engine's each, never none.
    var reasons: [String]
}

/// What the header's menu has besides the life modes.
struct PlanOptionsView: Codable, Equatable {
    var planNextBlock: Bool
    /// What a replan is there (`ReplanTarget.Offer`): "waiting" rebuilds the next block, "startNext" starts it, "thisBlock" rebuilds this
    /// one. Nil when it isn't offered.
    var replan: String?
    /// "Prioritise automatically".
    var autoPrioritise: Bool
}

/// Something the block does more or less of (`PlanFacts.Priority`).
struct PriorityView: Codable, Equatable {
    var label: String
    /// Begins in lower case when `less`, to follow "Less of it: ".
    var reason: String
    var less: Bool
    /// The score it moves, when there is one.
    var score: Int?
}

/// This week's sessions.
struct PlanWeekView: Codable, Equatable {
    /// Of the rows, and of the sessions the week has. Nil when nothing comes next.
    var done: Int
    var planned: Int?
    /// The ones done, then the ones to come.
    var rows: [PlanSessionRow]
}

struct PlanSessionRow: Codable, Equatable {
    var day: String
    var title: String
    /// What it took once done, what it's planned for before.
    var minutes: Int
    /// "done", "today" or "planned".
    var state: String
    /// The day of the block it opens. Nil for one that's done: that opens its record, `sessionID`, instead.
    var dayID: String?
    var sessionID: String?
}

/// A life mode under way or to come.
struct PlanLifeRow: Codable, Equatable {
    /// What opens it in the life mode sheet.
    var periodID: String
    /// "vacation", "crunch", "injury" or "illness".
    var kind: String
    var start: String
    /// Nil while it's open-ended.
    var end: String?
}

/// A day in full.
struct PlanDayScreen: Codable, Equatable {
    /// Nil when the block or the day has gone: the page closes.
    var day: PlanDayView?
}

struct PlanDayView: Codable, Equatable {
    /// What a swap names, with the slot's id.
    var mesocycleID: String
    var dayID: String
    var name: String
    var minutes: Int
    /// Nil when the day offers none.
    var mobilityMinutes: Int?
    var liftCount: Int
    /// A card each, in the session's order.
    var blocks: [PlanDayBlock]
    /// The card after them, under `recoveryLabel`.
    var heat: PlanHeatView?
    var recoveryLabel: String
    /// What didn't fit and is offered as quests, by title.
    var overflow: [String]
}

/// One part of a day.
struct PlanDayBlock: Codable, Equatable {
    /// What the part is called, "Main lifts".
    var label: String
    var minutes: Int
    /// After the session and not part of its time.
    var optional: Bool
    var slots: [PlanSlotView]
}

/// An exercise in a day, and what's asked of it.
struct PlanSlotView: Codable, Equatable {
    var slotID: String
    var exerciseID: String
    var name: String
    /// Whether it can be swapped for the rest of the block: a lift.
    var swaps: Bool
    /// The sets in each week, when they change. This, the rest and the safety are a lift's only.
    var weekSets: [Int]?
    var restSeconds: Int?
    /// How hard it can be pushed, "fail with setup": lowercased, as it's said after the rest.
    var safety: String?
    /// The weeks it ends in a rest-pause or drop set, or its fast sets, in the engine's words.
    var line: String?
    /// Why it's here, when that isn't obvious.
    var reason: String?
    /// The drill done in its rests, by name.
    var filler: String?
    /// Nil for one that asks for nothing but doing it.
    var amount: SlotAmountView?
}

/// What a slot asks for (`SlotPlan.Amount`): cardio's own summary in `text`; a lift's sets, the fewest and the most in a week (`low` and
/// `high`, which can be the same), and its `reps`; or the `seconds` of a timed one.
struct SlotAmountView: Codable, Equatable {
    var text: String?
    var low: Int?
    var high: Int?
    var reps: String?
    var seconds: Int?
}

/// Which slot of the block to find replacements for.
struct ProgramSwapRequest: Codable, Equatable {
    var mesocycleID: String
    var dayID: String
    var slotID: String
}

/// What a lift can be swapped for, for the rest of the block.
struct ProgramSwapScreen: Codable, Equatable {
    /// The exercise there now. Nil when the slot has gone, or holds nothing that swaps: the sheet closes.
    var current: String?
    /// The best fits in the person's usual gym, best first.
    var options: [SwapOption]
}
