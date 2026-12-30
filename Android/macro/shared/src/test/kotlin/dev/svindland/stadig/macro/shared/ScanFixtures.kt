package dev.svindland.stadig.macro.shared

import kotlinx.serialization.Serializable

/** The big catalogs and what a barcode is, as Swift sends them, for the tests: the goldens' own values. */
object ScanFixtures {
    /** `macro-catalogs.json`. */
    val CATALOGS =
        MacroCatalogsContract(
            open = MacroCatalogsOpen("/data/packs/foods/off.db", "/data/packs/labels/supplements.db", region = "us"),
            opened = MacroCatalogsOpened(foods = true, supplements = false, changed = true),
        )

    private val twice = MacroServing(2.0, "softgels")

    /** `macro-barcode.json`. */
    val BARCODES =
        MacroBarcodeContract(
            ask = MacroBarcodeAsk("2 000000 001111", MacroPackageKinds.FOOD),
            food =
                answer(MacroBarcodeMeanings.FOOD, "2000000001111")
                    .copy(food = MacroScannedFood("off:02000000001111", "Made Up Foods", loggedBefore = true)),
            supplement =
                answer(MacroBarcodeMeanings.SUPPLEMENT, "2000000004440").copy(
                    supplement =
                        MacroScannedSupplement(
                            stack = TrackerFixtures.id(1),
                            label = null,
                            name = "Fish oil",
                            brand = "Made Up Labs",
                            form = "softgel",
                            schedule = listOf(MacroSchedule(twice, listOf("morning", "evening"), days = "mon, thu")),
                            paused = false,
                            take = twice,
                        ),
                ),
            label =
                answer(MacroBarcodeMeanings.SUPPLEMENT, "2000000007779").copy(
                    supplement =
                        MacroScannedSupplement(
                            stack = null,
                            label = "dsld:4",
                            name = "Whey shake",
                            brand = null,
                            form = "powder",
                            schedule = emptyList(),
                            paused = false,
                            take = null,
                        ),
                ),
            unknown = answer(MacroBarcodeMeanings.UNKNOWN, "2000000008882"),
            notHereYet =
                answer(MacroBarcodeMeanings.NOT_HERE_YET, "2000000008882")
                    .copy(missing = listOf(MacroCatalogNames.FOODS, MacroCatalogNames.SUPPLEMENTS)),
            notABarcode = answer(MacroBarcodeMeanings.NOT_A_BARCODE, "2000000001112"),
        )

    private fun answer(
        meaning: String,
        digits: String,
    ) = MacroBarcodeAnswer(meaning, digits, food = null, supplement = null, missing = emptyList())
}

/** `macro-catalogs.json`: where they are and what came of it. */
@Serializable
data class MacroCatalogsContract(
    val open: MacroCatalogsOpen,
    val opened: MacroCatalogsOpened,
)

/** `macro-barcode.json`: a barcode typed, and an answer of each meaning. */
@Serializable
data class MacroBarcodeContract(
    val ask: MacroBarcodeAsk,
    val food: MacroBarcodeAnswer,
    val supplement: MacroBarcodeAnswer,
    val label: MacroBarcodeAnswer,
    val unknown: MacroBarcodeAnswer,
    val notHereYet: MacroBarcodeAnswer,
    val notABarcode: MacroBarcodeAnswer,
)
