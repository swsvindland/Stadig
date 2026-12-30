package dev.svindland.stadig.macro.shared

/** The Settings page and its food data as MacroCore's tests write them: the golden files' own. */
object SettingsFixtures {
    /** `macro-settings-screen.json`: every setting changed, Log's hours the wrong way round, and a bedtime at eleven. */
    val CHANGED =
        MacroSettingsScreen(
            allMacros = false,
            lately = "longCut",
            latelyChoices =
                listOf(
                    MacroChoice("none", "Eating normally"),
                    MacroChoice("recentCut", "Dieting for a few weeks"),
                    MacroChoice("longCut", "Dieting for months"),
                    MacroChoice("bulking", "Eating to gain"),
                ),
            firstHour = 22,
            lastHour = 5,
            automaticFirst = 7,
            automaticLast = 22,
            status = LogFixtures.STATUS,
        )

    /** `macro-setting-change.json`, which has every field. Nobody sends more than goes with the name. */
    val CHANGE = MacroSettingChange(name = MacroSettingNames.LATELY, on = true, choice = "longCut", hour = 22)

    /** `macro-food-data.json`. */
    val FOOD_DATA =
        MacroFoodData(
            sources =
                listOf(
                    MacroFoodSource(
                        name = "USDA FoodData Central",
                        foods = 7_834,
                        license = "Public domain",
                        attribution = "A list of foods. example.org/foods",
                        links = listOf(MacroLink("Foods", "https://example.org/foods")),
                    ),
                    MacroFoodSource(
                        name = "Open Food Facts",
                        foods = 120_000,
                        license = "An open licence",
                        attribution = "Packaged foods, from their labels.",
                        links =
                            listOf(
                                MacroLink("Packaged foods", "https://example.org/packaged"),
                                MacroLink("Licence", "https://example.org/licence"),
                            ),
                    ),
                ),
            packagedFoods = true,
            labels =
                MacroLabelSource(
                    name = "NIH Dietary Supplement Label Database",
                    labels = 127_659,
                    license = "Public domain",
                    attribution = "Labels of supplements.",
                    links = listOf(MacroLink("Labels", "https://example.org/labels")),
                ),
        )
}
