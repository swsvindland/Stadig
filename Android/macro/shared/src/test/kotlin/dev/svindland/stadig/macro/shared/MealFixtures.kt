package dev.svindland.stadig.macro.shared

/**
 * Food taken elsewhere and saved meals, as Kotlin asks for them and as Swift answers, for the tests: the goldens' own values
 * (`macro-meal-saved.json` and those beside it).
 */
object MealFixtures {
    private const val TURKEY_ID = "00000000-0000-0000-0000-000000000001"
    private const val BREAD_ID = "00000000-0000-0000-0000-000000000002"
    private const val SANDWICH_ID = "00000000-0000-0000-0000-000000000014"

    /** Foods go to one of the three; this names them all. */
    val PLACE =
        MacroPlaceRequest(
            action = "6A1F0D83-7C49-4B2E-95D6-0E8B3C5F7A21",
            ids = listOf(TURKEY_ID, BREAD_ID),
            intent = MacroPlaceIntents.COPY,
            now = false,
            toMillis = 1_797_271_200_000,
            days = listOf("2026-12-15", "2026-12-16"),
        )

    /** A saved meal for one yesterday, without a food of it. */
    val REQUEST =
        MacroMealRequest(
            saved = SANDWICH_ID,
            day = "2026-12-13",
            pickedMillis = 1_797_184_800_000,
            skipping = listOf(BREAD_ID),
        )

    private val TURKEY =
        MacroFoodRow(
            id = TURKEY_ID,
            name = "Turkey",
            fullName = "Turkey, sliced",
            caption = "Corner Dairy · 85 g",
            marker = "🦃",
            kcal = 120,
            estimate = false,
            later = false,
            leadMacro = MacroKinds.PROTEIN,
            leadGrams = 22,
            timeMillis = 1_797_183_000_000,
        )
    private val BREAD =
        MacroFoodRow(
            id = BREAD_ID,
            name = "Bread",
            fullName = "Bread, rye",
            caption = "2 slices",
            marker = "🍞",
            kcal = 160,
            estimate = false,
            later = false,
            leadMacro = MacroKinds.CARBS,
            leadGrams = 31,
            timeMillis = 1_797_183_060_000,
        )

    /** A saved meal's page with a food left out. */
    val SAVED =
        MacroMealScreen(
            MacroMeal(
                name = "Sandwich",
                startMillis = null,
                foods = listOf(MacroMealFood(TURKEY, kept = true), MacroMealFood(BREAD, kept = false)),
                kept = 1,
                kcal = 120,
                protein = 22,
                carbs = 2,
                fat = 2,
                save = null,
                time =
                    MacroLoggerTime(
                        MacroLoggerTimes.ON_DAY,
                        minutes = null,
                        millis = 1_797_184_800_000,
                        day = MacroRelativeDay("2026-12-13", MacroRelativeDays.YESTERDAY),
                        away = false,
                    ),
            ),
        )

    /** Foods logged that are that meal, with an amount changed. */
    val SO_FAR =
        MacroMealScreen(
            MacroMeal(
                name = "Sandwich",
                startMillis = 1_797_183_000_000,
                foods = listOf(TURKEY, BREAD).map { MacroMealFood(it, kept = true) },
                kept = 2,
                kcal = 280,
                protein = 28,
                carbs = 33,
                fat = 4,
                save = MacroMealSave(MacroMealStates.CHANGED, SANDWICH_ID, "Sandwich", "Turkey and bread"),
                time = null,
            ),
        )

    /** Foods logged that are that meal, as it was saved. */
    val AS_SAVED = MacroMealSave(MacroMealStates.SAVED, SANDWICH_ID, "Sandwich", "Turkey and bread")

    /** No change has every field; this one does. */
    val CHANGE =
        MacroMealChange(
            action = "D2B75E90-4F1C-4A68-8B37-91C6E0A3F5D4",
            kind = MacroMealChanges.LOG,
            meal = SANDWICH_ID,
            record = "17C8F4A2-6E3B-4D95-A0B1-5F7D2C9E8364",
            foods = listOf(BREAD_ID),
            name = "Sandwich",
            day = "2026-12-13",
            pickedMillis = 1_797_184_800_000,
            amount = AmountFixtures.HALF,
        )
}
