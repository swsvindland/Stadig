package dev.svindland.stadig.macro.shared

import kotlinx.serialization.Serializable

// Food taken to another time or day, and saved meals: the mirror of MacroCore's MealContract.swift, held to it as MacroContract.kt is to
// MacroContract.swift. What any of it did is said by a [MacroReceipt].

/** The foods picked out, and where they go: to [now], to a time or to [days], one of the three. */
@Serializable
data class MacroPlaceRequest(
    /** As in [MacroAgainRequest]. */
    val action: String,
    /** The foods logged ([MacroFoodRow.id]), of whichever days. Those that have been deleted since are left out. */
    val ids: List<String>,
    /** One of [MacroPlaceIntents]. */
    val intent: String,
    /** As a meal just eaten: a second apart, the last of them now. */
    val now: Boolean,
    /** A + on the page: the earliest food goes to this time, and the others follow as far apart as they were. */
    val toMillis: Long?,
    /** Each food at its own time of day. A move to several goes to the first of them, and leaves copies on the others. */
    val days: List<String>,
)

object MacroPlaceIntents {
    const val MOVE = "move"
    const val COPY = "copy"
}

/** The names a day can have where food was taken to it ([MacroReceipt.toDay]). */
object MacroPlacedDays {
    const val TODAY = "today"
    const val TOMORROW = "tomorrow"
    const val YESTERDAY = "yesterday"

    /** Any other day, said by its date. */
    const val DATE = "date"
}

/** Which meal a page shows: a saved one, or what food logged at a time would join. */
@Serializable
data class MacroMealRequest(
    /** The saved meal; null for the foods logged. */
    val saved: String?,
    /** The day on screen and the time the person picked, as in [MacroLoggerRequest], both. */
    val day: String?,
    val pickedMillis: Long?,
    /** The foods of a saved meal that are left out this time (the ids of [MacroMealFood.food]). */
    val skipping: List<String>,
)

@Serializable
data class MacroMealScreen(
    /** Null when nothing's logged around then, or the saved meal has been deleted. */
    val meal: MacroMeal?,
)

@Serializable
data class MacroMeal(
    /**
     * The saved meal it is, whether or not an amount of it is another. Null for any other, which is said by its time and how many foods
     * it has.
     */
    val name: String?,
    /** When its first food was eaten. Null for a saved meal's page, whose foods have no time. */
    val startMillis: Long?,
    /** In the order eaten. */
    val foods: List<MacroMealFood>,
    /** How many of them aren't left out, and what those come to. */
    val kept: Int,
    val kcal: Int,
    val protein: Int,
    val carbs: Int,
    val fat: Int,
    /** What foods logged are to the saved meals. Null for a saved meal's page. */
    val save: MacroMealSave?,
    /** When a saved meal is logged at. Null for foods logged. */
    val time: MacroLoggerTime?,
)

@Serializable
data class MacroMealFood(
    /** Its caption has the brand too: "Corner Dairy · 170 g". In a saved meal its time means nothing. */
    val food: MacroFoodRow,
    /** Whether it's logged with the meal this time. Always, for one that's logged. */
    val kept: Boolean,
)

/** What foods eaten together are to the saved meals, for the button that saves them as one. */
@Serializable
data class MacroMealSave(
    /** One of [MacroMealStates]. */
    val state: String,
    /** The saved meal they are, for [MacroMealStates.SAVED] and [MacroMealStates.CHANGED]. */
    val meal: String?,
    val name: String?,
    /** What a new meal of them is called when its name is left blank. */
    val suggestedName: String,
)

object MacroMealStates {
    /** One food, which isn't a meal to save. */
    const val ALONE = "alone"

    /** None of the saved meals. */
    const val NEW = "new"

    /** A saved meal, as it was saved. */
    const val SAVED = "saved"

    /** A saved meal with an amount changed: it can be updated, or saved as a new one. */
    const val CHANGED = "changed"
}

/** Something done to a saved meal, or with it. */
@Serializable
data class MacroMealChange(
    /** As in [MacroAgainRequest]. */
    val action: String,
    /** One of [MacroMealChanges]. */
    val kind: String,
    /** The saved meal. Null for [MacroMealChanges.SAVE], which makes one. */
    val meal: String?,
    /**
     * The id of the meal that [MacroMealChanges.SAVE] makes, a UUID made as its name is asked for: another tap, when the answer to the one
     * before was lost, takes the place of what that one saved.
     */
    val record: String?,
    /** Which foods, by [kind]. */
    val foods: List<String>,
    /** As typed, for [MacroMealChanges.SAVE] and [MacroMealChanges.RENAME]. */
    val name: String?,
    /** When [MacroMealChanges.LOG] logs it, as in [MacroMealRequest], both. */
    val day: String?,
    val pickedMillis: Long?,
    /** The amount on screen, of a food of this [meal], for [MacroMealChanges.REPLACE]. */
    val amount: MacroAmountRequest?,
)

/** What a [MacroMealChange] does. */
object MacroMealChanges {
    /** `foods`, which are logged, as a new meal under `name`; a blank one takes [MacroMealSave.suggestedName]. */
    const val SAVE = "save"

    /** `foods`, which are logged, as the meal's own, in place of those it had. */
    const val UPDATE = "update"

    /** `name`. A blank one, or the one it has, changes nothing. */
    const val RENAME = "rename"

    /** The food of `amount` at that amount from now on. */
    const val REPLACE = "replace"

    /** The one of `foods` out of it from now on. With the last one the meal is deleted. */
    const val REMOVE = "remove"
    const val DELETE = "delete"

    /** The meal logged, without the `foods` of it that are left out this time. */
    const val LOG = "log"
}
