package dev.svindland.stadig.macro.shared

import kotlinx.serialization.Serializable

/** The big catalogs, what a barcode is, a scan and a label, as Swift sends them, for the tests: the goldens' own values. */
object ScanFixtures {
    /** What Swift answers as the big catalogs are opened. */
    fun catalogsOpened(
        foods: Boolean = false,
        foodsNextTime: Boolean = false,
        supplements: Boolean = false,
        changed: Boolean = true,
    ) = MacroCatalogsOpened(foods, foodsNextTime, supplements, changed)

    /** `macro-catalogs.json`. */
    val CATALOGS =
        MacroCatalogsContract(
            open = MacroCatalogsOpen("/data/packs/foods/off.db", "/data/packs/labels/supplements.db", region = "us"),
            opened = catalogsOpened(foods = true),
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

    /** A line of two words, held a little off level. */
    private val line =
        MacroReadLine(
            listOf(
                MacroReadWord("Calories", listOf(40.0, 80.0, 208.0, 82.0, 207.5, 122.0, 39.5, 120.0)),
                MacroReadWord("230", listOf(600.0, 90.0, 660.0, 91.0, 659.5, 131.0, 599.5, 130.0)),
            ),
        )

    /** A scan that has read nothing yet. */
    private val opened =
        MacroScanScreen(
            scan = TrackerFixtures.id(62),
            hint = MacroScanHint(MacroScanHints.POINT, emptyList()),
            name = null,
            newBarcode = null,
            missing = emptyList(),
            panelSeen = false,
            isReading = false,
            ready = false,
            canReview = false,
            sure = 0,
            serving = null,
            core = emptyList(),
            others = emptyList(),
            more = 0,
            supplementLines = emptyList(),
            linesAbove = 0,
            found = null,
        )

    /** `macro-scan.json`. */
    val SCANS =
        MacroScanContract(
            frame =
                MacroScanFrame(
                    scan = TrackerFixtures.id(60),
                    kind = MacroPackageKinds.FOOD,
                    paused = false,
                    width = 1080,
                    height = 1920,
                    lines = listOf(line),
                    codes = listOf(MacroReadCode("2000000008882", MacroSymbologies.EAN13)),
                ),
            food =
                opened.copy(
                    scan = TrackerFixtures.id(60),
                    hint =
                        MacroScanHint(
                            MacroScanHints.STILL_READING,
                            listOf(MacroLabelValues.CARBS, MacroLabelValues.PROTEIN),
                        ),
                    name = "Oat Crunch",
                    newBarcode = "2000000008882",
                    missing = listOf(MacroCatalogNames.FOODS),
                    panelSeen = true,
                    isReading = true,
                    canReview = true,
                    sure = 2,
                    serving = MacroReadServing("2/3 cup", MacroQuantity(55.0, "g")),
                    core =
                        listOf(
                            MacroReadValue(MacroLabelValues.KCAL, MacroQuantity(230.0, "kcal"), sure = true),
                            MacroReadValue(MacroLabelValues.FAT, MacroQuantity(0.25, "g"), sure = true),
                            MacroReadValue(MacroLabelValues.CARBS, MacroQuantity(37.0, "g"), sure = false),
                            MacroReadValue(MacroLabelValues.PROTEIN, amount = null, sure = false),
                        ),
                    others = listOf(MacroReadValue(MacroLabelValues.SODIUM, MacroQuantity(160.0, "mg"), sure = false)),
                    more = 3,
                ),
            bottle =
                opened.copy(
                    scan = TrackerFixtures.id(61),
                    hint = MacroScanHint(MacroScanHints.READY_FOR_MORE_LINES, emptyList()),
                    panelSeen = true,
                    isReading = true,
                    ready = true,
                    canReview = true,
                    sure = 7,
                    supplementLines =
                        listOf(MacroReadSupplementLine("Vitamin E", MacroQuantity(13.5, "mg"), sure = true)),
                    linesAbove = 6,
                ),
            found = opened.copy(found = BARCODES.food),
            end = MacroScanEnd(TrackerFixtures.id(60), mark = ","),
        )

    /** Read from a label, with something of every note. */
    private val draft =
        MacroLabelDraft(
            id = TrackerFixtures.id(63),
            reading =
                MacroLabelReading(
                    servingLabel = "2/3 cup",
                    servingGrams = 55.0,
                    servingMilliliters = 50.0,
                    amounts =
                        mapOf(
                            "carbs" to 37.0,
                            "fat" to 0.0,
                            "kcal" to 230.0,
                            "protein" to 3.0,
                            "sodium" to 160.0,
                            "vitaminD" to 2.5,
                        ),
                    estimatedCalories = true,
                    warnings = listOf("caloriesMismatch", "partOverTotal"),
                    missing = listOf("fat", "iron"),
                ),
            barcode = "2000000008882",
            typed = MacroFoodTyped("Oats", "Made Up Foods", "230", "3,5", "37", "a bit", mark = ","),
        )

    private val bottle =
        MacroSupplementEditor(
            draft =
                MacroSupplementDraft(
                    id = TrackerFixtures.id(64),
                    isNew = true,
                    name = "Fish Oil",
                    brand = "",
                    serving = "2",
                    unit = "softgel",
                    lines = listOf(MacroLineDraft(0, "Vitamin D3", "0,0025", "mg")),
                    nextLine = 1,
                    doses =
                        listOf(
                            MacroDoseDraft(
                                id = TrackerFixtures.id(65),
                                time = "morning",
                                count = 2.0,
                                days = MacroDoseDays("everyDay", emptyList(), null),
                            ),
                        ),
                    paused = false,
                    showsAll = false,
                    mark = ",",
                    origin =
                        MacroLabelOrigin("custom:${TrackerFixtures.id(64)}", "label", barcode = "02000000008882"),
                ),
            source = "label",
            canSave = true,
            units = listOf("softgel"),
            lineUnits = listOf("mg"),
            times = listOf(MacroChoice("morning", "Morning")),
            shownLines = 1,
            lineNotes = emptyList(),
            servingReads = true,
            doses =
                listOf(
                    MacroDoseRow(
                        id = TrackerFixtures.id(65),
                        time = "Morning",
                        serving = twice,
                        days = "Every day",
                        canLess = true,
                        canMore = true,
                    ),
                ),
            usesTrainingDays = false,
            kcal = null,
            counted = emptyList(),
        )

    private val nothing = MacroLabelOpened(turn = null, review = null, supplement = null)

    private val saved =
        MacroReceipt(
            kind = MacroReceipts.SAVED,
            name = null,
            foods = 0,
            of = null,
            unsaved = null,
            meals = null,
            kcal = 0,
            caffeine = null,
            toDay = null,
            toMillis = null,
            toNow = false,
            toDays = null,
            left = null,
            weight = null,
            tracker = null,
            fast = null,
            dayLeft = null,
            undo = null,
            canRetry = null,
            repeated = false,
            status = LogFixtures.STATUS,
        )

    /** `macro-label.json`. */
    val LABELS =
        MacroLabelContract(
            picture =
                MacroLabelPicture(
                    kind = MacroPackageKinds.SUPPLEMENT,
                    barcode = "2000000008882",
                    turns =
                        listOf(
                            MacroLabelTurn(turned = 0, width = 2000, height = 1500, lines = emptyList()),
                            MacroLabelTurn(turned = 90, width = 1500, height = 2000, lines = listOf(line)),
                        ),
                    mark = ",",
                ),
            turn = nothing.copy(turn = 90),
            food =
                nothing.copy(
                    review =
                        MacroLabelReview(
                            draft = draft,
                            per = MacroReadServing("2/3 cup", amount = null),
                            notes =
                                listOf(
                                    MacroLabelNote(MacroLabelNoteKinds.UNREAD, listOf(MacroLabelValues.FAT)),
                                    MacroLabelNote(MacroLabelNoteKinds.ESTIMATED, emptyList()),
                                    MacroLabelNote(MacroLabelNoteKinds.DONT_ADD_UP, emptyList()),
                                    MacroLabelNote(MacroLabelNoteKinds.PART_OVER_TOTAL, emptyList()),
                                    MacroLabelNote(MacroLabelNoteKinds.CHECK, emptyList()),
                                ),
                            refused = listOf(MacroFoodFields.FAT),
                            canSave = false,
                        ),
                ),
            bottle = nothing.copy(supplement = bottle),
            check = MacroLabelCheck(draft, mark = "."),
            save = MacroLabelSave(TrackerFixtures.id(66), draft),
            saved = MacroLabelSaved(saved, food = "custom:${TrackerFixtures.id(63)}", refused = emptyList()),
            refused =
                MacroLabelSaved(
                    receipt = saved.copy(kind = MacroReceipts.NOT_SAVED, name = "Oats", foods = 1, canRetry = false),
                    food = null,
                    refused = listOf(MacroFoodFields.FAT),
                ),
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

/** `macro-scan.json`: a picture, and what a scan answers of a food, of a bottle and with what it found. */
@Serializable
data class MacroScanContract(
    val frame: MacroScanFrame,
    val food: MacroScanScreen,
    val bottle: MacroScanScreen,
    val found: MacroScanScreen,
    val end: MacroScanEnd,
)

/** `macro-label.json`: a photo of a label, what's opened of it, and the food's save. */
@Serializable
data class MacroLabelContract(
    val picture: MacroLabelPicture,
    val turn: MacroLabelOpened,
    val food: MacroLabelOpened,
    val bottle: MacroLabelOpened,
    val check: MacroLabelCheck,
    val save: MacroLabelSave,
    val saved: MacroLabelSaved,
    val refused: MacroLabelSaved,
)
