package dev.svindland.stadig.macro.shared

import kotlinx.serialization.Serializable

// The logger as Kotlin asks for it: what to log about now or for what's typed, the time it's for, and a tap that logs. The mirror of
// MacroCore's LoggerContract.swift, held to it as MacroContract.kt is to MacroContract.swift.
//
// Every number written out here has a point for its mark: [MacroNumbers.marked] puts the phone's own in its place.

/** What's typed in the logger, and what its foods are for. */
@Serializable
data class MacroLoggerRequest(
    val text: String,
    /** The day on screen, "2026-12-14", or null for today, whichever day that is by now. */
    val day: String?,
    /**
     * The time the person picked ([MacroLoggerTime.millis], or one of [MacroLoggerScreen.usualTimes]). Null is now, or this time on
     * another [day].
     */
    val pickedMillis: Long?,
    /**
     * Whether to search the catalog for words that have no answer yet. Without it the person's own foods answer, at once, and what was
     * found before.
     */
    val search: Boolean,
)

@Serializable
data class MacroLoggerScreen(
    /** The text this is about. */
    val text: String,
    /** Whether the words have no answer yet, so that asking with `search` would say more. */
    val searching: Boolean,
    /** The day on screen. */
    val day: MacroRelativeDay,
    /** When a tap logs. */
    val time: MacroLoggerTime,
    /** Whether the clock says that time, since none of the choices beside it does. */
    val clockShows: Boolean,
    /** Today's choices beside "Now", in minutes ago. Empty on another day. */
    val recent: List<Int>,
    /**
     * The times the person usually eats at, a tap each: another day's all, and today's up to now, which only the clock's page offers.
     */
    val usualTimes: List<Long>,
    /** What's left of the day on screen, now and after the best match. */
    val header: MacroTypingHeader,
    /** The likeliest group first and the likeliest row first in each. On a phone they're laid up from the field. */
    val groups: List<MacroLoggerGroup>,
    /** Whether something's typed that nothing was found for. */
    val noMatches: Boolean,
    /** Whether the packaged foods are among those searched. Without them a food that isn't listed may be one. */
    val packagedFoods: Boolean,
    /** What the words might be going on to be, best first. A tap on one types it. */
    val completions: List<String>,
    /** What quick add opens with, when what's typed is calories. */
    val quickAdd: MacroQuickAddDraft?,
    /** The meal that food logged at [time] would join. */
    val tray: MacroMealTray?,
)

/** When food is logged at. */
@Serializable
data class MacroLoggerTime(
    /** One of [MacroLoggerTimes]. */
    val kind: String,
    /** How long ago, for [MacroLoggerTimes.AGO]: one of [MacroLoggerScreen.recent]. */
    val minutes: Int?,
    /** The time itself. Picked, it's what's sent back ([MacroLoggerRequest.pickedMillis]). */
    val millis: Long,
    /** The day it's on. */
    val day: MacroRelativeDay,
    /** Whether that's another day than the one on screen, so that the time is said with it: "Sat 11:30 PM". */
    val away: Boolean,
)

/** What a [MacroLoggerTime] is. */
object MacroLoggerTimes {
    /** None picked, for today. */
    const val NOW = "now"

    /** One of the choices beside it. */
    const val AGO = "ago"

    /** Another time today. */
    const val AT = "at"

    /** Any time on another day's page, and one picked today that was last night. */
    const val ON_DAY = "onDay"
}

/** Rows under a title, or without one where there's nothing to tell them from. */
@Serializable
data class MacroLoggerGroup(
    /** One of [MacroLoggerGroups]; null for no title. */
    val kind: String?,
    /** The day of a [MacroLoggerGroups.SAME_AS]. */
    val day: MacroRelativeDay?,
    val rows: List<MacroLoggerRow>,
)

/** What a [MacroLoggerGroup] has. */
object MacroLoggerGroups {
    /** "Same as yesterday". */
    const val SAME_AS = "sameAs"
    const val MY_MEALS = "myMeals"
    const val LOG_AGAIN = "logAgain"

    /** "Log again for 12:30 PM", which is the screen's [MacroLoggerScreen.time]. */
    const val LOG_AGAIN_FOR = "logAgainFor"

    /** The foods the person has starred, and their own. */
    const val FAVORITES = "favorites"
    const val MY_FOODS = "myFoods"

    /** What was found, where saved meals were as well. */
    const val FOODS = "foods"
}

/** Something to log with a tap on its +. */
@Serializable
data class MacroLoggerRow(
    /**
     * What a tap on its + sends back ([MacroLoggerAdd.row]): that logs what this row says, whatever has been logged since. It's another
     * in each answer.
     */
    val id: String,
    /** What it's a row of, which is the same in the next answer. */
    val key: String,
    /** One of [MacroLoggerRows]. */
    val kind: String,
    /** The name it's said by. */
    val name: String,
    /** The rest of the catalog's name, which tells it from the next one. */
    val rest: String?,
    /**
     * As the catalog has it, for a screen reader and for the line that says it couldn't be saved. Calories have the name they'll have in
     * the log.
     */
    val fullName: String,
    val brand: String?,
    /** What the + logs of it. Null for what isn't one food. */
    val amount: String?,
    val kcal: Int,
    /** Null where the row doesn't say it. */
    val protein: Int?,
    /** How many foods, for what isn't one. */
    val foods: Int?,
    /** When a [MacroLoggerRows.USUAL] was eaten. */
    val timeMillis: Long?,
    /** The food's emoji. Null for what isn't one food. */
    val marker: String?,
    /** The food whose amount a tap on the row opens ([MacroAmountRequest.food]). Null for a row that opens nothing. */
    val food: String?,
    /** The saved meal whose page a tap on the row opens ([MacroMealRequest.saved]). Null for a row that isn't one. */
    val meal: String?,
    /** Whether Return logs this one. */
    val best: Boolean,
    /** Whether it's a food the person has starred, which its row has a star for. Never for one from the log, as on iOS. */
    val starred: Boolean,
)

/** What a [MacroLoggerRow] is. */
object MacroLoggerRows {
    /** Calories typed as calories, with no food. */
    const val QUICK_ADD = "quickAdd"

    /** All that was eaten around this time on another day. */
    const val USUAL = "usual"

    /** A saved meal. */
    const val MEAL = "meal"

    /** A food found for what's typed. */
    const val FOOD = "food"

    /** A food that's eaten around this time, as it was last. */
    const val AGAIN = "again"
    const val FAVORITE = "favorite"
    const val MINE = "mine"
}

/** The calories typed in the search, for quick add to open with ([MacroQuickAdd]). */
@Serializable
data class MacroQuickAddDraft(
    /** Empty when there's nothing but the calories. */
    val name: String,
    val kcal: String,
)

/** The meal so far, over the logger's field. */
@Serializable
data class MacroMealTray(
    /** The saved meal it is. Null for any other, which is said by its time and how many foods it has. */
    val name: String?,
    val startMillis: Long,
    /** Its foods in the order eaten, each up to its first comma, and as the catalog has them. */
    val names: List<String>,
    val fullNames: List<String>,
    val kcal: Int,
)

/** A tap that logs from the logger: Return, with [text], or a row's +, with [row]. Never both. */
@Serializable
data class MacroLoggerAdd(
    /**
     * A UUID of the tap's own. The same request tried again has the same one, and logs what the first tap would have, on its day and at
     * its time.
     */
    val action: String,
    /** What's typed: the best match for it is logged, searched for now if it hasn't been. With none it's [MacroReceipts.NOTHING]. */
    val text: String?,
    /** The [MacroLoggerRow]. */
    val row: String?,
    /** As in [MacroLoggerRequest], both. */
    val day: String?,
    val pickedMillis: Long?,
)

/** A time picked: one on the clock, with [hour] and [minute], or one of the choices, with [ago]. */
@Serializable
data class MacroPickedTime(
    /** The day on screen; null is today. The answer is on it, but for a time that was last night: 11:30 PM or "30m ago", just after midnight. */
    val day: String?,
    val hour: Int?,
    val minute: Int?,
    /** One of [MacroLoggerScreen.recent], which are for today alone. */
    val ago: Int?,
)
