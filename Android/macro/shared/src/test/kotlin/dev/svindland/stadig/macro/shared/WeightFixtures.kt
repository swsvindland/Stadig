package dev.svindland.stadig.macro.shared

/** The same values as Swift's fixtures in MacroContractTests, for what Today has besides its numbers and for the weigh-in. */
object WeightFixtures {
    private fun id(number: Int) = "00000000-0000-0000-0000-%012d".format(number)

    private fun kg(text: String) = MacroWeight(text, "kg")

    /** Seven in the morning of December 13, 2026, in New York. */
    private const val YESTERDAY_AT_SEVEN = 1_797_163_200_000

    /** Zinc put away until Thursday. */
    val PUT_AWAY =
        MacroTodayMoreRequest(hidden = listOf(MacroPutAway(key = "zinc", untilMillis = 1_797_516_000_000)))

    val FITS = MacroFitsRequest(action = "B3E1D7C4-0A52-4F6B-9D18-62F5A7C09E34", id = "1")

    val PARTIAL = MacroDayStateRequest(day = "2026-12-13", state = "partial")

    /** A tile with today's reading has no day of an earlier one; this one does, so that the file names every field. */
    val MORE =
        MacroTodayMore(
            revision = 12,
            upNext =
                listOf(
                    MacroUpNextItem(
                        id = "yesterday-2026-12-13",
                        kind = MacroUpNextKinds.CATCH_UP,
                        actions = listOf(MacroUpNextActions.CATCH_UP),
                        title = "Yesterday is empty",
                        detail = "An unlogged day is unknown, not a miss, but the estimate learns from every full day.",
                        of = null,
                        day = "2026-12-13",
                        said = null,
                        foods = emptyList(),
                        kcal = null,
                        leaves = null,
                        change = null,
                        questions = null,
                        overLimit = null,
                        onTarget = false,
                    ),
                    MacroUpNextItem(
                        id = "1",
                        kind = MacroUpNextKinds.WHAT_FITS,
                        actions = listOf(MacroUpNextActions.LOG),
                        title = null,
                        detail = null,
                        of = null,
                        day = null,
                        said = null,
                        foods =
                            listOf(
                                MacroUpNextFood(
                                    title = "Greek yogurt",
                                    short = "Greek yogurt, nonfat",
                                    fullName = "Yogurt, Greek, plain, nonfat",
                                ),
                                MacroUpNextFood(
                                    title = "Blueberries",
                                    short = "Blueberries",
                                    fullName = "Blueberries, raw",
                                ),
                            ),
                        kcal = 225,
                        leaves = 1_035,
                        change = null,
                        questions = null,
                        overLimit = null,
                        onTarget = true,
                    ),
                    MacroUpNextItem(
                        id = "decision.2026-12-14",
                        kind = MacroUpNextKinds.DECISION,
                        actions = listOf(MacroUpNextActions.CHANGE_GOAL, MacroUpNextActions.NOT_NOW),
                        title = "You're there",
                        detail = "Your waist is at the finish line.",
                        of = id(3),
                        day = null,
                        said = null,
                        foods = emptyList(),
                        kcal = null,
                        leaves = null,
                        change = null,
                        questions = null,
                        overLimit = null,
                        onTarget = false,
                    ),
                    MacroUpNextItem(
                        id = "checkIn.${id(4)}",
                        kind = MacroUpNextKinds.CHECK_IN,
                        actions = listOf(MacroUpNextActions.GOT_IT),
                        title = null,
                        detail = "You're losing slower than planned, so calories come down a little.",
                        of = id(4),
                        day = "2026-12-14",
                        said = MacroCheckInDays.TODAY,
                        foods = emptyList(),
                        kcal = 2_340,
                        leaves = null,
                        change = -100,
                        questions =
                            MacroWeekQuestions(
                                checkIn = id(4),
                                questions =
                                    listOf(
                                        MacroWeekQuestion(
                                            id = "hunger",
                                            text = "How hungry were you?",
                                            spoken = "How hungry",
                                            choices = listOf(MacroChoice("some", "Some"), MacroChoice("aLot", "A lot")),
                                            chosen = "aLot",
                                        ),
                                    ),
                            ),
                        overLimit = null,
                        onTarget = false,
                    ),
                ),
            weight =
                MacroWeightTile(
                    kind = MacroWeightTiles.WEIGHED,
                    weight = kg("81.4"),
                    day = MacroRelativeDay(day = "2026-12-12", said = MacroRelativeDays.DATE),
                    weekly = kg("-0.45"),
                    verdict = MacroVerdicts.SLOWER,
                    pace = "slower than planned",
                    paceShort = "slower",
                ),
            dayState = dayState(day = "2026-12-14", chosen = "partial"),
            shape = ProgressFixtures.CUT.shape,
        )

    /** A capsule with more zinc in it than a day is safe with. */
    val OVER_LIMIT =
        MacroTodayMore(
            revision = 12,
            upNext =
                listOf(
                    MacroUpNextItem(
                        id = "overLimit.zinc",
                        kind = MacroUpNextKinds.OVER_LIMIT,
                        actions = listOf(MacroUpNextActions.PUT_AWAY),
                        title = null,
                        detail = null,
                        of = null,
                        day = null,
                        said = null,
                        foods = emptyList(),
                        kcal = null,
                        leaves = null,
                        change = null,
                        questions = null,
                        overLimit =
                            MacroOverLimit(
                                "zinc",
                                "Zinc",
                                source = "Zinc 50",
                                upper = MacroQuantity(40.0, "mg"),
                            ),
                        onTarget = false,
                    ),
                ),
            weight = null,
            dayState = null,
            shape = ProgressFixtures.FIRST_DAY.shape,
        )

    /** A day with food in it. */
    fun dayState(
        day: String,
        chosen: String?,
    ) = MacroDayState(
        day = day,
        chosen = chosen,
        choices =
            listOf(
                MacroChoice(id = "complete", label = "Complete"),
                MacroChoice(id = "partial", label = "Partly logged"),
            ),
    )

    /** A step down from what's typed, for yesterday. */
    val STEP = MacroWeighInRequest(day = "2026-12-13", text = "82,4", nudge = -1, dateMillis = YESTERDAY_AT_SEVEN)

    val SHEET =
        MacroWeighInScreen(
            text = "82.3",
            unit = "kg",
            dateMillis = YESTERDAY_AT_SEVEN,
            canSave = true,
            later = false,
            refused = false,
            recent =
                listOf(
                    MacroWeighInRow(
                        id = id(1),
                        day = "2026-12-12",
                        weight = kg("81.4"),
                        health = false,
                        ignored = false,
                        canDelete = true,
                    ),
                    MacroWeighInRow(
                        id = id(2),
                        day = "2026-12-10",
                        weight = kg("86"),
                        health = true,
                        ignored = true,
                        canDelete = false,
                    ),
                ),
        )

    /** A save has no `id`, and the others have only that; this one has them all. */
    val SAVE =
        MacroWeighInSave(
            action = "5C0A8E26-91D3-4B7F-A6E4-3F18D25B70C9",
            kind = MacroWeighIns.SAVE,
            record = "E47B1C93-2F60-4D8A-B5C1-08A9F6D3E712",
            day = "2026-12-13",
            text = "82,3",
            dateMillis = YESTERDAY_AT_SEVEN,
            unit = "kg",
            id = id(1),
        )
}
