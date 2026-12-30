package dev.svindland.stadig.macro.shared

import kotlinx.serialization.Serializable

// A food's amount and a quick add, as their sheets have them: the mirror of MacroCore's AmountContract.swift, held to it as
// MacroContract.kt is to MacroContract.swift.
//
// Every number written out here has a point for its mark: [MacroNumbers.marked] puts the phone's own in its place.

/** The amount of one food, and the key pressed on it. With neither [state] nor [key] the sheet opens. */
@Serializable
data class MacroAmountRequest(
    /** The food logged whose amount it is ([MacroFoodRow.id]), or the food of [meal]; null for one to log. */
    val entry: String?,
    /** The catalog's food to log ("usda:170903"); null for one that's logged. */
    val food: String?,
    /** The saved meal [entry] is a food of, whose amount is saved with a [MacroMealChange] and not with a [MacroAmountSave]. */
    val meal: String?,
    /**
     * The amount as the answer before had it ([MacroAmount.state]). Swift keeps nothing between two keys, so that a sheet goes on where
     * it was after the app has been ended.
     */
    val state: MacroAmountState?,
    val key: MacroAmountKey?,
)

/** The amount being set, as it goes there and back. Kotlin reads only [selected], for the mark on the numeral. */
@Serializable
data class MacroAmountState(
    /** What the keys have made, with a point: "1½", "0.", or empty. */
    val text: String,
    /** The unit's id; null for a multiple of what was logged. */
    val unit: String?,
    /** Whether the next key replaces it. */
    val selected: Boolean,
    /** Whether the person entered it, which a change of unit then keeps. */
    val typed: Boolean,
    /** What the choices are multiples of. */
    val base: Double,
    /** The unit and the count it opened at, which tell whether it's been changed. */
    val openedUnit: String?,
    val openedCount: Double,
    /** The logged food as it was when the sheet opened. Of a food to log, the numbers it was shown at: null for the catalog's. */
    val copy: String?,
    /** The sheet itself, as two can be opened on the same copy. Null for a food to log. */
    val sheet: String?,
)

@Serializable
data class MacroAmountKey(
    /** One of [MacroAmountKeys]. */
    val kind: String,
    /** The digit "5", the fraction "½" or the unit's id. Null for any other key. */
    val value: String?,
    /** The choice's [MacroAmountChoice.value], or the place on the ruler. Null for any other key. */
    val number: Double?,
)

/** What a key does. */
object MacroAmountKeys {
    const val DIGIT = "digit"
    const val POINT = "point"
    const val DELETE = "delete"

    /** Does nothing while the unit is one nobody halves ([MacroAmount.fractions]). */
    const val FRACTION = "fraction"

    /** − and +, a step at a time. */
    const val LESS = "less"
    const val MORE = "more"

    /** One of [MacroAmount.choices]. */
    const val CHOOSE = "choose"

    /** A place on the ruler: the amount is the step nearest it. A screen reader goes a step at a time, past [MacroAmountRuler.most] too. */
    const val RULER = "ruler"

    /** One of [MacroAmount.units]. */
    const val UNIT = "unit"
}

/** The amount sheet. */
@Serializable
data class MacroAmountScreen(
    /** Null when the food has gone: the sheet closes. */
    val amount: MacroAmount?,
    /**
     * Whether the state that was sent has been let go of, and the key with it: something else has changed the food since, or it isn't
     * counted that way any more. [amount] is then the food as it opens now.
     */
    val letGo: Boolean,
)

@Serializable
data class MacroAmount(
    val state: MacroAmountState,
    /** As the catalog has it: "Yogurt, Greek, plain, nonfat". */
    val name: String,
    /** Null too when it only says the name again. */
    val brand: String?,
    val marker: String,
    /** Where its numbers are from: "usda". Null for a food that isn't in a catalog, or not any more. */
    val source: String?,
    /** Whether its numbers are the person's own in place of the [source]'s: "Your numbers, corrected from USDA FoodData Central". */
    val corrected: Boolean,
    /** Whether the person has starred the food. Null where there's no star to tap: a food that's logged, or a saved meal's. */
    val favorite: Boolean?,
    /** The amount in big numerals: "1½", "0.5", and "0" for nothing. */
    val shown: String,
    /** What it's counted in: "g", "slice". Null for a multiple of what was logged, which [times] says. */
    val unitLabel: String?,
    /** The amount that was logged, as in "2 × 1 serving". Null for a food counted in units. */
    val times: String?,
    /** The units to choose from, the one it opened in first. Empty when there's no other. */
    val units: List<MacroChoice>,
    /** The id of the one it's in. */
    val unit: String?,
    /** Half to twice the usual amount. */
    val choices: List<MacroAmountChoice>,
    /** Null for a multiple of what was logged. */
    val ruler: MacroAmountRuler?,
    /** What it comes to. */
    val kcal: Int,
    val protein: Int,
    val carbs: Int,
    val fat: Int,
    /** What that has of vitamins and minerals. Null without a food behind it, and for one that lists none. */
    val nutrients: MacroPortionNutrients?,
    /** Whether there's an amount to save. */
    val canSave: Boolean,
    /** Whether the food's own numbers can be put right from here: not a saved meal's, nor a food that's in no catalog. */
    val canEdit: Boolean,
    /** Whether the fraction keys do anything: nobody halves a gram. */
    val fractions: Boolean,
    /** Whether the amount is another than it opened at. */
    val changed: Boolean,
    /** When it was eaten. Null for a food to log, and for one of a saved meal. */
    val timeMillis: Long?,
)

/** One of half to twice the usual amount. */
@Serializable
data class MacroAmountChoice(
    /** What a tap on it sends back. */
    val value: Double,
    /** "0.5", "1½", "150". */
    val text: String,
    /**
     * "lb", "cups". Null for a count on its own, which iOS writes with its thousands apart ([MacroNumbers.marked]'s `grouped`), and in
     * a multiple of what was logged is said as "1.5×".
     */
    val unit: String?,
    /** Whether the amount is this one. */
    val chosen: Boolean,
)

/** The ruler under the amount, from nothing to [most]. */
@Serializable
data class MacroAmountRuler(
    /** Where its thumb is; past [most] for a larger amount, whose thumb stands at the end. */
    val value: Double,
    val most: Double,
    /** From one place it stops at to the next. */
    val step: Double,
    /** The amount for a screen reader: "1½" and "cups". */
    val text: String,
    val unit: String,
)

/** Save, or Add for a food to log. */
@Serializable
data class MacroAmountSave(
    /** A UUID of the tap's own: the same tap tried again has the same one, and another tap on the same sheet another. */
    val action: String,
    /** The amount on screen. */
    val request: MacroAmountRequest,
    /**
     * The id of the food to log, a UUID made as its sheet opened and kept for as long as it's open: another tap, when the answer to the
     * one before was lost, takes the place of what that one logged. Null for a food that's logged, which has its own.
     */
    val record: String?,
    /**
     * When it was eaten, if the person has picked a time. Null keeps a logged food's own, and for one to log is now, or this time on
     * another [day].
     */
    val toMillis: Long?,
    /** The day on screen, for a food to log; null is today. */
    val day: String?,
    /** How a food to log was found: "search", "recent". Null for one that's logged. */
    val source: String?,
)

/** Calories and macros as they're typed, for food that isn't worth finding. */
@Serializable
data class MacroQuickAdd(
    /** As typed, each. */
    val kcal: String,
    val protein: String,
    val carbs: String,
    val fat: String,
    /** Empty for "Quick add". */
    val name: String,
    /**
     * The phone's decimal mark ([MacroNumbers.mark]), which the numbers are read by: "1,000" is a thousand where that's a point, and
     * one where it's a comma.
     */
    val mark: String,
    /** The day on screen; null is today. */
    val day: String?,
    /** When it was eaten, if the person has picked a time. Null is now, or this time on another [day]. */
    val toMillis: Long?,
)

/** What a quick add comes to. */
@Serializable
data class MacroQuickAddScreen(
    /** The calories typed, or those of the grams when there are none. */
    val kcal: Int,
    val canAdd: Boolean,
    /** The day it lands on, for "Quick adds count toward today". */
    val day: MacroRelativeDay,
)

/** Add, in quick add. */
@Serializable
data class MacroQuickAddSave(
    /** As in [MacroAmountSave], both. */
    val action: String,
    val record: String,
    val typed: MacroQuickAdd,
)
