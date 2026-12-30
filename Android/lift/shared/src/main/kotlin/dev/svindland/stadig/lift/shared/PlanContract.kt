package dev.svindland.stadig.lift.shared

import kotlinx.serialization.Serializable

// Plan as Swift has it: the mirror of LiftCore's PlanContract.swift, field for field, decoded strictly with BridgeJson.
// The plan-*.json, program-swap-*.json, next-block-*.json and live-bar.json files in Android/bridge/Contract hold the two to one
// shape (ContractTests in Swift, ContractTest here); to change it, change Swift's types first, then these to match.
//
// Swift decides what is shown: a fact with nothing to show is null here, and a screen draws what isn't. What the engine names or
// writes (a split, a kind of block, a part of a session, why the block is as it is) comes as text; the sentences made of the
// facts are this app's.

/** What Plan shows for one moment. */
@Serializable
data class PlanScreen(
    /** The block running now. Null: "No block yet", and the rows of [life] under it. */
    val block: PlanBlockView?,
    /** Set up, with no block at all: the empty card offers to start the assessment. */
    val canStartAssessment: Boolean,
    /** The card about the next block, under this one. */
    val prompt: NextBlockPromptView?,
    /** The card that says the plan is out of step: only when something is. */
    val replan: ReplanPromptView?,
    val options: PlanOptionsView,
    /** What the block favours. Null: no card. Empty: a card that says it's balanced. */
    val priorities: List<PriorityView>?,
    /** Null without a block. */
    val week: PlanWeekView?,
    /** The life modes under way or to come, block or none. */
    val life: List<PlanLifeRow>,
)

/** The block running now: its card, why it's as it is, and its days. */
@Serializable
data class PlanBlockView(
    val id: String,
    /** Its first and last day, as vacations leave them. */
    val start: String,
    val end: String,
    /** What the split is called. */
    val split: String,
    /** The phase a standard block is for ("Maintenance"), said as its focus. Null for any other, which goes by its [kind]. */
    val phase: String?,
    /** What the kind of block is called, "Assessment". */
    val kind: String,
    /** 1-based, of [weeks]. */
    val week: Int,
    val weeks: Int,
    /** Why it deloads when it does, where that isn't as planned. */
    val deloadReason: String?,
    /** A bar for each of its weeks, in order. */
    val bars: List<WeekBarView>,
    /** Its days, in the program's order. */
    val days: List<PlanDayCard>,
    /** The day that comes next. */
    val nextDayID: String?,
    /** What a session of it is planned for. */
    val minutes: Int,
    /** Why this plan. */
    val headline: String,
    val reasons: List<String>,
    /** How sure the plan is, when there's little to go on. */
    val confidence: String?,
)

/** One of the block's weeks. */
@Serializable
data class WeekBarView(
    /** 1-based. The deload goes by its name instead. */
    val number: Int,
    val deload: Boolean,
    /** Its share of the block's heaviest load, 0 to 1. */
    val height: Double,
    /** The one thing said under its name: "away", "now", "done" or "heaviest". */
    val state: String?,
    val current: Boolean,
    val done: Boolean,
    /** A vacation falls in it. */
    val away: Boolean,
)

/** A day of the block on its card, as a session now would run it. */
@Serializable
data class PlanDayCard(
    val dayID: String,
    val name: String,
    /** The session's time. Mobility comes after it. */
    val minutes: Int,
    /** Null when the day offers none. */
    val mobilityMinutes: Int?,
    val next: Boolean,
    val lifts: List<PlanLiftView>,
    /** What else is in it, but mobility. */
    val extras: List<PlanExtraView>,
    val heat: PlanHeatView?,
)

/** A lift on a day's card: "3 × 5–8" in the first week. */
@Serializable
data class PlanLiftView(
    val name: String,
    val sets: Int,
    /** "5–8". */
    val reps: String,
    /** The weeks it ends in a rest-pause or drop set, or its fast sets, in the engine's words. */
    val line: String?,
)

/** Another part of a day, by what it's called. */
@Serializable
data class PlanExtraView(
    val label: String,
    val minutes: Int,
)

/** The sauna or steam room after a session, where the gym has one and the session is long enough to end in it. */
@Serializable
data class PlanHeatView(
    /** The room, for its page. */
    val exerciseID: String,
    val name: String,
    val minutes: Int,
)

/** The card about the next block. */
@Serializable
data class NextBlockPromptView(
    /**
     * "waiting" (already planned, with [start] and [headline]), or why it can be planned now: "assessmentDone", "assessmentEarly" or
     * "wrappingUp".
     */
    val kind: String,
    val start: String?,
    val headline: String?,
)

/** What no longer fits the plan, and what rebuilding it would do. */
@Serializable
data class ReplanPromptView(
    /** The next block is the one out of step, not this one. */
    val waiting: Boolean,
    /** This block would be rebuilt from today, not from a later day. */
    val fromToday: Boolean,
    /** A sentence of the engine's each, never none. */
    val reasons: List<String>,
)

/** What the header's menu has besides the life modes. */
@Serializable
data class PlanOptionsView(
    val planNextBlock: Boolean,
    /**
     * What a replan is there: "waiting" rebuilds the next block, "startNext" starts it, "thisBlock" rebuilds this one. Null when it
     * isn't offered.
     */
    val replan: String?,
    /** "Prioritise automatically". */
    val autoPrioritise: Boolean,
    /** The areas to bring up, by their labels. */
    val focus: List<String>,
)

/** Something the block does more or less of. */
@Serializable
data class PriorityView(
    val label: String,
    /** Begins in lower case when [less], to follow "Less of it: ". */
    val reason: String,
    val less: Boolean,
    /** The score it moves, when there is one. */
    val score: Int?,
)

/** This week's sessions. */
@Serializable
data class PlanWeekView(
    /** Of the rows, and of the sessions the week has. Null when nothing comes next. */
    val done: Int,
    val planned: Int?,
    /** The ones done, then the ones to come. */
    val rows: List<PlanSessionRow>,
)

@Serializable
data class PlanSessionRow(
    val day: String,
    val title: String,
    /** What it took once done, what it's planned for before. */
    val minutes: Int,
    /** "done", "today" or "planned". */
    val state: String,
    /** The day of the block it opens. Null for one that's done: that opens its record, [sessionID], instead. */
    val dayID: String?,
    val sessionID: String?,
)

/** A life mode under way or to come. */
@Serializable
data class PlanLifeRow(
    /** What opens it in the life mode sheet ([LifeModeRequest.periodID]). */
    val periodID: String,
    /** "vacation", "crunch", "injury" or "illness". */
    val kind: String,
    val start: String,
    /** Null while it's open-ended. */
    val end: String?,
)

/** A day in full. */
@Serializable
data class PlanDayScreen(
    /** Null when the block or the day has gone: the page closes. */
    val day: PlanDayView?,
)

@Serializable
data class PlanDayView(
    /** What a swap names, with the slot's id ([ProgramSwapRequest]). */
    val mesocycleID: String,
    val dayID: String,
    val name: String,
    val minutes: Int,
    /** Null when the day offers none. */
    val mobilityMinutes: Int?,
    val liftCount: Int,
    /** A card each, in the session's order. */
    val blocks: List<PlanDayBlock>,
    /** The card after them, under [recoveryLabel]. */
    val heat: PlanHeatView?,
    val recoveryLabel: String,
    /** What didn't fit and is offered as quests, by title. */
    val overflow: List<String>,
)

/** One part of a day. */
@Serializable
data class PlanDayBlock(
    /** What the part is called, "Main lifts". */
    val label: String,
    val minutes: Int,
    /** After the session and not part of its time. */
    val optional: Boolean,
    val slots: List<PlanSlotView>,
)

/** An exercise in a day, and what's asked of it. */
@Serializable
data class PlanSlotView(
    val slotID: String,
    val exerciseID: String,
    val name: String,
    /** Whether it can be swapped for the rest of the block: a lift. */
    val swaps: Boolean,
    /** The sets in each week, when they change. This, the rest and the safety are a lift's only. */
    val weekSets: List<Int>?,
    val restSeconds: Int?,
    /** How hard it can be pushed, "fail with setup": lowercased, as it's said after the rest. */
    val safety: String?,
    /** The weeks it ends in a rest-pause or drop set, or its fast sets, in the engine's words. */
    val line: String?,
    /** Why it's here, when that isn't obvious. */
    val reason: String?,
    /** The drill done in its rests, by name. */
    val filler: String?,
    /** Null for one that asks for nothing but doing it. */
    val amount: SlotAmountView?,
)

/**
 * What a slot asks for: cardio's own summary in [text]; a lift's sets, the fewest and the most in a week ([low] and [high], which
 * can be the same), and its [reps]; or the [seconds] of a timed one.
 */
@Serializable
data class SlotAmountView(
    val text: String?,
    val low: Int?,
    val high: Int?,
    val reps: String?,
    val seconds: Int?,
)

/** Which slot of the block to find replacements for. */
@Serializable
data class ProgramSwapRequest(
    val mesocycleID: String,
    val dayID: String,
    val slotID: String,
)

/** What a lift can be swapped for, for the rest of the block. */
@Serializable
data class ProgramSwapScreen(
    /** The exercise there now. Null when the slot has gone, or holds nothing that swaps: the sheet closes. */
    val current: String?,
    /** The best fits in the person's usual gym, best first. */
    val options: List<SwapOption>,
)

// The next block's sheet.

/** What the next block's sheet asks for. */
@Serializable
data class NextBlockRequest(
    /** "show" a plan, answer the question with "phase", or "start" the plan on screen. */
    val action: String,
    /** To rebuild a block ([PlanOptionsView.replan] says which), not plan the next one. */
    val replan: Boolean,
    /** phase: the id of one of the question's [NextBlockScreen.phases]. */
    val phase: String?,
    /** The plan on screen, by its [NextBlockPlanView.previewID]: with start, and with show when the sheet is made again, for the same plan. */
    val previewID: String?,
)

/** The next block's sheet. */
@Serializable
data class NextBlockScreen(
    /** "question" (with [phases]), "plan" (with [plan]), or "nothing": there's no block to rebuild, or nobody to plan for. */
    val kind: String,
    /** "Right now, are you…", in order. Empty without the question. */
    val phases: List<ChoiceOption>,
    /** Why the next block is planned as it is, in the engine's words. Null for a replan, which says what it does. */
    val reason: String?,
    /** What a replan does. Null for the next block. */
    val replan: ReplanEffectView?,
    val plan: NextBlockPlanView?,
    /** The status after this call, always: the question's answer is saved before there's a plan to start. */
    val status: AppStatus,
    /** [plan] is saved, now or by an earlier call: the sheet closes. After the app was killed it comes without [reason] and [replan]. */
    val done: Boolean,
)

/** What a replan does to the plan, for its title and the sentence under it. */
@Serializable
data class ReplanEffectView(
    /** Which block it is, as [PlanOptionsView.replan] names it: "waiting", "startNext" or "thisBlock". */
    val title: String,
    /** Which sentence: "afterDeload", "waiting", "inPlace" or "cutShort". */
    val effect: String,
    /** The first day it's rebuilt from. */
    val start: String,
    val startsToday: Boolean,
)

/** A block as it's planned, to be read before it's started. */
@Serializable
data class NextBlockPlanView(
    val previewID: String,
    /** What the split is called. */
    val split: String,
    /** The deload comes after them. */
    val loadingWeeks: Int,
    /** What a session of it is planned for. */
    val minutes: Int,
    val headline: String,
    /** "Why?" */
    val reasons: List<String>,
    /** How sure the plan is, when there's little to go on. */
    val confidence: String?,
    /** A week of it, in order. */
    val days: List<NextBlockDayView>,
)

@Serializable
data class NextBlockDayView(
    val name: String,
    /** The session's time. Mobility comes after it. */
    val minutes: Int,
    /** Null when the day offers none. */
    val mobilityMinutes: Int?,
    /** By name. */
    val lifts: List<String>,
)

/**
 * A tap on Plan, Program or an exercise's page that writes. Each action takes the fields it names, and the rest are null. It says
 * what should be true, so the same one twice changes nothing more.
 */
@Serializable
data class PlanAnswer(
    /** swap, unswap, prioritise, startAssessment, setAside, allowBack, ruleOut or allow. unswap is a swap's Undo. */
    val action: String,
    /** swap and unswap: which slot, as [ProgramSwapRequest] names it. */
    val mesocycleID: String?,
    val dayID: String?,
    val slotID: String?,
    /**
     * swap: the exercise to have there. unswap: the one to take out again, which is all it does. setAside, allowBack, ruleOut and
     * allow: which one.
     */
    val exerciseID: String?,
    /** ruleOut and allow: the injury that has a say about it. */
    val periodID: String?,
    /** prioritise: on or off. */
    val on: Boolean?,
)

/** What the bar over the tabs says of the session in progress. */
@Serializable
data class LiveBarScreen(
    /** Null with no session: no bar. */
    val live: LiveBarView?,
)

@Serializable
data class LiveBarView(
    /** When the rest being taken ends. Null when there's none. */
    val restEndsAtMillis: Long?,
    /**
     * The exercise in front, by name: what the bar says once the rest is over, so it's here during one too. Null when every set is
     * done, and it says "Finish session".
     */
    val next: String?,
)
