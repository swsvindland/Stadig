package dev.svindland.stadig.macro.shared

import kotlinx.serialization.Serializable

// A label read from a photo or by a scan, and the food that's made of it, as Swift sends them. The mirror of MacroCore's
// `LabelContract.swift`; MacroContractTest holds the two to one set of files. What's read and what's typed is the page's until it's saved:
// Swift keeps nothing of it, so it belongs in the page's saved state, and an answer has all it takes to go on from it.

// What was read.

/** A photo of a label, as what a recogniser reads in it. */
@Serializable
data class MacroLabelPicture(
    /** One of [MacroPackageKinds]: a food has Nutrition Facts, and a supplement Supplement Facts. */
    val kind: String,
    /** The package's, which is kept with what's made of the label: the one that nothing knew, or the one the camera had seen. */
    val barcode: String?,
    /** How the picture reads upright, and then turned as far as an answer has asked for ([MacroLabelOpened.turn]), in that order. */
    val turns: List<MacroLabelTurn>,
    /** The phone's decimal mark ([MacroNumbers.mark]), which the fields open with. */
    val mark: String,
)

/** What the picture reads turned this many degrees clockwise: 0, 90 or 270. */
@Serializable
data class MacroLabelTurn(
    val turned: Int,
    /** The picture's size in pixels, turned as it is. */
    val width: Int,
    val height: Int,
    val lines: List<MacroReadLine>,
)

/** What was read, to be looked at before it's kept: one of the three, or none, when there's no label in it. */
@Serializable
data class MacroLabelOpened(
    /** The picture isn't the right way up: read it again turned this far, and send that along with the turns so far. */
    val turn: Int?,
    /** Of a food. */
    val review: MacroLabelReview?,
    /** Of a bottle: the editor, filled in. */
    val supplement: MacroSupplementEditor?,
)

/** A food's label as it was read, per serving. The page sends it back as it was. */
@Serializable
data class MacroLabelReading(
    /** The measure as the label has it: "2/3 cup". */
    val servingLabel: String?,
    val servingGrams: Double?,
    val servingMilliliters: Double?,
    /** By key. Of calories, protein, carbs and fat, one that wasn't read is 0 here and among the [missing]. */
    val amounts: Map<String, Double>,
    /** Whether the calories were worked out from the rest. */
    val estimatedCalories: Boolean,
    val warnings: List<String>,
    val missing: List<String>,
)

// The review.

/** A food on its way from its label. The page keeps it, sends it with what's typed by now, and gets it back. */
@Serializable
data class MacroLabelDraft(
    /** The food's, made as the review opens: however often it's saved, and also when the app was ended meanwhile, it's one food. */
    val id: String,
    val reading: MacroLabelReading,
    val barcode: String?,
    /** The fields, with the decimal mark they're written with. */
    val typed: MacroFoodTyped,
)

/** The review as it opens, and what's to be said of what's typed in it. */
@Serializable
data class MacroLabelReview(
    val draft: MacroLabelDraft,
    /** What the numbers are per. Null for a serving of which the label doesn't say how much it is. */
    val per: MacroReadServing?,
    val notes: List<MacroLabelNote>,
    /** The numbers typed that aren't numbers, each one of [MacroFoodFields], in the fields' order. */
    val refused: List<String>,
    val canSave: Boolean,
)

/** Something to look at again, in the order to say it. */
@Serializable
data class MacroLabelNote(
    /** One of [MacroLabelNoteKinds]. */
    val kind: String,
    /** For [MacroLabelNoteKinds.UNREAD]: which of [MacroLabelValues]. */
    val values: List<String>,
)

object MacroLabelNoteKinds {
    /** These weren't read, and are to be filled in. */
    const val UNREAD = "unread"

    /** The calories were worked out from the macros. */
    const val ESTIMATED = "estimated"

    /** The calories don't add up from the macros. */
    const val DONT_ADD_UP = "dontAddUp"

    /** A part is more than its total, like sugars over carbs. */
    const val PART_OVER_TOTAL = "partOverTotal"

    /** The one that's always there: check the numbers against the label. */
    const val CHECK = "check"
}

/** The review with what's typed by now. */
@Serializable
data class MacroLabelCheck(
    val draft: MacroLabelDraft,
    /** The phone's decimal mark as it is now ([MacroNumbers.mark]). A [draft] with another has its numbers written anew. */
    val mark: String,
)

// The save.

@Serializable
data class MacroLabelSave(
    val action: String,
    val draft: MacroLabelDraft,
)

@Serializable
data class MacroLabelSaved(
    /** Saved, nothing for a food that's stored just so already, or not saved. */
    val receipt: MacroReceipt,
    /** The food, to open the amount on. Null when it wasn't saved. */
    val food: String?,
    /**
     * For one that wasn't: what's typed that isn't a number, as in a review. With none it's the store that didn't take it, or there's no name
     * or no calories.
     */
    val refused: List<String>,
)
