package dev.svindland.stadig.macro.shared

import kotlinx.serialization.Serializable

// What's tracked beside the food, as Swift sends it: water and caffeine, the day's doses, and when meals were. The mirror of MacroCore's
// `TrackersContract.swift`; MacroContractTest holds the two to one set of files. A number comes as one, already rounded to the digits it's
// shown with, and the unit or word it's said with beside it: [MacroNumbers.amount] writes it as the phone does.

/** "3 h 10 m": the parts there are, in this order. */
@Serializable
data class MacroDuration(
    val days: Int?,
    val hours: Int?,
    val minutes: Int?,
)

/** A fast's goal: "16 h", or "3 days" when [days] says so. */
@Serializable
data class MacroGoal(
    val hours: Int,
    val days: Int?,
)

/** A time, and whether it's on the day it's said on. On another it's said with its weekday. */
@Serializable
data class MacroMoment(
    val millis: Long,
    val onToday: Boolean,
)

/** How much of a supplement: 2 and "softgels", 0.5 and "tsp". The word is already one or many. */
@Serializable
data class MacroServing(
    val count: Double,
    val unit: String,
)

/** Which day's [MacroTrackers] to read, today's with null. */
@Serializable
data class MacroTrackersRequest(
    val day: String?,
)

/** What's tracked on a day. Each is null while it's off, and all of it on a day ahead. */
@Serializable
data class MacroTrackers(
    val revision: Long,
    val analysis: Long,
    val today: String,
    val day: String,
    val past: Boolean,
    /**
     * When any of this next reads differently though nothing is written: a minute of a fast, another time of day, midnight. Null when
     * nothing will.
     */
    val asksAgainMillis: Long?,
    val drinks: MacroDrinks?,
    val doses: MacroDoses?,
    /** Today's alone. */
    val lastMeal: MacroLastMeal?,
    /** The fast into the day. Null too when the days it spans aren't logged in full. */
    val overnight: MacroOvernight?,
)

@Serializable
data class MacroDrinks(
    val total: MacroQuantity,
    val target: MacroQuantity,
    /** How much of the total is coffee, juice and the like, from the food log. Null for none. */
    val fromDrinks: MacroQuantity?,
    /** On the ruler, from 0 to 1. */
    val fraction: Double,
    /** Today's tile, whose two numbers are in one unit: 1.25 of 3 "L". */
    val tileTotal: Double,
    val tileTarget: Double,
    val tileUnit: String,
    val glasses: List<MacroGlass>,
    /** Today's. */
    val caffeine: MacroCaffeineDay?,
    /** A past day's milligrams. Null for none. */
    val caffeineTaken: Int?,
    /** Today's, when there's something to do. */
    val advice: MacroCaffeineAdvice?,
    /** Whether a cut-back is running. */
    val cuttingBack: Boolean,
    /** The standard drinks. Empty while the USDA catalog isn't there. */
    val quick: List<MacroQuickDrink>,
    /** The person's own, most logged first. */
    val usual: List<MacroUsualDrink>,
)

/** Water that one tap adds: "Glass", or 8 "oz" for somebody who drinks in ounces. */
@Serializable
data class MacroGlass(
    /** What a tap sends back, as it came. */
    val ml: Double,
    val name: String?,
    val size: MacroQuantity?,
    /** How much it is, for somebody who hears the button. */
    val volume: MacroQuantity,
)

@Serializable
data class MacroCaffeineDay(
    /** Milligrams. */
    val total: Int,
    /** The day's limit, or the week's step of a cut-back. */
    val limit: Int,
    /** On the ruler, from 0 to 1. */
    val fraction: Double,
    val over: Boolean,
    val lastMillis: Long?,
    /** Milligrams still active at bedtime, when that's worth a number. */
    val atBedtime: Int?,
)

/** The one thing to do about today's caffeine. */
@Serializable
data class MacroCaffeineAdvice(
    /** One of [MacroCaffeineAdvices]. */
    val kind: String,
    /** The limit that's passed or this week's step, what's left at bedtime, or the week's average. */
    val mg: Int,
    /** The cut-back's goal, and the day it holds from: [MacroCaffeineAdvices.STEP]. */
    val goal: Int?,
    val day: String?,
    /** Bedtime, and the time before which less is left at it: [MacroCaffeineAdvices.BEDTIME]. */
    val bedtimeMillis: Long?,
    val cutoffMillis: Long?,
)

object MacroCaffeineAdvices {
    /** Over the day's limit. */
    const val OVER = "over"

    /** Over the week's step of a cut-back. */
    const val OVER_STEP = "overStep"
    const val BEDTIME = "bedtime"
    const val STEP = "step"
    const val AVERAGE = "average"
}

@Serializable
data class MacroQuickDrink(
    /** What a tap sends back. */
    val id: String,
    /** One of [MacroQuickDrinks], for its picture. */
    val kind: String,
    val name: String,
)

object MacroQuickDrinks {
    const val COFFEE = "coffee"
    const val ESPRESSO = "espresso"
    const val TEA = "tea"
    const val GREEN_TEA = "green-tea"
}

@Serializable
data class MacroUsualDrink(
    /** What a tap sends back. */
    val id: String,
    val name: String,
    /** As it was logged: "1 can". */
    val amount: String,
)

/** A day's doses and what they come to. */
@Serializable
data class MacroDoses(
    val taken: Int,
    val skipped: Int,
    val open: Int,
    /** Whether there are doses and all are marked: then [count] is what was taken, and until then what's left to take. */
    val allMarked: Boolean,
    val count: Int,
    val times: List<MacroDoseTime>,
    /** Taken outside the plan. */
    val extras: List<MacroExtraDose>,
    /** The supplements still to take, for the tile, and all of the day's, for the line it folds to. */
    val openNames: List<String>,
    val names: List<String>,
    /** What an extra dose can be of. */
    val canTake: List<MacroStackName>,
)

@Serializable
data class MacroDoseTime(
    /** One of [MacroDoseTimes]. */
    val time: String,
    val label: String,
    /** Whether it's the time of day it is now. */
    val isNow: Boolean,
    /** Taken or skipped. */
    val done: Int,
    val total: Int,
    val open: Int,
    val doses: List<MacroDueDose>,
)

object MacroDoseTimes {
    const val MORNING = "morning"
    const val MIDDAY = "midday"
    const val AFTERNOON = "afternoon"
    const val EVENING = "evening"
    const val BEDTIME = "bedtime"
}

@Serializable
data class MacroDueDose(
    /** The two that name it ([MacroDoseId]). */
    val supplement: String,
    val dose: String,
    val name: String,
    val serving: MacroServing,
    /** One of [MacroDoseStates]. */
    val state: String,
    val takenMillis: Long?,
) {
    val id: MacroDoseId get() = MacroDoseId(supplement, dose)
}

object MacroDoseStates {
    /** Not marked, so not known either way. */
    const val OPEN = "open"
    const val TAKEN = "taken"
    const val SKIPPED = "skipped"
}

@Serializable
data class MacroExtraDose(
    val id: String,
    val name: String,
    val serving: MacroServing,
    val takenMillis: Long,
)

@Serializable
data class MacroStackName(
    val id: String,
    val name: String,
    /** What it comes in, "softgel" or "powder", for its picture. */
    val form: String,
)

/** The running fast against its goal, or how long it is since the last meal. */
@Serializable
data class MacroLastMeal(
    /** One of [MacroMealClocks]. */
    val kind: String,
    /** Null for [MacroMealClocks.NONE]. */
    val lasted: MacroDuration?,
    /** The fast on the ruler, from 0 to 1. */
    val fraction: Double?,
    val goal: MacroGoal?,
    val goalReached: Boolean,
    /** "lunch" or "snack", for "Since lunch" when it [isNamed] and "Since your snack" when it isn't. */
    val meal: String?,
    val isNamed: Boolean,
)

object MacroMealClocks {
    const val FASTING = "fasting"
    const val SINCE = "since"

    /** No meal in the last week. */
    const val NONE = "none"
}

@Serializable
data class MacroOvernight(
    val lasted: MacroDuration,
    val from: MacroMoment,
    val toMillis: Long,
)

/** Marks doses on the day their page showed. */
@Serializable
data class MacroDoseMark(
    /** Names this tap: a UUID in capitals, made once for it. Sending it again gets the answer it had. */
    val action: String,
    val day: String,
    /** What to mark them, one of [MacroDoseStates]: [MacroDoseStates.OPEN] takes the mark off. */
    val state: String,
    val doses: List<MacroDoseId>,
    /** The time of day whose "Take all" it is, one of [MacroDoseTimes]. Null for a tap on one dose. */
    val time: String?,
)

@Serializable
data class MacroDoseId(
    val supplement: String,
    val dose: String,
)

/** One dose more than the plan has. */
@Serializable
data class MacroExtraRequest(
    val action: String,
    val day: String,
    val supplement: String,
)

/** Deletes doses taken outside the plan. */
@Serializable
data class MacroDosesRequest(
    val action: String,
    val ids: List<String>,
)

@Serializable
data class MacroWaterRequest(
    val action: String,
    val day: String,
    /** A [MacroGlass]'s. */
    val ml: Double,
)

/** Logs a drink that was offered: one of the two. */
@Serializable
data class MacroDrinkRequest(
    val action: String,
    val day: String,
    /** A [MacroQuickDrink]'s id. */
    val quick: String?,
    /** A [MacroUsualDrink]'s id. */
    val usual: String?,
)

/** What a receipt says of something tracked. */
@Serializable
data class MacroTrackerNews(
    /** [MacroReceipts.WATER]: how much. */
    val volume: MacroQuantity?,
    /** [MacroReceipts.DOSES_TAKEN]: how many, and which time of day's, as it's said in a sentence: "morning". */
    val doses: Int?,
    val time: String?,
    /** [MacroReceipts.EXTRA_TAKEN]: how much of what the receipt names. */
    val serving: MacroServing?,
    /** [MacroReceipts.FAST_STARTED]: when it began, and toward what. */
    val from: MacroMoment?,
    val goal: MacroGoal?,
    /** [MacroReceipts.FAST_ENDED]: how long it ran. */
    val lasted: MacroDuration?,
)
