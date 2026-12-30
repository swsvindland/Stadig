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
    /// The areas to bring up, by their labels.
    var focus: [String]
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

// MARK: - The next block

/// What the next block's sheet asks for.
struct NextBlockRequest: Codable, Equatable {
    /// "show" a plan, answer the question with "phase", or "start" the plan on screen.
    var action: String
    /// To rebuild a block (`PlanOptionsView.replan` says which), not plan the next one.
    var replan: Bool
    /// phase: the `id` of one of the question's `phases`.
    var phase: String?
    /// The plan on screen, by its `previewID`: with start, and with show when the sheet is made again, for the same plan.
    var previewID: String?
}

/// The next block's sheet.
struct NextBlockScreen: Codable, Equatable {
    /// "question" (with `phases`), "plan" (with `plan`), or "nothing": there's no block to rebuild, or nobody to plan for.
    var kind: String
    /// "Right now, are you…", in order. Empty without the question.
    var phases: [ChoiceOption]
    /// Why the next block is planned as it is, in the engine's words. Nil for a replan, which says what it does.
    var reason: String?
    /// What a replan does. Nil for the next block.
    var replan: ReplanEffectView?
    var plan: NextBlockPlanView?
    /// The status after this call, always: the question's answer is saved before there's a plan to start.
    var status: AppStatus
    /// `plan` is saved, now or by an earlier call: the sheet closes. After the app was killed it comes without `reason` and `replan`.
    var done: Bool
}

/// What a replan does to the plan, for its title and the sentence under it.
struct ReplanEffectView: Codable, Equatable {
    /// Which block it is, as `PlanOptionsView.replan` names it: "waiting", "startNext" or "thisBlock".
    var title: String
    /// Which sentence (`ReplanTarget.Effect`): "afterDeload", "waiting", "inPlace" or "cutShort".
    var effect: String
    /// The first day it's rebuilt from.
    var start: String
    var startsToday: Bool
}

/// A block as it's planned, to be read before it's started.
struct NextBlockPlanView: Codable, Equatable {
    var previewID: String
    /// What the split is called.
    var split: String
    /// The deload comes after them.
    var loadingWeeks: Int
    /// What a session of it is planned for.
    var minutes: Int
    var headline: String
    /// "Why?"
    var reasons: [String]
    /// How sure the plan is, when there's little to go on.
    var confidence: String?
    /// A week of it, in order.
    var days: [NextBlockDayView]
}

struct NextBlockDayView: Codable, Equatable {
    var name: String
    /// The session's time. Mobility comes after it.
    var minutes: Int
    /// Nil when the day offers none.
    var mobilityMinutes: Int?
    /// By name.
    var lifts: [String]
}

// MARK: - A tap that writes

/// A tap on Plan, Program or an exercise's page. Each action takes the fields it names, and the rest are nil. It says what should be true,
/// so the same one twice changes nothing more.
struct PlanAnswer: Codable, Equatable {
    /// swap, unswap, prioritise, startAssessment, setAside, allowBack, ruleOut or allow. unswap is a swap's Undo.
    var action: String
    /// swap and unswap: which slot, as `ProgramSwapRequest` names it.
    var mesocycleID: String?
    var dayID: String?
    var slotID: String?
    /// swap: the exercise to have there. unswap: the one to take out again, which is all it does. setAside, allowBack, ruleOut and allow: which one.
    var exerciseID: String?
    /// ruleOut and allow: the injury that has a say about it.
    var periodID: String?
    /// prioritise: on or off.
    var on: Bool?
}

// MARK: - The session's bar

/// What the bar over the tabs says of the session in progress.
struct LiveBarScreen: Codable, Equatable {
    /// Nil with no session: no bar.
    var live: LiveBarView?
}

struct LiveBarView: Codable, Equatable {
    /// When the rest being taken ends. Nil when there's none.
    var restEndsAtMillis: Int64?
    /// The exercise in front, by name: what the bar says once the rest is over, so it's here during one too. Nil when every set is done,
    /// and it says "Finish session".
    var next: String?
}
