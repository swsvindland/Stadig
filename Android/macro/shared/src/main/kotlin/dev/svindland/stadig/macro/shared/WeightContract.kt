package dev.svindland.stadig.macro.shared

import kotlinx.serialization.Serializable

// What Today has besides its numbers, and the weigh-in: the mirror of MacroCore's WeightContract.swift, held to it as MacroContract.kt is to
// MacroContract.swift.

/** What Today is asked for with. */
@Serializable
data class MacroTodayMoreRequest(
    /** What the person has put away on this phone for some days. Nothing Android offers yet can be, so it's sent empty and isn't read. */
    val hidden: List<MacroPutAway>,
)

/** A row of Up next that's been put away, and until when. */
@Serializable
data class MacroPutAway(
    val key: String,
    val untilMillis: Long,
)

/**
 * What's waiting on Today, its Weight tile, and whether the day's logging is done. What's waiting changes with the clock as well as with
 * what's written: What fits tonight comes at five.
 */
@Serializable
data class MacroTodayMore(
    /** Two at most, the most important first, and only what a button on Android can see to. */
    val upNext: List<MacroUpNextItem>,
    /** Null while the person is away and hasn't weighed in. */
    val weight: MacroWeightTile?,
    /** Null on a day with no food in it and no mark on it. */
    val dayState: MacroDayState?,
)

/** One thing waiting, with what its kind has and nothing of the others. */
@Serializable
data class MacroUpNextItem(
    /** For [MacroUpNextKinds.WHAT_FITS], what says which it is to [logFits]. */
    val id: String,
    /** One of [MacroUpNextKinds]. */
    val kind: String,
    /** Swift's own words, for [MacroUpNextKinds.CATCH_UP] and [MacroUpNextKinds.PROTEIN]. */
    val title: String?,
    val detail: String?,
    /** The day [MacroUpNextKinds.CATCH_UP] is about, which its button shows. */
    val day: String?,
    /** What a tap logs of [MacroUpNextKinds.WHAT_FITS], what they come to, and what's left of the day after them. */
    val foods: List<MacroUpNextFood>,
    val kcal: Int?,
    val leaves: Int?,
    /** Whether that's close enough to the target to call it there. */
    val onTarget: Boolean,
)

@Serializable
data class MacroUpNextFood(
    /** "Greek yogurt", for the row. */
    val title: String,
    /** "Greek yogurt, nonfat", for what's said of the row aloud. */
    val short: String,
)

/** What waits in Up next. */
object MacroUpNextKinds {
    /** Nothing is logged for yesterday. The button shows it in the Log tab. */
    const val CATCH_UP = "catchUp"

    /** Food to finish the day with, which the button logs. */
    const val WHAT_FITS = "whatFits"

    /** The day is behind on protein. The button opens the logger. */
    const val PROTEIN = "protein"
}

/** Today's Weight tile. */
@Serializable
data class MacroWeightTile(
    /** One of [MacroWeightTiles]. */
    val kind: String,
    val weight: MacroWeight?,
    /** The day of the last reading. */
    val day: MacroRelativeDay?,
    /** How the trend changes in a week, with its sign: "-0.45". Null until there's a trend. */
    val weekly: MacroWeight?,
    /**
     * How that sits against the plan: one of [MacroVerdicts] for its colour, and in words as the end of a line, "slower than planned",
     * and where that's too long, "slower". Null without a [weekly] or a pace to hold it to.
     */
    val verdict: String?,
    val pace: String?,
    val paceShort: String?,
)

object MacroWeightTiles {
    /** It asks for today's weight, with the last reading to go by if there is one. */
    const val WEIGH_IN = "weighIn"

    /** Today's reading. */
    const val WEIGHED = "weighed"
}

/** Whether a day's log is finished. */
@Serializable
data class MacroDayState(
    val day: String,
    /** The id of the one of [choices] it's marked with. It can be one that isn't among them: a day marked as fasted and then eaten on. */
    val chosen: String?,
    val choices: List<MacroChoice>,
)

/** Marks a day, or takes its mark back. The same asked twice comes to the same, so it has no action's id. */
@Serializable
data class MacroDayStateRequest(
    val day: String,
    /** The id of one of [MacroDayState.choices], or null to take the mark back. */
    val state: String?,
)

/** Logs what a [MacroUpNextKinds.WHAT_FITS] row offered. */
@Serializable
data class MacroFitsRequest(
    /** As in [MacroAgainRequest]. */
    val action: String,
    /** The row's. */
    val id: String,
)

/** The weigh-in as it opens, after a key, or after − or +. */
@Serializable
data class MacroWeighInRequest(
    /** The day it's for; null is today. */
    val day: String?,
    /** What's in the field, as typed. Null as it opens. */
    val text: String?,
    /** Steps up from that, or down when below 0: 0.1 kg or 0.2 lb each. */
    val nudge: Int,
    /** The time picked; null while it's as it was. */
    val dateMillis: Long?,
)

@Serializable
data class MacroWeighInScreen(
    /**
     * What the field has from now on: the last weight as it opens (empty when there's none), and what − or + came to. Null when it's what
     * was typed, which stays as it was typed.
     */
    val text: String?,
    /** "kg" or "lb". */
    val unit: String,
    /** When it would be: what was picked, or now, or the morning of another day. */
    val dateMillis: Long,
    val canSave: Boolean,
    /** Whether that's a time to come, which is why it can't be saved. */
    val later: Boolean,
    /** The last ones kept or ignored, the newest first. */
    val recent: List<MacroWeighInRow>,
)

@Serializable
data class MacroWeighInRow(
    val id: String,
    val day: String,
    val weight: MacroWeight,
    /** Whether it came from the phone's health data. */
    val health: Boolean,
    /** Whether it's left out of the trend. */
    val ignored: Boolean,
    /** Whether it was typed here. One from the health data can only be ignored: deleted, it would come back from there. */
    val canDelete: Boolean,
)

/** Saves the weigh-in, or does something to one that's kept. */
@Serializable
data class MacroWeighInSave(
    /** As in [MacroAgainRequest]. */
    val action: String,
    /** One of [MacroWeighIns]. */
    val kind: String,
    /**
     * For [MacroWeighIns.SAVE]: the id the sheet has had for its reading since it opened, so that Save pressed again, when an answer was
     * lost, takes the place of what the first one saved.
     */
    val record: String?,
    /** For [MacroWeighIns.SAVE]: the three of the [MacroWeighInRequest] on screen, with the text as it's in the field. */
    val day: String?,
    val text: String?,
    val dateMillis: Long?,
    /** For the rest: the row's. */
    val id: String?,
)

/** What a [MacroWeighInSave] does. */
object MacroWeighIns {
    const val SAVE = "save"

    /** Leaves the reading out of the trend. */
    const val IGNORE = "ignore"

    /** Has it count again. */
    const val USE = "use"
    const val DELETE = "delete"
}
