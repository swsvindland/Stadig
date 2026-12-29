package dev.svindland.stadig.lift.shared

import kotlinx.serialization.Serializable

// Program as Swift has it, the block laid out for planning on a wide window: the mirror of LiftCore's ProgramScreen.swift, field for
// field, decoded strictly with BridgeJson. The desk-*.json, slot-*.json, block-overview.json and next-block-column.json files in
// Android/bridge/Contract hold the two to one shape (ContractTests in Swift, ContractTest here); to change it, change Swift's types
// first, then these to match.
//
// Swift decides what is shown: a fact with nothing to show is null here, and a page draws what isn't. What the engine names or writes
// (a split, a part of a session, why the block is as it is) comes as text; the sentences made of the facts are this app's.

// The desk

/** Which block to lay out, and what's selected. */
@Serializable
data class DeskRequest(
    /** "this" block, or the "next" one. */
    val pane: String,
    /** The slot selected, in either block. */
    val selected: String?,
)

/** Program for one moment. */
@Serializable
data class DeskScreen(
    /**
     * Whose [desk] it is: "this" or "next". "none" without a block: "No block yet". A next block that isn't there any more is
     * "this".
     */
    val kind: String,
    /**
     * There's a next block to look at, and whether it's saved and waits for its start. One that isn't is as it would be planned
     * now.
     */
    val hasNext: Boolean,
    val nextPlanned: Boolean,
    /** "Plan the Next Block". So it can be when there's none to look at: the phase has to be asked first. */
    val offersNextBlock: Boolean,
    /** The slot asked about, while a block here has it. Null when none does: the page selects nothing. */
    val selected: String?,
    val desk: DeskView?,
)

/** A block, its weeks across and each day's lifts down. */
@Serializable
data class DeskView(
    val mesocycleID: String,
    /** What the kind of block is called, "Assessment", and its [split]. */
    val kind: String,
    val split: String,
    /** Its first and last day, as trips leave them. */
    val start: String,
    val end: String,
    /** What a session of it is planned for. */
    val minutes: Int,
    /** Why this plan. */
    val headline: String,
    /** Why it deloads when it does, where that isn't as planned. */
    val deloadReason: String?,
    /** The day a next block starts, once it's planned. Null for one that's only offered, and for this block. */
    val starts: String?,
    /** Its lifts can be swapped: it's saved. */
    val editable: Boolean,
    val weeks: List<DeskWeekView>,
    /** Its days, in the program's order. */
    val days: List<DeskDayView>,
    /** The slots ↑ and ↓ go through. A line of extras is one stop, at its first. */
    val order: List<String>,
    /** After each session, where the gym has one. */
    val heat: PlanHeatView?,
)

@Serializable
data class DeskWeekView(
    /** "week" ("Week 3"), "deload", or "before" and "after": trained outside the block's dates, which a trip moved. */
    val kind: String,
    /** 1-based, a "week"'s only. */
    val number: Int?,
    /** Its first and last day, or the days trained of one outside the block. */
    val start: String,
    val end: String,
    /** The one thing said of it: "now", "done", "deload" or "heaviest". */
    val state: String?,
    /** How hard it is against the heaviest, 0 to 1. */
    val load: Double,
    /** The week running now, whose column is lit. None in a next block. */
    val current: Boolean,
    val done: Boolean,
)

/** A day of the block, as a session now would run it. */
@Serializable
data class DeskDayView(
    val dayID: String,
    val name: String,
    /** "6 lifts · 19 sets · ~57 min", the sets the first week's. */
    val lifts: Int,
    val workSets: Int,
    val minutes: Int,
    /** After the session. Null when the day offers none. */
    val mobilityMinutes: Int?,
    /** Under the week it comes next in: "today", or "next" when it isn't today's. Null for a day that doesn't come next. */
    val next: String?,
    /** What that session takes as it's planned now. */
    val nextMinutes: Int?,
    /** One for each of the desk's weeks. */
    val weeks: List<DeskDayWeekView>,
    val rows: List<DeskLiftView>,
    /** The same every week. */
    val cardio: List<DeskLineView>,
    /** Warm-ups, drills and stretches, a line for each part of the session. */
    val extras: List<DeskExtraView>,
)

@Serializable
data class DeskDayWeekView(
    /** The day it was done, the later of two in one column. */
    val done: String?,
    /** The next session. With [done] too, in a column of more than a week that has the day coming once more: it's drawn as next. */
    val next: Boolean,
    /** Gone without being done: "Not done". */
    val missed: Boolean,
)

/** A lift across the weeks. */
@Serializable
data class DeskLiftView(
    val slotID: String,
    val exerciseID: String,
    val name: String,
    /** "A": done in turn with the day's other lift that has the letter. */
    val pair: String?,
    /** Set aside: today's session swaps it out. */
    val aside: Boolean,
    /** Each week's sets against its most, 0 to 1. */
    val bars: List<Double>,
    val score: Int?,
    /** The estimated one-rep max, a plain weight whatever the lift is loaded with. The cells' [DeskCellView.share] is of it. */
    val estimate: LoadView?,
    /** One for each of the desk's weeks. */
    val cells: List<DeskCellView>,
)

/** A lift in one week. */
@Serializable
data class DeskCellView(
    /** "done", "next", "planned" or "missed". */
    val state: String,
    /** "3 × 6". None for one its session was done without: "—". */
    val sets: Int,
    val reps: String,
    /** Null with none to show, and then the [seconds] of a timed one are, if it's that. */
    val load: LoadView?,
    val seconds: Int?,
    /** How each set went: green, orange or red. All of them, and a cell draws as many as it has room for. */
    val ratings: List<String>,
    /** The style its last sets are done in, by its name, and the tag a cell has room for: "pause" or "drop". */
    val style: String?,
    val styleTag: String?,
    /** How the load moved from the time before: drawn for the next session, and said of one that's done too. */
    val change: ChangeView?,
    /** The load of the estimate, 0 to 1 and over: drawn while the lift is selected. */
    val share: Double?,
)

/** "same", "+2.5" or "−2.5". */
@Serializable
data class ChangeView(
    val same: Boolean,
    val more: Boolean,
    /** How much, whichever way it went. Null for the same. */
    val amount: LoadView?,
)

/** What isn't lifted: a name to select. */
@Serializable
data class DeskLineView(
    val slotID: String,
    val name: String,
    /** What cardio asks for, "11 min · steady", and the part of it a narrow week has room for, "11 min". */
    val summary: String?,
    val short: String?,
)

@Serializable
data class DeskExtraView(
    /** The part of the session, "Mobility". */
    val label: String,
    /** Offered after the session, not part of its time: "Optional". */
    val optional: Boolean,
    val slots: List<DeskLineView>,
)

// The inspector

@Serializable
data class SlotRequest(
    val mesocycleID: String,
    val dayID: String,
    val slotID: String,
    /** The length to fit its day to, for a look, 1 to 600. Null: as it's planned. */
    val minutes: Int?,
    /** Every lift it could be swapped for, up to twenty. Else the first three. */
    val all: Boolean,
)

@Serializable
data class SlotScreen(
    /** Null once neither the block running now nor the next has it: the page selects nothing. */
    val slot: SlotView?,
)

/** A slot in full. */
@Serializable
data class SlotView(
    val exerciseID: String,
    val name: String,
    val dayName: String,
    /** "Barbell · Squat", after the day's name when the slot isn't in the next session. */
    val kindLine: String,
    /** What the next session asks of it, said there instead. */
    val next: SlotNextView?,
    /** Why it's here. */
    val reason: String,
    /** Set aside: today's session swaps it for something else. */
    val aside: Boolean,
    /** It's lifted. The estimate, or that there's none yet, the weeks, the reps and the rests are a lift's only. */
    val lift: Boolean,
    val estimate: EstimateView?,
    val weeks: List<WeekSetsView>,
    /** "Working sets of 5–8". */
    val reps: String?,
    /** "Weeks 3–4: 2 × 12, then a drop set". */
    val styleLine: String?,
    /** "Then 2 fast sets of 3". */
    val fastLine: String?,
    val rest: Int?,
    /** What's done in the rests, and the other lifts of its superset, by name. */
    val filler: String?,
    val partners: List<String>,
    /** It can be swapped for the rest of the block: a lift, in a block that's saved. With no [swaps], nothing in the gym fits. */
    val canSwap: Boolean,
    /** The best first. */
    val swaps: List<SubstituteView>,
    /** There are more than the first three: "More options", and "Fewer" once they show. */
    val moreSwaps: Boolean,
    val refit: DayFitView,
    val facts: ExerciseFactsView,
)

@Serializable
data class SlotNextView(
    /** The session is today's. */
    val today: Boolean,
    /** "3 × 6 at 42.5 kg". No [load] when it's picked on the day, or there's none to have. */
    val sets: Int,
    val reps: Int,
    val load: LoadView?,
)

@Serializable
data class WeekSetsView(
    /** 1-based. The deload goes by its name instead. */
    val number: Int,
    val deload: Boolean,
    val sets: Int,
)

/** The slot's day at another length, or as it's planned. A look only: nothing is saved. */
@Serializable
data class DayFitView(
    /** The length asked for, so that an answer to another choice can be told from this one's. Null: as it's planned. */
    val minutes: Int?,
    val blocks: List<DayFitBlockView>,
    /** What moves to quests, by title. */
    val overflow: List<String>,
)

@Serializable
data class DayFitBlockView(
    /** What the part is called, "Main lifts". */
    val label: String,
    val minutes: Int,
    val slots: List<DayFitSlotView>,
)

@Serializable
data class DayFitSlotView(
    val name: String,
    val superset: Boolean,
    /** "3 × 5–8", the first week's sets. A lift's only. */
    val sets: Int?,
    val reps: String?,
)

// The block, with nothing selected

@Serializable
data class BlockOverviewScreen(
    /** Null without a block. */
    val block: BlockOverviewView?,
)

/** The block running now, around its trips. */
@Serializable
data class BlockOverviewView(
    val kind: String,
    val start: String,
    val end: String,
    val headline: String,
    val reasons: List<String>,
    /** How sure the plan is, when there's little to go on. */
    val confidence: String?,
    /** What it favours or holds back, in the engine's whole sentences, and with no score. Empty: no card. */
    val priorities: List<PriorityView>,
    val deloadReason: String?,
    val calendar: List<CalendarWeekView>,
)

/** Seven days, counted from the block's first. */
@Serializable
data class CalendarWeekView(
    /** "W3". Null for the deload, which goes by its name, and for a row that only runs on from the one above. */
    val number: Int?,
    val deload: Boolean,
    val days: List<CalendarDayView>,
)

@Serializable
data class CalendarDayView(
    val day: String,
    val inBlock: Boolean,
    val trained: Boolean,
    val training: Boolean,
    val vacation: Boolean,
    val deload: Boolean,
    val checkIn: Boolean,
    val today: Boolean,
)

// The next block beside this one

@Serializable
data class NextBlockColumnScreen(
    /** "starts", on [start], for one that's planned, or "offered". Null with none to show: no column. */
    val title: String?,
    val start: String?,
    val block: NextBlockColumnView?,
    /** "Plan It…": it's offered, and not planned yet. */
    val canPlan: Boolean,
)

@Serializable
data class NextBlockColumnView(
    /** What the kind of block is called, "Training block", and its [split]. */
    val kind: String,
    val split: String,
    /** "4 weeks + deload", or without one. */
    val loadingWeeks: Int,
    val deload: Boolean,
    val headline: String,
    /** "Why?" */
    val reasons: List<String>,
    val confidence: String?,
    /** Its days as Plan's cards have them, none of them next. */
    val days: List<PlanDayCard>,
)
