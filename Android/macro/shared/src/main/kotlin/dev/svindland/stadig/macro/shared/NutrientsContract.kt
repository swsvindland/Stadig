package dev.svindland.stadig.macro.shared

import kotlinx.serialization.Serializable

// Vitamins and minerals, and food quality: the mirror of MacroCore's NutrientsContract.swift and FoodQualityContract.swift, held to them as
// MacroContract.kt is to MacroContract.swift. A place on a ruler goes from 0 to 1, and a percent is a whole one.

/** An amount rounded as it's shown: 2150.0 and "mg", 3.2 and "µg". [MacroNumbers.amount] writes it. */
@Serializable
data class MacroQuantity(
    val value: Double,
    val unit: String,
)

/** A nutrient a day over the week's complete days, against its target. */
@Serializable
data class MacroNutrient(
    val key: String,
    val label: String,
    /** Why it matters. */
    val why: String,
    /** Null when too little of the food says. */
    val amount: MacroQuantity?,
    /** Whether that's worked out for the foods that don't list it, and is said as "about". */
    val estimated: Boolean,
    val target: MacroQuantity?,
    /** Where the amount is on the row's ruler, and past 1 when it runs off it. */
    val share: Double,
    /** Where the target is. */
    val mark: Double,
    /** One of [MacroStandings]. */
    val standing: String,
    /** The safe upper limit, for one that's over it. */
    val upper: MacroQuantity?,
    /** The percent of the calories eaten that listed it, when that's some and not all. */
    val listed: Int?,
    /** How much a day of it came from supplements. */
    val supplements: MacroQuantity?,
    /** The one or two foods most of it came from, while it's off its target. */
    val sources: List<String>,
)

/** How a nutrient stands. Past a safe upper limit isn't the same as past a limit to stay under. */
object MacroStandings {
    const val LOW = "low"
    const val OVER_LIMIT = "overLimit"
    const val OVER = "over"
    const val FINE = "fine"
    const val UNKNOWN = "unknown"
}

/** The nutrients watched, on Progress. */
@Serializable
data class MacroNutrientsCard(
    /** Complete days read. */
    val days: Int,
    /** Whether they're enough to say anything. */
    val ready: Boolean,
    /** How many the page of all of them has. */
    val count: Int,
    /** None until it's ready. Fiber is under food quality. */
    val rows: List<MacroNutrient>,
)

/** Every nutrient followed. */
@Serializable
data class MacroNutrientsScreen(
    val revision: Long,
    val analysis: Long,
    val today: String,
    val days: Int,
    /** In the order they matter, and none that's empty. */
    val bands: List<MacroNutrientBand>,
)

@Serializable
data class MacroNutrientBand(
    /** One of [MacroNutrientStatuses]. */
    val status: String,
    val rows: List<MacroNutrient>,
)

object MacroNutrientStatuses {
    const val LOW = "low"
    const val HIGH = "high"
    const val OK = "ok"
    const val UNKNOWN = "unknown"
}

/** How processed the week's food was, the days with something fermented, and fiber. */
@Serializable
data class MacroQualityCard(
    /** Complete days read. */
    val days: Int,
    /** Whether they're enough to say anything. */
    val ready: Boolean,
    /** The percent of the calories that were ultra-processed. Null when too little of the food says how processed it is. */
    val ultra: Int?,
    /** The percent to stay under. */
    val aim: Int,
    /** One of [MacroQualityStatuses]. */
    val ultraStatus: String,
    /** Whole foods first. */
    val groups: List<MacroFoodGroup>,
    /** The one or two foods that gave the most of it, while there's something to do about it. */
    val mostFrom: List<MacroUltraSource>,
    /** Whether it's past the aim, and what a trial found is said. */
    val trial: Boolean,
    /** The percent of the calories whose group is known. */
    val known: Int,
    /** Whether that's little enough to say. */
    val partly: Boolean,
    val fermentedDays: Int,
    /** One of [MacroQualityStatuses]. */
    val fermentedStatus: String,
    /** The one or two fermented foods eaten most often. */
    val fermentedFoods: List<String>,
    /** Null until it's known. */
    val fiber: MacroNutrient?,
)

object MacroQualityStatuses {
    const val GOOD = "good"
    const val FAIR = "fair"
    const val OFF = "off"
    const val UNKNOWN = "unknown"
}

/** One group of the bar. */
@Serializable
data class MacroFoodGroup(
    /** One of [MacroFoodGroups]. */
    val kind: String,
    val label: String,
    /** Of the calories whose group is known. 0 for one eaten without a calorie, which is said and not drawn. */
    val share: Double,
    val percent: Int,
    /** Whether it has a name under the bar. */
    val listed: Boolean,
)

object MacroFoodGroups {
    const val WHOLE = "whole"
    const val CULINARY = "culinary"
    const val PROCESSED = "processed"
    const val ULTRA_PROCESSED = "ultraProcessed"
}

@Serializable
data class MacroUltraSource(
    val name: String,
    val percent: Int,
)

/** A portion's vitamins and minerals, in the amount sheet. */
@Serializable
data class MacroPortionNutrients(
    /** Each that the food lists, in the order they're followed. */
    val rows: List<MacroPortionNutrient>,
    val sugar: MacroQuantity?,
)

@Serializable
data class MacroPortionNutrient(
    val key: String,
    val label: String,
    val value: MacroQuantity,
    /** Of the day's target. Null for a nutrient without one. */
    val percent: Int?,
)
