package dev.svindland.stadig.macro.shared

import kotlinx.serialization.Serializable

// A fast as Swift sends it: one to start, or the one that runs, with what there is to say about either. The mirror of MacroCore's
// `FastContract.swift`; MacroContractTest holds the two to one set of files. The sentences are Swift's, whole and with a point for a
// number's mark: who shouldn't fast for long, when to stop and how to break one are said in the same words on every phone.

@Serializable
data class MacroFastRequest(
    /** The new fast as it's been set up so far. Null when the sheet opens. */
    val draft: MacroFastDraft?,
)

/** A fast that's being set up. What comes back is what a tap on Start sends: held to what can be started. */
@Serializable
data class MacroFastDraft(
    val goalHours: Int,
    /** From the end of the last meal, while there's one to start from. */
    val fromLastMeal: Boolean,
    /** The start picked by hand, which stands while [fromLastMeal] is off or there's no meal. Null for when the sheet opened. */
    val startMillis: Long?,
    /** "I've read this". */
    val read: Boolean,
)

/** The fast's sheet. [new] or [running], and neither while meal timing is off. */
@Serializable
data class MacroFastScreen(
    val today: String,
    val revision: Long,
    val analysis: Long,
    /** When any of this next reads differently though nothing is written: a minute of the fast, a meal logged for later, midnight. */
    val asksAgainMillis: Long?,
    val new: MacroNewFast?,
    val running: MacroRunningFast?,
    /** Why nothing over a day is offered to this person. */
    val block: String?,
    /** The notes to read once before a fast of over a day, only while they're to be read. */
    val safety: MacroFastSafety?,
    val phases: List<MacroFastPhase>,
    val caveat: String,
    /** Newest first. */
    val past: List<MacroPastFast>,
)

@Serializable
data class MacroNewFast(
    val draft: MacroFastDraft,
    val goal: MacroGoal,
    val chips: List<MacroGoal>,
    /** The stepper's next goals, in hours. Null at its ends. */
    val less: Int?,
    val more: Int?,
    /** Whether there's a meal in the last day to start from. */
    val hasMeal: Boolean,
    val start: MacroMoment,
    /** The earliest start that can be picked. */
    val earliestMillis: Long,
    /** What a goal this long works against. */
    val notes: List<String>,
    val salt: String?,
    /** Who asks a doctor first. Null while there's [MacroFastScreen.safety] to read instead. */
    val caution: String?,
    val canStart: Boolean,
)

@Serializable
data class MacroRunningFast(
    val id: String,
    val lasted: MacroDuration,
    /** On the ruler, from 0 to 1. */
    val fraction: Double,
    val goal: MacroGoal,
    /** Null once the goal is reached. */
    val toGo: MacroDuration?,
    /** The stepper's next goals, in hours. Null at its ends. */
    val less: Int?,
    val more: Int?,
    val start: MacroMoment,
    /** The earliest start that can be picked. */
    val earliestMillis: Long,
    /** How to break a fast this long, from a day on. */
    val breaking: String?,
    val salt: String?,
)

@Serializable
data class MacroFastSafety(
    val whoShouldnt: List<String>,
    val stop: String,
)

/** What's likely happening, hours into a fast. */
@Serializable
data class MacroFastPhase(
    /** Its number, from 0. */
    val phase: Int,
    val title: String,
    /** "12–24 h". */
    val hours: String,
    val detail: String,
    /** One of [MacroFastPhases]. */
    val state: String,
)

/** Where a fast is to a [MacroFastPhase]. */
object MacroFastPhases {
    const val PASSED = "passed"
    const val NOW = "now"

    /** All of them for a fast that hasn't started. */
    const val AHEAD = "ahead"
}

@Serializable
data class MacroPastFast(
    val id: String,
    val lasted: MacroDuration,
    val goal: MacroGoal,
    val start: MacroMoment,
    /** The day it started on. */
    val day: String,
    val reached: Boolean,
)

/** Starts the fast that was set up. Its id is the action's, so that it's started once whatever becomes of the answer. */
@Serializable
data class MacroFastStart(
    /** As in [MacroAgainRequest]. */
    val action: String,
    val draft: MacroFastDraft,
    /** When it was tapped: tried again later, it's still from then. */
    val atMillis: Long,
)

@Serializable
data class MacroFastEnd(
    /** As in [MacroAgainRequest]. */
    val action: String,
    val id: String,
    /** When it was tapped: tried again later, the fast still ends then. */
    val atMillis: Long,
)

@Serializable
data class MacroFastEdit(
    /** As in [MacroAgainRequest]. */
    val action: String,
    /** The fast's. Null for [MacroFastEdits.READ], which is about no one fast. */
    val id: String?,
    /** One of [MacroFastEdits]. */
    val kind: String,
    val goalHours: Int?,
    val startMillis: Long?,
)

/** What a [MacroFastEdit] does. */
object MacroFastEdits {
    /** Another goal, [MacroFastEdit.goalHours]. */
    const val GOAL = "goal"

    /** Another start, [MacroFastEdit.startMillis]. */
    const val START = "start"

    /** The notes for a fast of over a day have been read. */
    const val READ = "read"
}

/** Takes a fast that's over off the record. */
@Serializable
data class MacroFastDelete(
    /** As in [MacroAgainRequest]. */
    val action: String,
    val id: String,
)
