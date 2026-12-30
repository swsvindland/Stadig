package dev.svindland.stadig.macro.shared

import kotlinx.serialization.Serializable

// The Log tab's day, and what logging, repeating, deleting and undoing answer with: the mirror of MacroCore's LogContract.swift,
// held to it as MacroContract.kt is to MacroContract.swift. Times are milliseconds since 1970, and days are "2026-12-14".

/** Which day the Log tab shows, and which visit to it this is. */
@Serializable
data class MacroLogRequest(
    /** Null is today, whichever day that is by now. */
    val day: String?,
    /** [MacroAppModel.logVisit]: the Now row's chips are taken once for each, and hold still until the next. */
    val visit: Int,
)

/** A day of the Log tab: the strip of days over it, its line, and its cards in order. */
@Serializable
data class MacroLogDay(
    val day: String,
    /** How the composer names it, as in "Add food to Tuesday": one of [MacroNamedDays]. */
    val named: String,
    val today: String,
    /** Whether the day is over, which gives it a foot of its own: what was left open, and that day's trackers. */
    val past: Boolean,
    /** What the store's writes and the finished analyses had come to ([MacroAppStatus]) when this was made. */
    val revision: Long,
    val analysis: Long,
    /** Five days back to tomorrow. */
    val week: List<MacroStripDay>,
    val summary: MacroDaySummary,
    /** Everything a past day has still to catch up, in one tap; null unless there's more than one meal of it. */
    val catchUpAll: MacroCatchUpAll?,
    val items: List<MacroDayItem>,
    /** The [MacroDayItem.id] the day opens at. */
    val opening: String?,
    /** Whether a past day's logging is done. Today's is on Today ([MacroTodayMore]), and a day to come has none. */
    val dayState: MacroDayState?,
)

/** A day of the strip. */
@Serializable
data class MacroStripDay(
    val day: String,
    /** Whether it has any food in it, food for later included. */
    val logged: Boolean,
)

/** The day's line: "1,601 kcal · 102 g protein left". */
@Serializable
data class MacroDaySummary(
    val kcal: Int,
    /** One of [MacroReadings]. */
    val reading: String,
    /** Grams left of the target, or over it when [proteinOver]. Null without a target. */
    val protein: Int?,
    val proteinOver: Boolean,
    /** Today's food for later. Null on any other day. */
    val planned: Int?,
    /** How much of the calorie target is counted, 0 to 1. Null without one. */
    val fraction: Double?,
)

@Serializable
data class MacroCatchUpAll(
    /** The [MacroUsualMeal]s a tap logs. */
    val ids: List<String>,
    val meals: Int,
    val kcal: Int,
)

/** One piece of the day, with what its kind has and nothing of the others. */
@Serializable
data class MacroDayItem(
    val id: String,
    /** One of [MacroDayItems]. */
    val kind: String,
    /** Where its + logs. */
    val timeMillis: Long,
    /** A meal's card. */
    val meal: MacroMealCard?,
    /** A held hour's meals. */
    val usual: List<MacroUsualMeal>,
    /** The Now row's. */
    val chips: List<MacroNowChip>,
    /** The open hours. */
    val hours: MacroHours?,
)

/** What a [MacroDayItem] is. */
object MacroDayItems {
    const val MEAL = "meal"

    /** An hour with usual meals to catch up. */
    const val HELD = "held"

    /** The hour it is. */
    const val NOW = "now"

    /** Open hours in a row. */
    const val HOURS = "hours"
}

@Serializable
data class MacroMealCard(
    /** The saved meal it is, else "Breakfast", "Lunch", "Dinner", "Snack" or "Drink". */
    val title: String,
    val startMillis: Long,
    val kcal: Int,
    val protein: Int,
    /** Null for a person who has carbs and fat hidden: then a card has its protein alone. */
    val carbs: Int?,
    val fat: Int?,
    /** Whether all of it is still to come. */
    val later: Boolean,
    /** In the order eaten. */
    val foods: List<MacroFoodRow>,
    /** What its foods are to the saved meals, for its menu. */
    val save: MacroMealSave,
    /** How long it was after the meal before it that day: only while meal timing is on, on a day whose log can be trusted. */
    val gap: MacroGap?,
)

@Serializable
data class MacroGap(
    val lasted: MacroDuration,
    /** One of [MacroGapBands], for its colour. */
    val band: String,
    /** "3–5 h". */
    val label: String,
)

/** How far apart two meals were. */
object MacroGapBands {
    /** Under two hours. */
    const val CLOSE = "close"
    const val SHORT = "short"

    /** Three to five hours, which is what's aimed at. */
    const val SPACED = "spaced"
    const val LONG = "long"
}

/** A food logged. */
@Serializable
data class MacroFoodRow(
    val id: String,
    /** As it's said: "Greek yogurt, nonfat". */
    val name: String,
    /** As the catalog has it: "Yogurt, Greek, plain, nonfat". */
    val fullName: String,
    /** Its amount: "170 g". */
    val caption: String,
    val marker: String,
    val kcal: Int,
    /** Whether its numbers are a guess ("≈"). */
    val estimate: Boolean,
    /** Whether its time is still to come. */
    val later: Boolean,
    /** The macro giving most of its calories (one of [MacroKinds]) and its grams. Null for a food with none. */
    val leadMacro: String?,
    val leadGrams: Int?,
    val timeMillis: Long,
)

/** A day within a sentence, as in "Same as yesterday". */
@Serializable
data class MacroRelativeDay(
    val day: String,
    /** One of [MacroRelativeDays], and of [MacroPlacedDays] for where food was taken. */
    val said: String,
)

/** How a [MacroRelativeDay] is said. */
object MacroRelativeDays {
    const val TODAY = "today"
    const val YESTERDAY = "yesterday"

    /** By its date, as the page writes it. */
    const val DATE = "date"
}

/** How a day is said where food is added to it ([MacroLogDay.named]). */
object MacroNamedDays {
    const val TODAY = "today"

    /** By its weekday: it's within six days either side. */
    const val WEEKDAY = "weekday"

    /** By its date, as the page writes it. */
    const val DATE = "date"
}

/** A usual time with nothing logged near it yet, and what was last eaten then. */
@Serializable
data class MacroUsualMeal(
    /** What says which it is to [MacroAgainRequest]. It's another once what's offered then is. */
    val id: String,
    /** "Lunch". */
    val title: String,
    /** Where a tap logs it. */
    val timeMillis: Long,
    /** The day it was last eaten. */
    val sameAs: MacroRelativeDay,
    val kcal: Int,
    /** What it was: the saved meal's name, the food's when it was one, else its biggest foods ("Fish, potatoes and oil"). */
    val name: String,
    /** The same for a screen reader, and for a [MacroTap]: a food alone as the catalog has it. */
    val fullName: String,
    /** The markers of its first three foods. */
    val foods: List<String>,
)

/** A tap from logging something again, on the Now row. */
@Serializable
data class MacroNowChip(
    /** What says which it is to [MacroAgainRequest], within its visit. */
    val id: String,
    /** One of [MacroNowChips]. */
    val kind: String,
    val name: String,
    /** What it is in full, for a screen reader: the food's whole name, or the names of the foods. */
    val detail: String?,
    /** How many foods a tap logs. */
    val foods: Int,
    /** The day a [MacroNowChips.SAME_AS] was eaten. */
    val sameAs: MacroRelativeDay?,
    val kcal: Int,
)

/** What a [MacroNowChip] is. */
object MacroNowChips {
    /** What was eaten around now on a recent day. */
    const val SAME_AS = "sameAs"

    /** A saved meal. */
    const val MEAL = "meal"
    const val FOOD = "food"
}

/** Open hours in a row, each by when it starts, which is where a tap on it logs. */
@Serializable
data class MacroHours(
    /** The few offered before the rest are asked for. */
    val offered: List<Long>,
    /** Whether there are others, for More beside those offered. */
    val more: Boolean,
    /** All of them, by where they fall against the hours the Log tab shows. */
    val earlier: List<Long>,
    val shown: List<Long>,
    val later: List<Long>,
)

/** Something to log again. */
@Serializable
data class MacroAgainRequest(
    /** A UUID made for the tap: sent again with the same one, a request is answered again and not done again. */
    val action: String,
    /** The day on screen; null is today. */
    val day: String?,
    /** The [MacroLogRequest.visit] the day was asked for with. */
    val visit: Int,
    /** One of [MacroAgain]. */
    val kind: String,
    val ids: List<String>,
    /**
     * When it was eaten. Null is now, or for a food on another day that day at this time. For a [MacroAgain.USUAL] it's the meal's own
     * time, and only the model here reads it, to tell its row by: Swift goes by the meal's id, at the time it was offered for.
     */
    val toMillis: Long?,
)

/** What a [MacroAgainRequest] logs. */
object MacroAgain {
    /** `ids` are foods, logged on the day on screen. */
    const val FOOD = "food"

    /** `ids` are a meal's foods, logged now. */
    const val MEAL = "meal"

    /** `ids` is one of the visit's [MacroNowChip]s, logged now as that visit was offered it, though it may be over. */
    const val CHIP = "chip"

    /**
     * `ids` is the one [MacroUsualMeal], logged at its time as the page offered it, whatever its day has had since. `toMillis` is
     * that time, by which the model tells its row; Swift doesn't read it.
     */
    const val USUAL = "usual"

    /** The same for the `ids` of a [MacroCatchUpAll], in one write. Those that are all in already are left alone. */
    const val ALL_USUAL = "allUsual"
}

/** Foods to delete. */
@Serializable
data class MacroFoodsRequest(
    /** As in [MacroAgainRequest]. */
    val action: String,
    val ids: List<String>,
)

/** What an action did, for the line that says so ([ReceiptText]), and what takes it back. */
@Serializable
data class MacroReceipt(
    /** One of [MacroReceipts]. */
    val kind: String,
    /** The one food's or the meal's; null for several foods. */
    val name: String?,
    /** How many foods it did this to, or for [MacroReceipts.NOT_SAVED] and [MacroReceipts.NOT_UNDONE] how many it didn't. */
    val foods: Int,
    /** How many the meal has, when some of them were left out on purpose. */
    val of: Int?,
    /** How many more there were to do that the store passed over, when it took the rest. */
    val unsaved: Int?,
    val meals: Int?,
    val kcal: Int,
    /** Milligrams, in place of the calories of a drink with next to none. */
    val caffeine: Int?,
    /** Where a move or a copy went: to a day, at its foods' own times or at [toMillis], to [toNow] or to [toDays], how many. */
    val toDay: MacroRelativeDay?,
    val toMillis: Long?,
    val toNow: Boolean,
    val toDays: Int?,
    /** The [unsaved] foods of a move, which are where they were and stay picked out. */
    val left: List<String>?,
    val weight: MacroWeight?,
    /** What was drunk or taken, for what's tracked beside the food. */
    val tracker: MacroTrackerNews?,
    /** What logging or moving food did to a fast. */
    val fast: MacroFastChange?,
    /**
     * The calories left of the day it was logged on, for a package logged under the camera, where the page behind can't be seen. Below 0 for
     * what's over. Null for all else, and without a target.
     */
    val dayLeft: Int?,
    /** What [MacroLogBridge.undo] takes to take it back; null when there's nothing to. */
    val undo: Int?,
    /** For what was refused, whether trying the same again may do it. Null for what was done, and when there was nothing to do. */
    val canRetry: Boolean?,
    /** Whether the action had been answered before, and this is that answer again: it has been said. */
    val repeated: Boolean,
    val status: MacroAppStatus,
) : MacroRefusal

@Serializable
data class MacroFastChange(
    /** One of [MacroFastChanges]. */
    val kind: String,
    /** How long the fast ran: [MacroFastChanges.ENDED]. */
    val lasted: MacroDuration?,
)

/** What food did to a fast. */
object MacroFastChanges {
    const val ENDED = "ended"

    /** It runs again: the meal that had ended it was moved away. */
    const val RUNNING = "running"
}

/** What a [MacroReceipt] says was done. */
object MacroReceipts {
    const val LOGGED = "logged"
    const val LOGGED_AGAIN = "loggedAgain"
    const val LOGGED_MEAL = "loggedMeal"
    const val LOGGED_MEALS = "loggedMeals"
    const val MOVED = "moved"
    const val COPIED = "copied"
    const val DELETED = "deleted"
    const val MEAL_SAVED = "mealSaved"
    const val MEAL_UPDATED = "mealUpdated"
    const val MEAL_DELETED = "mealDeleted"
    const val WEIGHED_IN = "weighedIn"
    const val WATER = "water"

    /** "Take all" of a time of day. One dose alone is [SAVED]. */
    const val DOSES_TAKEN = "dosesTaken"

    /** A dose outside the plan. */
    const val EXTRA_TAKEN = "extraTaken"
    const val FAST_STARTED = "fastStarted"

    /** By hand. A fast that food ended is said with the food ([MacroReceipt.fast]). */
    const val FAST_ENDED = "fastEnded"

    /**
     * What its own row or button shows (an amount or a time, a weigh-in ignored, used again or deleted, a day marked, a dose tapped, a
     * fast's goal or start): it has no line of its own and no Undo.
     */
    const val SAVED = "saved"
    const val UNDONE = "undone"

    /** There was nothing to do: it's in, gone or taken back already. */
    const val NOTHING = "nothing"

    /** The store took none of it, and trying again wouldn't change that. */
    const val NOT_SAVED = "notSaved"

    /** The store took none of what an Undo would have brought back. */
    const val NOT_UNDONE = "notUndone"

    /**
     * It can't be done any more: the food it was for has been deleted meanwhile, or changed by anything but the amount's own sheet
     * since that opened, or what an Undo would take back has been changed by something newer, or it's too long ago.
     */
    const val TOO_LATE = "tooLate"
}

/** A weight as it's shown, with a point for its mark. */
@Serializable
data class MacroWeight(
    val text: String,
    /** "kg" or "lb". */
    val unit: String,
)
