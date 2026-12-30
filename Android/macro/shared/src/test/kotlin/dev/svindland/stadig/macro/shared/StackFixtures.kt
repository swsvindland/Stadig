package dev.svindland.stadig.macro.shared

import kotlinx.serialization.Serializable

/** The stack, its editor, the cut-back and Settings' Tracking, as Swift sends and reads them, for the tests: the goldens' own values. */
object StackFixtures {
    /** Two that are taken, and a paused one (`macro-supplements.json`). */
    val THREE =
        MacroSupplementsScreen(
            today = "2026-12-14",
            revision = 3,
            analysis = 2,
            isOn = true,
            count = 3,
            pausedCount = 1,
            active =
                listOf(
                    MacroStackItem(
                        id = TrackerFixtures.id(1),
                        name = "Fish oil",
                        brand = null,
                        form = "softgel",
                        schedule =
                            listOf(
                                MacroSchedule(
                                    serving = MacroServing(2.0, "softgels"),
                                    times = listOf("morning", "evening"),
                                    days = null,
                                ),
                            ),
                        paused = false,
                    ),
                    MacroStackItem(
                        id = TrackerFixtures.id(2),
                        name = "Pre-workout",
                        brand = "Own",
                        form = "powder",
                        schedule =
                            listOf(
                                MacroSchedule(
                                    serving = MacroServing(1.5, "scoops"),
                                    times = listOf("afternoon"),
                                    days = "training days",
                                ),
                                MacroSchedule(MacroServing(0.5, "scoops"), listOf("morning"), "sat, sun"),
                            ),
                        paused = false,
                    ),
                ),
            paused =
                listOf(
                    MacroStackItem(
                        id = TrackerFixtures.id(3),
                        name = "Zinc",
                        brand = null,
                        form = "tablet",
                        schedule =
                            listOf(
                                MacroSchedule(MacroServing(1.0, "tablet"), listOf("midday"), days = null),
                            ),
                        paused = true,
                    ),
                ),
        )

    /** One read from its label, with a line of each kind, and one of them not a number. */
    val DRAFT =
        MacroSupplementDraft(
            id = TrackerFixtures.id(40),
            isNew = false,
            name = "Night mix",
            brand = "Own",
            serving = "2.5",
            unit = "wafer",
            lines =
                listOf(
                    MacroLineDraft(0, "Calories", "15", "kcal"),
                    MacroLineDraft(1, "Magnesium", "50", "mg"),
                    MacroLineDraft(2, "Vitamin D3", "1,000", "IU"),
                    MacroLineDraft(3, "EPA", "216", "mg"),
                    MacroLineDraft(4, "Sugar", "2", "g"),
                    MacroLineDraft(5, "Melatonin", "3", "mg"),
                    MacroLineDraft(7, "Zinc", "11 mg", "mg"),
                ),
            nextLine = 8,
            doses =
                listOf(
                    MacroDoseDraft(
                        id = TrackerFixtures.id(41),
                        time = "morning",
                        count = 1.0,
                        days = MacroDoseDays("everyDay", emptyList(), null),
                    ),
                    MacroDoseDraft(
                        id = TrackerFixtures.id(42),
                        time = "midday",
                        count = 2.0,
                        days = MacroDoseDays("weekdays", listOf(1, 4), null),
                    ),
                    MacroDoseDraft(
                        id = TrackerFixtures.id(43),
                        time = "evening",
                        count = 50.0,
                        days = MacroDoseDays("everyOtherDay", emptyList(), "2026-12-14"),
                    ),
                    MacroDoseDraft(
                        id = TrackerFixtures.id(44),
                        time = "bedtime",
                        count = 1.0,
                        days = MacroDoseDays("trainingDays", emptyList(), null),
                    ),
                ),
            paused = true,
            showsAll = false,
            mark = ".",
            origin = null,
        )

    /** What's said of it (`macro-supplement-editor.json`). */
    val EDITOR =
        MacroSupplementEditorScreen(
            editor =
                MacroSupplementEditor(
                    draft = DRAFT,
                    source = "label",
                    canSave = false,
                    units =
                        listOf(
                            "capsule",
                            "softgel",
                            "tablet",
                            "caplet",
                            "gummy",
                            "chewable",
                            "lozenge",
                            "scoop",
                            "packet",
                            "tsp",
                            "tbsp",
                            "g",
                            "ml",
                            "drop",
                            "spray",
                            "serving",
                            "wafer",
                        ),
                    lineUnits =
                        listOf(
                            "mg",
                            "mcg",
                            "g",
                            "IU",
                            "mcg DFE",
                            "mcg RAE",
                            "kcal",
                            "CFU",
                            "billion CFU",
                            "ml",
                        ),
                    times =
                        listOf(
                            MacroChoice("morning", "Morning"),
                            MacroChoice("midday", "Midday"),
                            MacroChoice("afternoon", "Afternoon"),
                            MacroChoice("evening", "Evening"),
                            MacroChoice("bedtime", "Bedtime"),
                        ),
                    shownLines = 7,
                    lineNotes =
                        listOf(
                            MacroLineNote(id = 1, kind = "counts", nutrient = "magnesium", amount = null),
                            MacroLineNote(
                                id = 2,
                                kind = "converts",
                                nutrient = null,
                                amount = MacroNutrientAmount(MacroQuantity(25.0, "µg"), "vitamin D"),
                            ),
                            MacroLineNote(id = 3, kind = "omega3", nutrient = null, amount = null),
                            MacroLineNote(id = 4, kind = "macros", nutrient = null, amount = null),
                            MacroLineNote(id = 5, kind = "untracked", nutrient = null, amount = null),
                            MacroLineNote(id = 7, kind = "unread", nutrient = null, amount = null),
                        ),
                    servingReads = true,
                    doses =
                        listOf(
                            MacroDoseRow(
                                id = TrackerFixtures.id(41),
                                time = "Morning",
                                serving = MacroServing(1.0, "wafer"),
                                days = "Every day",
                                canLess = false,
                                canMore = true,
                            ),
                            MacroDoseRow(
                                id = TrackerFixtures.id(42),
                                time = "Midday",
                                serving = MacroServing(2.0, "wafers"),
                                days = "Mon, Thu",
                                canLess = true,
                                canMore = true,
                            ),
                            MacroDoseRow(
                                id = TrackerFixtures.id(43),
                                time = "Evening",
                                serving = MacroServing(50.0, "wafers"),
                                days = "Every other day",
                                canLess = true,
                                canMore = false,
                            ),
                            MacroDoseRow(
                                id = TrackerFixtures.id(44),
                                time = "Bedtime",
                                serving = MacroServing(1.0, "wafer"),
                                days = "Training days",
                                canLess = false,
                                canMore = true,
                            ),
                        ),
                    usesTrainingDays = true,
                    kcal = 15,
                    counted =
                        listOf(
                            MacroNutrientAmount(MacroQuantity(50.0, "mg"), "magnesium"),
                            MacroNutrientAmount(MacroQuantity(25.0, "µg"), "vitamin D"),
                            MacroNutrientAmount(MacroQuantity(0.22, "g"), "omega-3"),
                        ),
                ),
        )

    private val BLANK = MacroSupplementEditorRequest(id = null, start = null, draft = null, edit = null, mark = ".")

    /** A search for a bottle, and what it finds or doesn't (`macro-supplement-labels.json`). */
    val LABELS =
        MacroSupplementLabelContract(
            search = MacroSupplementSearch("energy"),
            found =
                MacroSupplementMatches(
                    isHere = true,
                    noMatches = false,
                    matches =
                        listOf(
                            MacroSupplementMatch(
                                stack = TrackerFixtures.id(1),
                                label = null,
                                name = "Energy bites",
                                brand = null,
                                serving = MacroServing(1.0, "capsule"),
                                highlights =
                                    listOf(
                                        MacroNutrientAmount(MacroQuantity(100.0, "mg"), "caffeine"),
                                        MacroNutrientAmount(MacroQuantity(1.1, "g"), "omega-3"),
                                    ),
                            ),
                            MacroSupplementMatch(
                                stack = null,
                                label = "dsld:12345",
                                name = "Energy shot",
                                brand = "Made Up Labs",
                                serving = MacroServing(2.0, "capsules"),
                                highlights = emptyList(),
                            ),
                        ),
                ),
            none = MacroSupplementMatches(isHere = true, noMatches = true, matches = emptyList()),
            notHere = MacroSupplementMatches(isHere = false, noMatches = false, matches = emptyList()),
        )

    /** What the stack's pages ask for (`macro-supplement-requests.json`). */
    val REQUESTS =
        MacroSupplementRequests(
            open = BLANK.copy(id = TrackerFixtures.id(1), mark = ","),
            add = BLANK,
            label = BLANK.copy(start = MacroSupplementStart(label = "dsld:12345", barcode = null, name = null)),
            typed = BLANK.copy(start = MacroSupplementStart(label = null, "2000000008882", "Fish oil")),
            more =
                BLANK.copy(
                    draft = DRAFT,
                    edit = MacroSupplementEdit(kind = "more", id = TrackerFixtures.id(42)),
                ),
            save =
                MacroSupplementSave(
                    action = TrackerFixtures.ACTION,
                    draft = DRAFT,
                ),
            pause = MacroSupplementPause(action = TrackerFixtures.ACTION, id = TrackerFixtures.id(2), paused = true),
            remove = MacroSupplementRemove(action = TrackerFixtures.ACTION, id = TrackerFixtures.id(3)),
        )

    /** A cut-back to start, from the week's average (`macro-caffeine.json`). */
    val CUT_BACK_TO_START =
        MacroCaffeineScreen(
            today = "2026-12-14",
            revision = 3,
            analysis = 2,
            running = null,
            from = MacroStepped(300, 290, 310),
            goal = MacroStepped(150, 125, 175),
            average = 304,
            canStart = true,
            weeks =
                listOf(
                    MacroCutBackWeek(day = "2026-12-14", isThis = true, limit = 240),
                    MacroCutBackWeek(day = "2026-12-21", isThis = false, limit = 180),
                    MacroCutBackWeek(day = "2026-12-28", isThis = false, limit = 150),
                ),
            bedtimeMinutes = 1_350,
        )

    /** One that runs (`macro-caffeine-running.json`). */
    val CUT_BACK_RUNS =
        MacroCaffeineScreen(
            today = "2026-12-14",
            revision = 3,
            analysis = 2,
            running = MacroCutBack(start = "2026-12-06", thisWeek = 240, goal = 200, reaches = "2026-12-20"),
            from = null,
            goal = null,
            average = null,
            canStart = false,
            weeks = emptyList(),
            bedtimeMinutes = 30,
        )

    /** All of it on, with a fast that runs (`macro-tracking.json`). */
    val TRACKED =
        MacroTracking(
            today = "2026-12-14",
            revision = 3,
            analysis = 2,
            supplements = true,
            stackCount = 3,
            allPaused = false,
            drinks = true,
            water = MacroWaterTarget(volume = MacroQuantity(3.0, "L"), less = 2_750.0, more = 3_250.0),
            caffeineLimit = MacroStepped(400, 375, 425),
            mealTiming = true,
            fasting = true,
        )

    /** None of it (`macro-tracking-off.json`). */
    val UNTRACKED =
        MacroTracking(
            today = "2026-12-14",
            revision = 1,
            analysis = 1,
            supplements = false,
            stackCount = 0,
            allPaused = false,
            drinks = false,
            water = null,
            caffeineLimit = null,
            mealTiming = false,
            fasting = false,
        )

    /** What the cut-back's sheet and Settings' Tracking ask for (`macro-tracking-requests.json`). */
    val CHANGES =
        MacroTrackingRequests(
            sheet = MacroCaffeineRequest(from = 300, goal = 150),
            off =
                MacroTrackingChange(
                    action = TrackerFixtures.ACTION,
                    kind = "mealTiming",
                    on = false,
                    value = null,
                    goal = null,
                ),
            water =
                MacroTrackingChange(
                    action = TrackerFixtures.ACTION,
                    kind = "water",
                    on = null,
                    value = 3_250.0,
                    goal = null,
                ),
            cutBack =
                MacroTrackingChange(
                    action = TrackerFixtures.ACTION,
                    kind = "cutBack",
                    on = null,
                    value = 300.0,
                    goal = 150.0,
                ),
            stop =
                MacroTrackingChange(
                    action = TrackerFixtures.ACTION,
                    kind = "stopCutBack",
                    on = null,
                    value = null,
                    goal = null,
                ),
        )
}

/** `macro-supplement-requests.json`. */
@Serializable
data class MacroSupplementRequests(
    val open: MacroSupplementEditorRequest,
    val add: MacroSupplementEditorRequest,
    val label: MacroSupplementEditorRequest,
    val typed: MacroSupplementEditorRequest,
    val more: MacroSupplementEditorRequest,
    val save: MacroSupplementSave,
    val pause: MacroSupplementPause,
    val remove: MacroSupplementRemove,
)

/** `macro-supplement-labels.json`. */
@Serializable
data class MacroSupplementLabelContract(
    val search: MacroSupplementSearch,
    val found: MacroSupplementMatches,
    val none: MacroSupplementMatches,
    val notHere: MacroSupplementMatches,
)

/** `macro-tracking-requests.json`. */
@Serializable
data class MacroTrackingRequests(
    val sheet: MacroCaffeineRequest,
    val off: MacroTrackingChange,
    val water: MacroTrackingChange,
    val cutBack: MacroTrackingChange,
    val stop: MacroTrackingChange,
)
