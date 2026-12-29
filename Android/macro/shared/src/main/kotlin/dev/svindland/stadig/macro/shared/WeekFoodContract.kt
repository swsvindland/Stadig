package dev.svindland.stadig.macro.shared

import kotlinx.serialization.Serializable

// This week's food on Today, and what's put away: the mirror of MacroCore's WeekFoodContract.swift, held to it as MacroContract.kt is to
// MacroContract.swift.

/** "Not now" on [key], with what's been put away already. */
@Serializable
data class MacroPutAwayRequest(
    /** A nutrient's ([MacroNutrient.key]), or a fix's ([MacroWeekFix.key]). */
    val key: String,
    val hidden: List<MacroPutAway>,
)

/** The whole list to keep: what has come back is left out. */
@Serializable
data class MacroPutAwayList(
    val hidden: List<MacroPutAway>,
)

@Serializable
data class MacroWeekFoodRequest(
    val hidden: List<MacroPutAway>,
    /** Whether to look for the fix's food when it hasn't been looked for: that reads the catalog. */
    val search: Boolean,
)

/** The week's food on Today: its numbers, once there are days enough, and the one fix it calls for. Nothing is shown with neither. */
@Serializable
data class MacroWeekFood(
    val revision: Long,
    val analysis: Long,
    val today: String,
    val numbers: MacroWeekNumbers?,
    val fix: MacroWeekFix?,
    /** Whether the fix's food is still to be looked for. The one found before is there meanwhile. */
    val finding: Boolean,
)

@Serializable
data class MacroWeekNumbers(
    /** Complete days read. */
    val days: Int,
    /** Null when too little of the food says how processed it is. */
    val ultra: MacroWeekUltra?,
    val fermentedDays: Int,
    /** Of those days, on the ruler. */
    val fermentedShare: Double,
    /** One of [MacroQualityStatuses]. */
    val fermentedStatus: String,
    /** Null until it's known. */
    val fiber: MacroWeekFiber?,
)

@Serializable
data class MacroWeekUltra(
    val percent: Int,
    /** The percent to stay under. */
    val aim: Int,
    /** The two on the ruler. */
    val share: Double,
    val mark: Double,
    /** One of [MacroQualityStatuses]. */
    val status: String,
)

@Serializable
data class MacroWeekFiber(
    val label: String,
    /** A day, whole, as the row shows it. */
    val shown: Int,
    /** The same as it's said aloud. */
    val amount: MacroQuantity,
    val target: MacroQuantity,
    /** Of the target, on the ruler. */
    val share: Double,
)

/** The one thing the week's food calls for. */
@Serializable
data class MacroWeekFix(
    /** One of [MacroWeekFixes]. */
    val kind: String,
    /** What "Not now" puts away ([MacroAppModel.putAway]). */
    val key: String,
    /** The nutrient's name: as it's said in a sentence for [MacroWeekFixes.LOW], "magnesium", and on its own for "Sodium". */
    val nutrient: String?,
    /** The food to log ([logFix]). */
    val food: MacroFixFood?,
    /** The foods most of it came from: two at most for [MacroWeekFixes.HIGH], and the one to swap for [MacroWeekFixes.ULTRA]. */
    val sources: List<String>,
    /** Why the nutrient matters, or what to have instead of the food to swap: Swift's own words, for a row with no food. */
    val says: String?,
)

object MacroWeekFixes {
    const val LOW = "low"
    const val HIGH = "high"
    const val ULTRA = "ultra"
    const val FERMENTED = "fermented"
}

/** A food at the portion that a tap logs. */
@Serializable
data class MacroFixFood(
    /** What a tap on it sends back. */
    val id: String,
    val name: String,
    /** Whether it's one the person already eats. */
    val yours: Boolean,
    val portion: MacroPortion,
    /** How much of the nutrient that has. Null for a fermented food, which counts for the day. */
    val adds: MacroQuantity?,
)

/** "1½" and "cups", with a point for its mark ([MacroNumbers.marked]). */
@Serializable
data class MacroPortion(
    val text: String,
    val unit: String,
)

/** The tap that logs a fix's food. */
@Serializable
data class MacroFixRequest(
    val action: String,
    /** [MacroFixFood.id]. */
    val id: String,
)
