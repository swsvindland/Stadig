package dev.svindland.stadig.macro.shared

import kotlinx.serialization.Serializable

// What a barcode turns out to be, and what a scan has read of a package, as Swift sends them. The mirror of MacroCore's
// `ScanContract.swift`; MacroContractTest holds the two to one set of files.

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

// A scan.

/** What a recogniser reads in one of the camera's pictures. The picture itself stays where it was taken. */
@Serializable
data class MacroScanFrame(
    /**
     * A UUID, made as the scanner opens. Swift holds one scan, the latest: a frame of another starts anew. The page makes a new one each time
     * the scanner comes back to the front after a review, and never keeps it in saved state: a scan that has ended takes nothing more, and
     * its review is the first package's again.
     */
    val scan: String,
    /** One of [MacroPackageKinds], the same from a scan's start to its end. */
    val kind: String,
    /** Whether a photo is being framed meanwhile. Nothing that's seen then counts, or is looked up. */
    val paused: Boolean,
    /** The size of the picture in pixels, the right way up. */
    val width: Int,
    val height: Int,
    val lines: List<MacroReadLine>,
    val codes: List<MacroReadCode>,
)

/** A line of text as the recogniser has it, which can run over two columns. */
@Serializable
data class MacroReadLine(
    val words: List<MacroReadWord>,
)

@Serializable
data class MacroReadWord(
    val text: String,
    /** The x and the y of its four corners, in pixels, clockwise from the text's own top left. A word without them is left out. */
    val corners: List<Double>,
)

/** A barcode in the picture. */
@Serializable
data class MacroReadCode(
    val value: String,
    /** One of [MacroSymbologies]. */
    val symbology: String,
)

/** What kind of barcode the scanner says it is: an 8-digit one can be two products', by which it is. */
object MacroSymbologies {
    const val EAN8 = "ean8"
    const val EAN13 = "ean13"
    const val UPC_A = "upcA"
    const val UPC_E = "upcE"
    const val ITF14 = "itf14"
    const val OTHER = "other"
}

/** What the scan has read so far, and the one thing to do next. */
@Serializable
data class MacroScanScreen(
    val scan: String,
    val hint: MacroScanHint,
    /** What the package's front calls it, or null. */
    val name: String?,
    /** A barcode that was seen and that nothing here knows. It's kept with what's made of the label. */
    val newBarcode: String?,
    /**
     * For a [newBarcode] that may not be new: those of [MacroCatalogNames] that could have known it and aren't here, or couldn't be read.
     */
    val missing: List<String>,
    /** Whether the panel has been in view. */
    val panelSeen: Boolean,
    /** Whether there's a card to show, of the panel or for the new barcode. */
    val isReading: Boolean,
    /** Whether enough is sure for a food, or a supplement. */
    val ready: Boolean,
    /** Whether there's something to review. */
    val canReview: Boolean,
    /** How many values are sure. One more is one to feel. */
    val sure: Int,
    val serving: MacroReadServing?,
    /** Calories, fat, carbs and protein, in the panel's order. Empty for a supplement. */
    val core: List<MacroReadValue>,
    /** Saturated fat, sodium, fiber and sugar, those that have been read. */
    val others: List<MacroReadValue>,
    /** How many more nutrients have been read. */
    val more: Int,
    /** A supplement's last lines, in the label's order, and how many there are above them. */
    val supplementLines: List<MacroReadSupplementLine>,
    val linesAbove: Int,
    /** What the scan has ended with: a food or a supplement whose barcode was seen. */
    val found: MacroBarcodeAnswer?,
)

/** The one thing to do next. */
@Serializable
data class MacroScanHint(
    /** One of [MacroScanHints]. */
    val kind: String,
    /** For [MacroScanHints.STILL_READING] and [MacroScanHints.READY_EXCEPT]: which of [MacroLabelValues]. */
    val values: List<String>,
)

object MacroScanHints {
    /** Nothing read yet: point at the barcode or the panel. */
    const val POINT = "point"

    /** A while without a panel: get closer. */
    const val CLOSER = "closer"

    /** The barcode isn't known: now the panel. */
    const val NEW_BARCODE = "newBarcode"

    /** Of calories, fat, carbs and protein, these are still to be read. */
    const val STILL_READING = "stillReading"

    /** A Supplement Facts panel, line by line. */
    const val DOWN_THE_PANEL = "downThePanel"

    /** All of it's there. */
    const val READY = "ready"

    /** Enough to review, with these still to be had. */
    const val READY_EXCEPT = "readyExcept"

    /** Enough of a Supplement Facts panel, which may have more lines. */
    const val READY_FOR_MORE_LINES = "readyForMoreLines"
}

/** The lines of Nutrition Facts that are shown while it's read. The first four are there from the start. */
object MacroLabelValues {
    const val KCAL = "kcal"
    const val FAT = "fat"
    const val CARBS = "carbs"
    const val PROTEIN = "protein"
    const val SATURATED_FAT = "saturatedFat"
    const val SODIUM = "sodium"
    const val FIBER = "fiber"
    const val SUGAR = "sugar"
}

/** A serving as it's printed: "2/3 cup", 55 g, or the one of them that was read. */
@Serializable
data class MacroReadServing(
    val label: String?,
    val amount: MacroQuantity?,
)

/** A line of Nutrition Facts. */
@Serializable
data class MacroReadValue(
    /** One of [MacroLabelValues]. */
    val key: String,
    /** Null until it has been read. */
    val amount: MacroQuantity?,
    /** Whether two pictures agreed on it, and most of those that have it. */
    val sure: Boolean,
)

/** A line of Supplement Facts. */
@Serializable
data class MacroReadSupplementLine(
    val name: String,
    val amount: MacroQuantity,
    val sure: Boolean,
)

/** Review: the scan ends, with what it has read. */
@Serializable
data class MacroScanEnd(
    val scan: String,
    /** The phone's decimal mark ([MacroNumbers.mark]), which the fields open with. */
    val mark: String,
)
