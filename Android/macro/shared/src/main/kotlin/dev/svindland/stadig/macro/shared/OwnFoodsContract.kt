package dev.svindland.stadig.macro.shared

import kotlinx.serialization.Serializable

// "Your numbers" and a food's star, as MacroCore has them in OwnFoodsContract.swift: held to it as MacroContract.kt is to MacroContract.swift.
// Swift reads what's typed. Its own answers have a point for the decimal mark, which Kotlin writes as the phone does and sends back in `mark`.

/** A food's name and numbers as they're typed. */
@Serializable
data class MacroFoodTyped(
    val name: String,
    val brand: String,
    val kcal: String,
    val protein: String,
    val carbs: String,
    val fat: String,
    /** The decimal mark the numbers are written with. */
    val mark: String,
)

/** What the numbers screen asks for as it opens and as somebody types. */
@Serializable
data class MacroFoodEditorRequest(
    /** The amount on the sheet under it, with its state and without a key. The numbers are for that much of the food. */
    val amount: MacroAmountRequest,
    /** [MacroFoodEditor.copy], which the answer has again; null as it opens. */
    val copy: String?,
    /** Null as it opens. */
    val typed: MacroFoodTyped?,
)

@Serializable
data class MacroFoodEditorScreen(
    /** Null when the food has gone: the screen closes. */
    val editor: MacroFoodEditor?,
)

@Serializable
data class MacroFoodEditor(
    /** Which food it is, as it was when the screen opened. A save sends it back. */
    val copy: String,
    /** As it was sent, or what the fields open with, with a point for the mark. */
    val typed: MacroFoodTyped,
    /** What the heading calls it: "Banana". */
    val short: String,
    /** Of the name as it's typed. */
    val marker: String,
    /** What the numbers are for: "1 serving · 28 g". */
    val per: String,
    /** Whether it's one of the person's own, which is changed in place, and not a catalog's. */
    val own: Boolean,
    /** The catalog whose numbers it can have again: "usda", "off". Null for a food nobody corrected, or whose catalog isn't here. */
    val catalog: String?,
    /** The numbers typed that aren't numbers, of [MacroFoodFields], in the fields' order. */
    val refused: List<String>,
    /** Whether every field reads and it still can't be saved, since no food has that much in so little. */
    val tooMuch: Boolean,
    val canSave: Boolean,
)

/** The numbers of a food that can be typed. */
object MacroFoodFields {
    const val KCAL = "kcal"
    const val PROTEIN = "protein"
    const val CARBS = "carbs"
    const val FAT = "fat"
}

@Serializable
data class MacroFoodSave(
    /** The tap, a UUID: sent again it's done once. */
    val action: String,
    /** As the screen had it ([MacroFoodEditorRequest.amount]). */
    val amount: MacroAmountRequest,
    /** [MacroFoodEditor.copy]. */
    val copy: String,
    /** Null for the catalog's numbers again. */
    val typed: MacroFoodTyped?,
)

@Serializable
data class MacroFoodSaved(
    /** One of [MacroFoodSavedKinds]. */
    val kind: String,
    /** The amount sheet as it stands now, which [editor] is for as well. Null when the food has gone. */
    val amount: MacroAmount?,
    /** The food as it is now, for [MacroFoodSavedKinds.TOO_LATE] alone. */
    val editor: MacroFoodEditor?,
    val status: MacroAppStatus,
)

/** What came of a save. */
object MacroFoodSavedKinds {
    const val SAVED = "saved"

    /** Nothing was changed, so nothing was written. */
    const val UNCHANGED = "unchanged"

    /** The food was changed somewhere else since the screen opened, and nothing was written over that. */
    const val TOO_LATE = "tooLate"

    /** It can't be saved as it's typed, or the store has a copy from a newer version. */
    const val NOT_SAVED = "notSaved"
}

/** Whether a food is to have a star: how it should be and not a turn, so a tap sent twice comes to the same. */
@Serializable
data class MacroFavoriteChange(
    val food: String,
    val on: Boolean,
)

/** Whether a food has a star now. */
@Serializable
data class MacroFavorite(
    val food: String,
    val on: Boolean,
    val status: MacroAppStatus,
)
