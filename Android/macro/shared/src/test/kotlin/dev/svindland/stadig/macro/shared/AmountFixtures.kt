package dev.svindland.stadig.macro.shared

/**
 * A food's amount and a quick add as Kotlin sends them, and what they come to as Swift does, for the tests: the goldens' own values
 * (`macro-amount-screen.json` and those beside it).
 */
object AmountFixtures {
    private val HALF_MORE =
        MacroAmountState(
            text = "1½",
            unit = "cup",
            selected = false,
            typed = true,
            base = 1.0,
            openedUnit = "cup",
            openedCount = 1.0,
            copy = "00000000-0000-0000-0000-000000000001-1797260400000",
            sheet = "00000000-0000-0000-0000-00000000001E",
        )

    /** No key has a value and a number, and no request a food logged, one of a saved meal and one to log; this one has. */
    val HALF =
        MacroAmountRequest(
            entry = "00000000-0000-0000-0000-000000000001",
            food = "usda:168878",
            meal = "00000000-0000-0000-0000-000000000014",
            state = HALF_MORE,
            key = MacroAmountKey(MacroAmountKeys.FRACTION, value = "½", number = 1.5),
        )

    /** A cup and a half of rice that was logged as one. */
    val CUPS =
        MacroAmountScreen(
            MacroAmount(
                state = HALF_MORE,
                name = "Rice, white, cooked",
                brand = "Corner Kitchen",
                marker = "🍚",
                source = "usda",
                corrected = true,
                favorite = true,
                shown = "1½",
                unitLabel = "cup",
                times = null,
                units = listOf(MacroChoice("cup", "cup"), MacroChoice("g", "g")),
                unit = "cup",
                choices =
                    listOf(
                        MacroAmountChoice(0.5, "½", "cup", chosen = false),
                        MacroAmountChoice(1.5, "1½", "cups", chosen = true),
                    ),
                ruler = MacroAmountRuler(value = 1.5, most = 4.0, step = 0.5, text = "1½", unit = "cups"),
                kcal = 308,
                protein = 6,
                carbs = 67,
                fat = 1,
                nutrients =
                    MacroPortionNutrients(
                        rows =
                            listOf(
                                MacroPortionNutrient("iron", "Iron", MacroQuantity(2.8, "mg"), percent = 35),
                                MacroPortionNutrient("omega6", "Omega-6", MacroQuantity(0.15, "g"), percent = null),
                            ),
                        sugar = MacroQuantity(0.12, "g"),
                    ),
                canSave = true,
                canEdit = true,
                fractions = true,
                changed = true,
                timeMillis = 1_797_253_200_000,
            ),
            letGo = true,
        )

    /** A food that's in no catalog, as its sheet opens. */
    val TIMES =
        MacroAmountScreen(
            MacroAmount(
                state =
                    MacroAmountState(
                        text = "1",
                        unit = null,
                        selected = true,
                        typed = false,
                        base = 1.0,
                        openedUnit = null,
                        openedCount = 1.0,
                        copy = "00000000-0000-0000-0000-000000000002-1797253200000",
                        sheet = "00000000-0000-0000-0000-00000000001E",
                    ),
                name = "Restaurant pasta",
                brand = null,
                marker = "🍝",
                source = null,
                corrected = false,
                favorite = null,
                shown = "1",
                unitLabel = null,
                times = "1 serving",
                units = emptyList(),
                unit = null,
                choices =
                    listOf(
                        MacroAmountChoice(0.5, "0.5", null, chosen = false),
                        MacroAmountChoice(1.0, "1", null, chosen = true),
                        MacroAmountChoice(1.5, "1.5", null, chosen = false),
                        MacroAmountChoice(2.0, "2", null, chosen = false),
                    ),
                ruler = null,
                kcal = 800,
                protein = 32,
                carbs = 64,
                fat = 24,
                nutrients = null,
                canSave = true,
                canEdit = false,
                fractions = true,
                changed = false,
                timeMillis = 1_797_253_200_000,
            ),
            letGo = false,
        )

    val ADD =
        MacroAmountSave(
            action = "3B9F6C52-0D7E-4A18-8C45-E2A1F7D06B93",
            request = HALF,
            record = "A4D81E07-5C2B-4F96-B3E0-7D19C6F2A548",
            toMillis = 1_797_269_400_000,
            day = "2026-12-14",
            source = "search",
        )

    val LUNCH =
        MacroQuickAdd(
            kcal = "1,200",
            protein = "40.5",
            carbs = "1½",
            fat = "",
            name = "Airport lunch",
            mark = ".",
            day = "2026-12-13",
            toMillis = 1_797_183_000_000,
        )
    val LUNCH_READ =
        MacroQuickAddScreen(
            kcal = 1200,
            canAdd = true,
            day = MacroRelativeDay("2026-12-13", MacroRelativeDays.YESTERDAY),
        )
    val ADD_LUNCH =
        MacroQuickAddSave(
            action = "3B9F6C52-0D7E-4A18-8C45-E2A1F7D06B93",
            record = "A4D81E07-5C2B-4F96-B3E0-7D19C6F2A548",
            typed = LUNCH,
        )
}
