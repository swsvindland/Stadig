package dev.svindland.stadig.macro.shared

/**
 * What's typed in a composer as Kotlin sends it, and what it comes to as Swift does, for the tests: the goldens' own values
 * (`macro-composer.json` and those beside it).
 */
object ComposerFixtures {
    /** Typed on for yesterday while two foods were being logged, one of which there was nothing for. */
    val TYPED_ON =
        MacroComposerRequest(
            text = "2 eggs, flurbx, ban",
            day = "2026-12-13",
            search = true,
            submitted = "2 eggs, flurbx",
            keeping = "flurbx",
        )

    /** No tap is on a match and a tile; this one is. */
    val LOG =
        MacroComposerLog(
            action = "5C0E7B1A-94D2-4F3B-8A6E-1D2F60C9B7E4",
            text = "300 kcal, greek",
            day = "2026-12-13",
            pick = "usda:170903",
            tile = "00000000-0000-0000-0000-000000000001-1765537500000",
        )

    val LOGGED = MacroComposerLogged(receipt = LogFixtures.EVERY_FIELD, keeping = "flurbx, t", find = "flurbx")

    val YOGURT =
        MacroMatch(
            id = "usda:170903",
            kind = MacroMatches.FOOD,
            name = "Greek yogurt, lowfat",
            rest = "plain",
            amount = "1 container · 200 g",
            kcal = 146,
            protein = 20,
            marker = "🥣",
        )
    val QUICK_ADD = MacroMatch("quickAdd", MacroMatches.QUICK_ADD, "Quick add", null, null, 90, 0, null)
    val UNMATCHED = MacroMatch("unmatched", MacroMatches.UNMATCHED, "flurbx", null, null, 0, 0, null)

    val EGGS = MacroComposerPart("2 eggs", "Eggs", "2 eggs", "🥚", 180, unmatched = false)

    val APPLES =
        MacroTile(
            id = "00000000-0000-0000-0000-000000000001-1765537500000",
            name = "Apples",
            spokenName = "Apples, raw",
            amount = "1 apple",
            kcal = 95,
            marker = "🍎",
        )

    /** No answer has a match and an earlier food of each kind, and tiles; this one does. */
    val TYPED =
        MacroComposerScreen(
            text = "2 eggs, 300 kcal, flurbx, toast, greek",
            searching = true,
            matches = listOf(YOGURT, QUICK_ADD, UNMATCHED),
            earlier =
                listOf(
                    EGGS,
                    MacroComposerPart("300 kcal", null, null, null, 300, unmatched = false),
                    MacroComposerPart("flurbx", null, null, null, null, unmatched = true),
                    MacroComposerPart("toast", null, null, null, null, unmatched = false),
                ),
            tiles = listOf(APPLES),
            goesWith = "chicken",
            header =
                MacroTypingHeader(
                    reading = MacroReadings.LEFT,
                    now = 1601,
                    after = 975,
                    fraction = 0.5625,
                    protein = 82,
                    carbs = 168,
                    fat = 54,
                ),
            foods = 3,
        )

    /** Nothing typed on Monday, December 14, 2026 at 09:00, by someone with no calorie target yet: what's usual then, to tap. */
    val EMPTY =
        MacroComposerScreen(
            text = "",
            searching = false,
            matches = emptyList(),
            earlier = emptyList(),
            tiles =
                listOf(
                    MacroTile(
                        id = "00000000-0000-0000-0000-000000000002-1797084000000",
                        name = "Oatmeal",
                        spokenName = "Oatmeal",
                        amount = "1 serving",
                        kcal = 320,
                        marker = "🥣",
                    ),
                    MacroTile(
                        id = "00000000-0000-0000-0000-000000000007-1796738700000",
                        name = "Apples",
                        spokenName = "Apples",
                        amount = "1 serving",
                        kcal = 95,
                        marker = "🍎",
                    ),
                ),
            goesWith = null,
            header =
                MacroTypingHeader(
                    reading = MacroReadings.LOGGED,
                    now = 0,
                    after = null,
                    fraction = null,
                    protein = 150,
                    carbs = null,
                    fat = null,
                ),
            foods = 0,
        )
}
