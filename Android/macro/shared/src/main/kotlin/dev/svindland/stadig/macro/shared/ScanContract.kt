package dev.svindland.stadig.macro.shared

import kotlinx.serialization.Serializable

// What a barcode turns out to be, as Swift sends it. The mirror of MacroCore's `ScanContract.swift`; MacroContractTest holds the two to one
// set of files.

/** A barcode somebody typed. */
@Serializable
data class MacroBarcodeAsk(
    /** As it was typed: spaces, dashes and any script's digits are Swift's to read. */
    val typed: String,
    /** What's being logged or added, one of [MacroPackageKinds]. */
    val kind: String,
)

/** What's scanned for: a food can turn out to be a supplement, and a supplement is one or nothing. */
object MacroPackageKinds {
    const val FOOD = "food"
    const val SUPPLEMENT = "supplement"
}

@Serializable
data class MacroBarcodeAnswer(
    /** One of [MacroBarcodeMeanings]. */
    val meaning: String,
    /** The code as it's shown, and as a food made from the label keeps it. */
    val digits: String,
    /** For [MacroBarcodeMeanings.FOOD]. */
    val food: MacroScannedFood?,
    /** For [MacroBarcodeMeanings.SUPPLEMENT]. */
    val supplement: MacroScannedSupplement?,
    /** For [MacroBarcodeMeanings.NOT_HERE_YET]: those of [MacroCatalogNames] that could have known it. */
    val missing: List<String>,
)

object MacroBarcodeMeanings {
    const val FOOD = "food"
    const val SUPPLEMENT = "supplement"

    /** Everything that could know the code was asked, and nothing does. */
    const val UNKNOWN = "unknown"

    /** Nothing that's here knows it, and one that isn't, or that couldn't be read just now, may. */
    const val NOT_HERE_YET = "notHereYet"

    /** No product has such a number: there are too many digits or too few, or the last one doesn't fit the others. */
    const val NOT_A_BARCODE = "notABarcode"
}

/** A food that was found. Its name, its numbers and its usual amount are the amount's ([MacroAmountRequest.food]), which the card asks for. */
@Serializable
data class MacroScannedFood(
    val id: String,
    /** Null when there's none, or the name says the same. */
    val brand: String?,
    /** Whether it's one of the person's foods. */
    val loggedBefore: Boolean,
)

/** A supplement that was found: one of the person's, or a label that isn't in their stack yet. */
@Serializable
data class MacroScannedSupplement(
    /** Its id in the stack. Null for a label. */
    val stack: String?,
    /** The label's id, "dsld:12345". Null for one of the person's. */
    val label: String?,
    val name: String,
    val brand: String?,
    /** Its form, for its picture, as [MacroStackItem.form]. */
    val form: String,
    /** When it's taken, as the stack has it, of a paused one too. Empty for a label. */
    val schedule: List<MacroSchedule>,
    /** Whether it's paused, which is said in place of when it's taken. */
    val paused: Boolean,
    /** What "Take … now" takes ([MacroExtraRequest]). Null for a label, which is added to the stack first, and while it's paused. */
    val take: MacroServing?,
)
