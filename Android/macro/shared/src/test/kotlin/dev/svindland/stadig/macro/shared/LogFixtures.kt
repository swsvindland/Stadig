package dev.svindland.stadig.macro.shared

/**
 * The Log tab's day and its actions' answers as Swift sends them, for the tests: the goldens' own values (`macro-log-day.json`,
 * `macro-receipt.json` and those beside them).
 */
object LogFixtures {
    // First, since the days below are made with it.
    private val NONE = emptyList<Long>()

    /** Nothing tracked yet, for a receipt that says one thing of it. */
    val NO_NEWS =
        MacroTrackerNews(
            volume = null,
            doses = null,
            time = null,
            serving = null,
            from = null,
            goal = null,
            lasted = null,
        )

    /** A person who has set up, three writes in. */
    val STATUS = MacroAppStatus(onboarded = true, revision = 3, analysis = 2, today = "2026-12-14", supplements = false)

    val YESTERDAYS_REQUEST = MacroLogRequest(day = "2026-12-13", visit = 4)

    /** A food again, at one yesterday. */
    val AGAIN =
        MacroAgainRequest(
            action = "0B9A2C7E-5D1F-4E86-9C3A-7F20D4B1E6A5",
            day = "2026-12-13",
            visit = 4,
            kind = MacroAgain.FOOD,
            ids = listOf(id(1)),
            toMillis = 1_797_184_800_000,
        )

    val TWO_FOODS = MacroFoodsRequest(action = "3E8D5F10-2B7C-4A94-8E61-C5A90F7D3B28", ids = listOf(id(1), id(2)))

    /** No action's receipt has every field; this one does. */
    val EVERY_FIELD =
        MacroReceipt(
            kind = MacroReceipts.COPIED,
            name = "Greek yogurt",
            foods = 2,
            of = 3,
            unsaved = 1,
            meals = 1,
            kcal = 165,
            caffeine = 63,
            toDay = MacroRelativeDay("2026-12-15", MacroPlacedDays.TOMORROW),
            toMillis = 1_797_357_600_000,
            toNow = false,
            toDays = 2,
            left = listOf(id(2)),
            weight = MacroWeight(text = "81.4", unit = "kg"),
            tracker =
                MacroTrackerNews(
                    volume = MacroQuantity(8.0, "fl oz"),
                    doses = 2,
                    time = "morning",
                    serving = MacroServing(0.5, "tsp"),
                    from = MacroMoment(1_797_210_300_000, onToday = false),
                    goal = MacroGoal(16, days = null),
                    lasted = MacroDuration(days = null, hours = 14, minutes = 20),
                ),
            fast =
                MacroFastChange(
                    kind = MacroFastChanges.ENDED,
                    lasted = MacroDuration(days = null, hours = 14, minutes = null),
                ),
            dayLeft = -120,
            undo = 7,
            canRetry = false,
            repeated = true,
            status = STATUS,
        )

    /** One food deleted. */
    val DELETED =
        MacroReceipt(
            kind = MacroReceipts.DELETED,
            name = "Yogurt, Greek, plain, nonfat",
            foods = 1,
            of = null,
            unsaved = null,
            meals = null,
            kcal = 165,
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
            undo = 8,
            canRetry = null,
            repeated = false,
            status = STATUS,
        )

    /** A glass of water. */
    val WATER =
        DELETED.copy(
            kind = MacroReceipts.WATER,
            name = null,
            foods = 0,
            kcal = 0,
            tracker = NO_NEWS.copy(volume = MacroQuantity(250.0, "ml")),
            dayLeft = null,
            undo = 9,
        )

    /** Oatmeal, which ended a fast of fourteen hours. */
    val ENDED_A_FAST =
        DELETED.copy(
            kind = MacroReceipts.LOGGED,
            name = "Oatmeal",
            kcal = 320,
            fast =
                MacroFastChange(
                    kind = MacroFastChanges.ENDED,
                    lasted = MacroDuration(days = null, hours = 14, minutes = 20),
                ),
            dayLeft = null,
            undo = 10,
        )

    /** Monday at 09:00 under a coach's targets: breakfast eaten, dinner logged for later, and a chip of each kind. */
    val TODAY =
        MacroLogDay(
            day = "2026-12-14",
            named = MacroNamedDays.TODAY,
            today = "2026-12-14",
            past = false,
            revision = 4,
            analysis = 3,
            week = week(true, false, false, true, false, true, false),
            summary =
                MacroDaySummary(
                    kcal = 1225,
                    reading = MacroReadings.LEFT,
                    protein = 145,
                    proteinOver = false,
                    planned = 650,
                    fraction = 0.4166666666666667,
                ),
            catchUpAll = null,
            items =
                listOf(
                    open(1_797_224_400_000, NONE, hours(1_797_224_400_000, 7), NONE, NONE),
                    meal(
                        1_797_249_720_000,
                        MacroMealCard(
                            title = "Breakfast",
                            startMillis = 1_797_249_600_000,
                            kcal = 225,
                            protein = 9,
                            carbs = 18,
                            fat = 7,
                            later = false,
                            foods =
                                listOf(
                                    MacroFoodRow(
                                        id = id(1),
                                        name = "Greek yogurt, nonfat",
                                        fullName = "Yogurt, Greek, plain, nonfat",
                                        caption = "170 g",
                                        marker = "🥛",
                                        kcal = 165,
                                        estimate = false,
                                        later = false,
                                        leadMacro = MacroKinds.CARBS,
                                        leadGrams = 13,
                                        timeMillis = 1_797_249_600_000,
                                    ),
                                    MacroFoodRow(
                                        id = id(2),
                                        name = "Blueberries",
                                        fullName = "Blueberries, raw",
                                        caption = "100 g",
                                        marker = "🫐",
                                        kcal = 60,
                                        estimate = false,
                                        later = false,
                                        leadMacro = MacroKinds.CARBS,
                                        leadGrams = 5,
                                        timeMillis = 1_797_249_660_000,
                                    ),
                                ),
                            save = MacroMealSave(MacroMealStates.NEW, null, null, "Yogurt and blueberries"),
                            // The day's first has none before it. This one does, so that the file names it.
                            gap =
                                MacroGap(
                                    lasted = MacroDuration(days = null, hours = 3, minutes = 20),
                                    band = MacroGapBands.SPACED,
                                    label = "3–5 h",
                                ),
                        ),
                    ),
                    open(1_797_253_200_000, hours(1_797_253_200_000, 1), NONE, hours(1_797_253_200_000, 1), NONE),
                    now(
                        1_797_256_800_000,
                        MacroNowChip(
                            id = "same-1797083400.0",
                            kind = MacroNowChips.SAME_AS,
                            name = "Oatmeal and milk",
                            detail = "Oatmeal, Milk, whole",
                            foods = 2,
                            sameAs = MacroRelativeDay("2026-12-12", MacroRelativeDays.DATE),
                            kcal = 440,
                        ),
                        MacroNowChip(
                            id = id(20),
                            kind = MacroNowChips.MEAL,
                            name = "Breakfast wrap",
                            detail = "Tortillas, ready-to-bake or -fry, flour, Egg, whole, cooked, scrambled",
                            foods = 2,
                            sameAs = null,
                            kcal = 360,
                        ),
                        MacroNowChip(
                            id = "test:Milk, whole",
                            kind = MacroNowChips.FOOD,
                            name = "Milk",
                            detail = "Milk, whole",
                            foods = 1,
                            sameAs = null,
                            kcal = 120,
                        ),
                        MacroNowChip(
                            id = "test:Oatmeal",
                            kind = MacroNowChips.FOOD,
                            name = "Oatmeal",
                            detail = "Oatmeal",
                            foods = 1,
                            sameAs = null,
                            kcal = 320,
                        ),
                        MacroNowChip(
                            id = "test:Tortillas, ready-to-bake or -fry, flour",
                            kind = MacroNowChips.FOOD,
                            name = "Tortillas",
                            detail = "Tortillas, ready-to-bake or -fry, flour",
                            foods = 1,
                            sameAs = null,
                            kcal = 220,
                        ),
                        MacroNowChip(
                            id = "test:Egg, whole, cooked, scrambled",
                            kind = MacroNowChips.FOOD,
                            name = "Egg",
                            detail = "Egg, whole, cooked, scrambled",
                            foods = 1,
                            sameAs = null,
                            kcal = 140,
                        ),
                        MacroNowChip(
                            id = "test:Blueberries, raw",
                            kind = MacroNowChips.FOOD,
                            name = "Blueberries",
                            detail = "Blueberries, raw",
                            foods = 1,
                            sameAs = null,
                            kcal = 60,
                        ),
                        MacroNowChip(
                            id = "test:Yogurt, Greek, plain, nonfat",
                            kind = MacroNowChips.FOOD,
                            name = "Yogurt",
                            detail = "Yogurt, Greek, plain, nonfat",
                            foods = 1,
                            sameAs = null,
                            kcal = 165,
                        ),
                    ),
                    open(1_797_260_400_000, hours(1_797_260_400_000, 3), NONE, hours(1_797_260_400_000, 9), NONE),
                    meal(
                        1_797_292_860_000,
                        MacroMealCard(
                            title = "Dinner",
                            startMillis = 1_797_292_800_000,
                            kcal = 650,
                            protein = 26,
                            carbs = 52,
                            fat = 20,
                            later = true,
                            foods =
                                listOf(
                                    MacroFoodRow(
                                        id = id(3),
                                        name = "Salmon and rice",
                                        fullName = "Salmon and rice",
                                        caption = "1 serving",
                                        marker = "🐟",
                                        kcal = 650,
                                        estimate = true,
                                        later = true,
                                        leadMacro = MacroKinds.CARBS,
                                        leadGrams = 52,
                                        timeMillis = 1_797_292_800_000,
                                    ),
                                ),
                            save = MacroMealSave(MacroMealStates.ALONE, null, null, "Salmon and rice"),
                            gap = null,
                        ),
                    ),
                    open(
                        1_797_296_400_000,
                        offered = hours(1_797_296_400_000, 1),
                        earlier = NONE,
                        shown = hours(1_797_296_400_000, 1),
                        later = hours(1_797_300_000_000, 3),
                    ),
                ),
            opening = "now-1797256800.0",
            dayState = null,
        )

    /** The Sunday before, with its usual breakfast and lunch still to catch up, for a person who has carbs and fat hidden. */
    val YESTERDAY =
        MacroLogDay(
            day = "2026-12-13",
            named = MacroNamedDays.WEEKDAY,
            today = "2026-12-14",
            past = true,
            revision = 4,
            analysis = 2,
            week = week(true, true, true, true, true, false, false),
            summary =
                MacroDaySummary(
                    kcal = 95,
                    reading = MacroReadings.EATEN,
                    protein = 146,
                    proteinOver = false,
                    planned = null,
                    fraction = null,
                ),
            catchUpAll = MacroCatchUpAll(ids = listOf("1", "2"), meals = 2, kcal = 720),
            items =
                listOf(
                    open(
                        1_797_138_000_000,
                        offered = hours(1_797_163_200_000, 1),
                        earlier = hours(1_797_138_000_000, 7),
                        shown = hours(1_797_163_200_000, 1),
                        later = NONE,
                    ),
                    held(
                        1_797_166_800_000,
                        MacroUsualMeal(
                            id = "1",
                            title = "Breakfast",
                            timeMillis = 1_797_166_800_000,
                            sameAs = MacroRelativeDay("2026-12-12", MacroRelativeDays.DATE),
                            kcal = 320,
                            name = "Oatmeal",
                            fullName = "Oatmeal",
                            foods = listOf("🥣"),
                        ),
                    ),
                    open(1_797_170_400_000, hours(1_797_170_400_000, 3), NONE, hours(1_797_170_400_000, 3), NONE),
                    held(
                        1_797_181_200_000,
                        MacroUsualMeal(
                            id = "2",
                            title = "Lunch",
                            timeMillis = 1_797_183_000_000,
                            sameAs = MacroRelativeDay("2026-12-12", MacroRelativeDays.DATE),
                            kcal = 400,
                            name = "Soup and bread",
                            fullName = "Soup and bread",
                            foods = listOf("🍲", "🍞"),
                        ),
                    ),
                    open(1_797_184_800_000, hours(1_797_184_800_000, 2), NONE, hours(1_797_184_800_000, 2), NONE),
                    meal(
                        1_797_192_660_000,
                        MacroMealCard(
                            title = "Snack",
                            startMillis = 1_797_192_600_000,
                            kcal = 95,
                            protein = 4,
                            carbs = null,
                            fat = null,
                            later = false,
                            foods =
                                listOf(
                                    MacroFoodRow(
                                        id = id(1),
                                        name = "Apples",
                                        fullName = "Apples, raw",
                                        caption = "1 apple",
                                        marker = "🍎",
                                        kcal = 95,
                                        estimate = false,
                                        later = false,
                                        leadMacro = MacroKinds.CARBS,
                                        leadGrams = 8,
                                        timeMillis = 1_797_192_600_000,
                                    ),
                                ),
                            save = MacroMealSave(MacroMealStates.ALONE, null, null, "Apples"),
                            gap = null,
                        ),
                    ),
                    open(
                        1_797_195_600_000,
                        offered = hours(1_797_195_600_000, 3),
                        earlier = NONE,
                        shown = hours(1_797_195_600_000, 5),
                        later = hours(1_797_213_600_000, 3),
                    ),
                ),
            opening = "meal-00000000-0000-0000-0000-000000000001",
            dayState = WeightFixtures.dayState(day = "2026-12-13", chosen = null),
        )

    private fun id(number: Int) = "00000000-0000-0000-0000-%012X".format(number)

    /** The strip from Wednesday to Tuesday, and which of its days have food in them. */
    private fun week(vararg logged: Boolean) =
        logged.mapIndexed { at, has -> MacroStripDay(day = "2026-12-%02d".format(9 + at), logged = has) }

    private const val HOUR = 3_600_000L

    /** [count] hours in a row. */
    private fun hours(
        first: Long,
        count: Int,
    ) = List(count) { first + it * HOUR }

    private fun item(
        kind: String,
        timeMillis: Long,
        id: String = "$kind-${timeMillis / 1000}.0",
        meal: MacroMealCard? = null,
        usual: List<MacroUsualMeal> = emptyList(),
        chips: List<MacroNowChip> = emptyList(),
        hours: MacroHours? = null,
    ) = MacroDayItem(id, kind, timeMillis, meal, usual, chips, hours)

    private fun open(
        timeMillis: Long,
        offered: List<Long>,
        earlier: List<Long>,
        shown: List<Long>,
        later: List<Long>,
    ) = item(
        MacroDayItems.HOURS,
        timeMillis,
        hours = MacroHours(offered, offered.size < earlier.size + shown.size + later.size, earlier, shown, later),
    )

    private fun held(
        timeMillis: Long,
        vararg usual: MacroUsualMeal,
    ) = item(MacroDayItems.HELD, timeMillis, usual = usual.toList())

    private fun now(
        timeMillis: Long,
        vararg chips: MacroNowChip,
    ) = item(MacroDayItems.NOW, timeMillis, chips = chips.toList())

    private fun meal(
        timeMillis: Long,
        card: MacroMealCard,
    ) = item(MacroDayItems.MEAL, timeMillis, id = "meal-${card.foods[0].id}", meal = card)
}
