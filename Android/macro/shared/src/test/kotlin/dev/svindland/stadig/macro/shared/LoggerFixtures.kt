package dev.svindland.stadig.macro.shared

/**
 * The logger as Kotlin asks for it and as Swift answers, for the tests: the goldens' own values (`macro-logger.json` and those beside
 * it).
 */
object LoggerFixtures {
    /** Monday, December 14, 2026 at 09:00 in New York, and the hours around it. */
    private const val NOW = 1_797_256_800_000L
    private const val HOUR = 3_600_000L
    private const val DAY = 24 * HOUR

    private val TODAY = MacroRelativeDay("2026-12-14", MacroRelativeDays.TODAY)
    private val YESTERDAY = MacroRelativeDay("2026-12-13", MacroRelativeDays.YESTERDAY)

    /** Typed for one yesterday. */
    val PICKED =
        MacroLoggerRequest(
            text = "greek yog 200",
            day = "2026-12-13",
            pickedMillis = NOW + 4 * HOUR - DAY,
            search = true,
        )

    /** No tap is Return's and a row's; this one is. */
    val ADD =
        MacroLoggerAdd(
            action = "9D4B7E20-1A6C-4C58-B7F3-60E2A8D5C914",
            text = "greek yog 200",
            row = "B81F6C3E-7D05-4E92-A1C4-2F9E50D7836B/3",
            day = "2026-12-13",
            pickedMillis = NOW + 4 * HOUR - DAY,
        )

    /** No time is one on the clock and a while ago; this one is. */
    val TIME = MacroPickedTime(day = "2026-12-13", hour = 12, minute = 30, ago = 60)

    val AN_HOUR_AGO =
        MacroLoggerTime(MacroLoggerTimes.AGO, minutes = 60, millis = NOW - HOUR, day = TODAY, away = false)

    private fun row(
        place: Int,
        key: String,
        kind: String,
        name: String,
        kcal: Int,
    ) = MacroLoggerRow(
        id = "B81F6C3E-7D05-4E92-A1C4-2F9E50D7836B/$place",
        key = key,
        kind = kind,
        name = name,
        rest = null,
        fullName = name,
        brand = null,
        amount = null,
        kcal = kcal,
        protein = null,
        foods = null,
        timeMillis = null,
        marker = null,
        food = null,
        meal = null,
        best = false,
        starred = false,
    )

    /** No row has every field; this one has. */
    val YOGURT =
        row(0, "food.usda:170903", MacroLoggerRows.FOOD, "Greek yogurt, lowfat", 146).copy(
            rest = "plain",
            fullName = "Yogurt, Greek, plain, lowfat",
            brand = "Corner Dairy",
            amount = "1 container · 200 g",
            protein = 20,
            foods = 1,
            timeMillis = NOW - HOUR - 2 * DAY,
            marker = "🥣",
            food = "usda:170903",
            meal = "00000000-0000-0000-0000-000000000014",
            best = true,
            starred = true,
        )

    /** No answer has a row of each kind and all there is beside them; this one does. */
    val TYPED =
        MacroLoggerScreen(
            text = "greek 90 kcal",
            searching = true,
            day = TODAY,
            time =
                MacroLoggerTime(
                    MacroLoggerTimes.ON_DAY,
                    minutes = null,
                    millis = NOW + 14 * HOUR + HOUR / 2 - DAY,
                    day = YESTERDAY,
                    away = true,
                ),
            clockShows = true,
            recent = listOf(30, 60, 120),
            usualTimes = listOf(NOW - HOUR),
            header =
                MacroTypingHeader(
                    MacroReadings.LEFT,
                    now = 1_601,
                    after = 1_455,
                    fraction = 0.3125,
                    protein = 82,
                    carbs = 168,
                    fat = 54,
                ),
            groups =
                listOf(
                    MacroLoggerGroup(
                        MacroLoggerGroups.SAME_AS,
                        MacroRelativeDay("2026-12-12", MacroRelativeDays.DATE),
                        listOf(YOGURT),
                    ),
                    MacroLoggerGroup(
                        kind = null,
                        day = null,
                        rows =
                            listOf(
                                MacroLoggerRows.QUICK_ADD,
                                MacroLoggerRows.USUAL,
                                MacroLoggerRows.MEAL,
                                MacroLoggerRows.AGAIN,
                                MacroLoggerRows.FAVORITE,
                                MacroLoggerRows.MINE,
                            ).mapIndexed { index, kind -> row(index + 1, key = kind, kind, "Greek bowl", 90) },
                    ),
                ),
            noMatches = false,
            packagedFoods = true,
            completions = listOf("greek yogurt"),
            quickAdd = MacroQuickAddDraft(name = "Greek", kcal = "90"),
            tray =
                MacroMealTray(
                    name = "Porridge",
                    startMillis = NOW - HOUR,
                    names = listOf("Oats", "Milk"),
                    fullNames = listOf("Oats, rolled", "Milk, whole"),
                    kcal = 320,
                ),
        )

    /** Nothing typed that Monday at 09:00, by someone with no calorie target yet: what's usual then, a saved meal, and what to log again. */
    val SUGGESTED =
        MacroLoggerScreen(
            text = "",
            searching = false,
            day = TODAY,
            time = MacroLoggerTime(MacroLoggerTimes.NOW, minutes = null, millis = NOW, day = TODAY, away = false),
            clockShows = false,
            recent = listOf(30, 60, 120),
            usualTimes = listOf(NOW),
            header =
                MacroTypingHeader(
                    MacroReadings.LOGGED,
                    now = 0,
                    after = null,
                    fraction = null,
                    protein = 150,
                    carbs = null,
                    fat = null,
                ),
            groups =
                listOf(
                    MacroLoggerGroup(
                        MacroLoggerGroups.SAME_AS,
                        MacroRelativeDay("2026-12-12", MacroRelativeDays.DATE),
                        listOf(
                            row(0, "usual.${id(2)}", MacroLoggerRows.USUAL, "Oatmeal and apples", 415)
                                .copy(foods = 2, timeMillis = NOW - 2 * DAY),
                        ),
                    ),
                    MacroLoggerGroup(
                        MacroLoggerGroups.MY_MEALS,
                        day = null,
                        listOf(
                            row(1, "meal.${id(8)}", MacroLoggerRows.MEAL, "Porridge", 360)
                                .copy(protein = 14, foods = 2, meal = id(8)),
                        ),
                    ),
                    MacroLoggerGroup(
                        MacroLoggerGroups.LOG_AGAIN,
                        day = null,
                        listOf(
                            row(2, "again.test:Oatmeal", MacroLoggerRows.AGAIN, "Oatmeal", 320)
                                .copy(amount = "1 serving", protein = 13, marker = "🥣"),
                            row(3, "again.test:Apples, raw", MacroLoggerRows.AGAIN, "Apples", 95)
                                .copy(fullName = "Apples, raw", amount = "1 serving", protein = 4, marker = "🍎"),
                        ),
                    ),
                ),
            noMatches = false,
            packagedFoods = false,
            completions = emptyList(),
            quickAdd = null,
            tray = null,
        )

    private fun id(number: Int) = "00000000-0000-0000-0000-00000000000$number"
}
