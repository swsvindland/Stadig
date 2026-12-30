package dev.svindland.stadig.macro.shared

/**
 * What's tracked, as Swift sends it, for the tests: the goldens' own values (`macro-trackers.json` and `macro-trackers-past.json`, and a
 * tap's).
 */
object TrackerFixtures {
    const val ACTION = "0C1F6A92-7B1E-4E0B-8E57-3D3B1C6E9A21"

    fun id(number: Int) = "00000000-0000-0000-0000-%012X".format(number)

    val GLASS = MacroGlass(ml = 250.0, name = "Glass", size = null, volume = MacroQuantity(250.0, "ml"))

    val FISH_OIL =
        MacroDueDose(
            supplement = id(1),
            dose = id(11),
            name = "Fish oil",
            serving = MacroServing(2.0, "softgels"),
            state = MacroDoseStates.TAKEN,
            takenMillis = 1_797_253_500_000,
        )

    /** One outside the plan. */
    val VITAMIN_C =
        MacroExtraDose(
            id = id(3),
            name = "Vitamin C",
            serving = MacroServing(1.0, "tablet"),
            takenMillis = 1_797_256_200_000,
        )

    /**
     * A Monday morning in a long fast, with coffee, two doses taken and one skipped. No day says all of this at once; this one does so that
     * the file names every field.
     */
    val EVERY_FIELD =
        MacroTrackers(
            revision = 3,
            analysis = 2,
            today = "2026-12-14",
            day = "2026-12-14",
            past = false,
            asksAgainMillis = 1_797_256_860_000,
            drinks =
                MacroDrinks(
                    total = MacroQuantity(1.1, "L"),
                    target = MacroQuantity(3.0, "L"),
                    fromDrinks = MacroQuantity(330.0, "ml"),
                    fraction = 0.36,
                    tileTotal = 1.08,
                    tileTarget = 3.0,
                    tileUnit = "L",
                    glasses =
                        listOf(
                            GLASS,
                            MacroGlass(
                                ml = 236.6,
                                name = null,
                                size = MacroQuantity(8.0, "oz"),
                                volume = MacroQuantity(8.0, "fl oz"),
                            ),
                        ),
                    caffeine =
                        MacroCaffeineDay(
                            total = 285,
                            limit = 320,
                            fraction = 0.890625,
                            over = false,
                            lastMillis = 1_797_255_600_000,
                            atBedtime = 51,
                        ),
                    caffeineTaken = 190,
                    advice =
                        MacroCaffeineAdvice(
                            kind = MacroCaffeineAdvices.STEP,
                            mg = 320,
                            goal = 100,
                            day = "2027-01-04",
                            bedtimeMillis = 1_797_305_400_000,
                            cutoffMillis = 1_797_276_600_000,
                        ),
                    cuttingBack = true,
                    quick = listOf(MacroQuickDrink("green-tea", MacroQuickDrinks.GREEN_TEA, "Green tea")),
                    usual = listOf(MacroUsualDrink("cold brew", "Cold brew", "1 can")),
                ),
            doses =
                MacroDoses(
                    taken = 2,
                    skipped = 1,
                    open = 1,
                    allMarked = false,
                    count = 1,
                    times =
                        listOf(
                            MacroDoseTime(
                                time = MacroDoseTimes.MORNING,
                                label = "Morning",
                                isNow = true,
                                done = 1,
                                total = 1,
                                open = 0,
                                doses = listOf(FISH_OIL),
                            ),
                            MacroDoseTime(
                                time = MacroDoseTimes.BEDTIME,
                                label = "Bedtime",
                                isNow = false,
                                done = 0,
                                total = 1,
                                open = 1,
                                doses =
                                    listOf(
                                        MacroDueDose(
                                            supplement = id(2),
                                            dose = id(12),
                                            name = "Magnesium",
                                            serving = MacroServing(0.5, "tsp"),
                                            state = MacroDoseStates.OPEN,
                                            takenMillis = null,
                                        ),
                                    ),
                            ),
                        ),
                    extras = listOf(VITAMIN_C),
                    openNames = listOf("Magnesium"),
                    names = listOf("Fish oil", "Magnesium"),
                    canTake = listOf(MacroStackName(id(1), "Fish oil", "softgel")),
                ),
            lastMeal =
                MacroLastMeal(
                    kind = MacroMealClocks.FASTING,
                    lasted = MacroDuration(days = 1, hours = 13, minutes = 10),
                    fraction = 0.774,
                    goal = MacroGoal(hours = 48, days = 2),
                    goalReached = false,
                    meal = "dinner",
                    isNamed = true,
                ),
            overnight =
                MacroOvernight(
                    lasted = MacroDuration(days = null, hours = 11, minutes = 30),
                    from = MacroMoment(1_797_214_200_000, onToday = false),
                    toMillis = 1_797_255_600_000,
                ),
        )

    /** The day before, all of its doses marked and nothing drunk but water. */
    val YESTERDAY =
        MacroTrackers(
            revision = 3,
            analysis = 2,
            today = "2026-12-14",
            day = "2026-12-13",
            past = true,
            asksAgainMillis = null,
            drinks =
                MacroDrinks(
                    total = MacroQuantity(500.0, "ml"),
                    target = MacroQuantity(3.0, "L"),
                    fromDrinks = null,
                    fraction = 0.167,
                    tileTotal = 0.5,
                    tileTarget = 3.0,
                    tileUnit = "L",
                    glasses =
                        listOf(
                            GLASS,
                            MacroGlass(ml = 500.0, name = "Bottle", size = null, volume = MacroQuantity(500.0, "ml")),
                        ),
                    caffeine = null,
                    caffeineTaken = null,
                    advice = null,
                    cuttingBack = false,
                    quick = emptyList(),
                    usual = emptyList(),
                ),
            doses =
                MacroDoses(
                    taken = 0,
                    skipped = 1,
                    open = 0,
                    allMarked = true,
                    count = 0,
                    times =
                        listOf(
                            MacroDoseTime(
                                time = MacroDoseTimes.MORNING,
                                label = "Morning",
                                isNow = false,
                                done = 1,
                                total = 1,
                                open = 0,
                                doses = listOf(FISH_OIL.copy(state = MacroDoseStates.SKIPPED, takenMillis = null)),
                            ),
                        ),
                    extras = emptyList(),
                    openNames = emptyList(),
                    names = listOf("Fish oil"),
                    canTake = listOf(MacroStackName(id(1), "Fish oil", "softgel")),
                ),
            lastMeal = null,
            overnight = null,
        )

    /** "Take all" of a Monday morning's two. */
    val TAKE_ALL =
        MacroDoseMark(
            action = ACTION,
            day = "2026-12-14",
            state = MacroDoseStates.TAKEN,
            doses = listOf(MacroDoseId(id(1), id(11)), MacroDoseId(id(2), id(12))),
            time = MacroDoseTimes.MORNING,
        )
}
