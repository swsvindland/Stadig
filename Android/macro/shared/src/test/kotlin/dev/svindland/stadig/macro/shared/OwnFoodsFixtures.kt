package dev.svindland.stadig.macro.shared

/** "Your numbers" and a star as MacroCore's tests write them: the golden files' own. */
object OwnFoodsFixtures {
    private const val COPY = "usda:173944-1797260400000"

    private val AMOUNT =
        MacroAmountRequest(
            entry = null,
            food = "usda:173944",
            meal = null,
            state = AmountFixtures.HALF.state,
            key = null,
        )

    /** Typed on a Norwegian phone, with a word for the fat. */
    private val NORWEGIAN =
        MacroFoodTyped(
            name = "Bananas, small",
            brand = "Corner Kitchen",
            kcal = "120",
            protein = "1,5",
            carbs = "",
            fat = "none",
            mark = ",",
        )

    /** `macro-food-editor-request.json`. */
    val REQUEST = MacroFoodEditorRequest(AMOUNT, COPY, NORWEGIAN)

    /** `macro-food-editor.json`. Nothing is refused and too much at once; this one is. */
    val TYPED =
        MacroFoodEditorScreen(
            MacroFoodEditor(
                copy = COPY,
                typed = NORWEGIAN,
                short = "Bananas",
                marker = "🍌",
                per = "1 medium · 118 g",
                own = false,
                catalog = "usda",
                refused = listOf(MacroFoodFields.FAT),
                tooMuch = true,
                canSave = false,
            ),
        )

    /** `macro-food-editor-own.json`: one of the person's own as it opens. */
    val OWN =
        MacroFoodEditorScreen(
            MacroFoodEditor(
                copy = "custom:00000000-0000-0000-0000-000000000005-1797256800000",
                typed =
                    MacroFoodTyped(
                        name = "Granola",
                        brand = "",
                        kcal = "450",
                        protein = "10",
                        carbs = "60",
                        fat = "18",
                        mark = ".",
                    ),
                short = "Granola",
                marker = "🥣",
                per = "100 g",
                own = true,
                catalog = null,
                refused = emptyList(),
                tooMuch = false,
                canSave = true,
            ),
        )

    /** `macro-food-save.json`. */
    val SAVE = MacroFoodSave("6D0C4B1E-93A7-4F58-A2E6-1B7C5F80D9A3", AMOUNT, COPY, NORWEGIAN)

    /** `macro-food-saved.json`. */
    val SAVED =
        MacroFoodSaved(
            kind = MacroFoodSavedKinds.SAVED,
            amount = AmountFixtures.CUPS.amount,
            editor = null,
            status = LogFixtures.STATUS,
        )

    /** `macro-food-saved-late.json`. */
    val LATE = SAVED.copy(kind = MacroFoodSavedKinds.TOO_LATE, editor = TYPED.editor)

    /** `macro-favorite-change.json` and `macro-favorite.json`. */
    val STAR = MacroFavoriteChange(food = "usda:173944", on = true)
    val STARRED = MacroFavorite(food = "usda:173944", on = true, status = LogFixtures.STATUS)
}
