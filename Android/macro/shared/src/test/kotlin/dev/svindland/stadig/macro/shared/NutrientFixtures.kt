package dev.svindland.stadig.macro.shared

/**
 * Nutrients, food quality and the week's food as Swift sends them, for the tests: the goldens' own values (`macro-nutrients.json` and
 * those beside it).
 */
object NutrientFixtures {
    /** Worked out in part, short, and from two foods. */
    val SHORT =
        MacroNutrient(
            key = "magnesium",
            label = "Magnesium",
            why = "Muscles, sleep and blood sugar.",
            amount = MacroQuantity(210.0, "mg"),
            estimated = true,
            target = MacroQuantity(420.0, "mg"),
            share = 0.25,
            mark = 0.5,
            standing = MacroStandings.LOW,
            upper = null,
            listed = 72,
            supplements = null,
            sources = listOf("Oats", "Banana"),
        )

    /** Past its safe limit, mostly by a supplement. */
    val PAST_LIMIT =
        MacroNutrient(
            key = "zinc",
            label = "Zinc",
            why = "Immunity and healing.",
            amount = MacroQuantity(58.5, "mg"),
            estimated = false,
            target = MacroQuantity(11.0, "mg"),
            share = 2.5,
            mark = 0.5,
            standing = MacroStandings.OVER_LIMIT,
            upper = MacroQuantity(40.0, "mg"),
            listed = null,
            supplements = MacroQuantity(50.0, "mg"),
            sources = listOf("Zinc 50"),
        )

    val FINE =
        MacroNutrient(
            key = "fiber",
            label = "Fiber",
            why = "Keeps you full.",
            amount = MacroQuantity(31.0, "g"),
            estimated = false,
            target = MacroQuantity(38.0, "g"),
            share = 0.375,
            mark = 0.5,
            standing = MacroStandings.FINE,
            upper = null,
            listed = null,
            supplements = null,
            sources = emptyList(),
        )

    /** Too little of the food lists it. */
    val UNKNOWN =
        MacroNutrient(
            key = "omega3",
            label = "Omega-3",
            why = "Heart and brain.",
            amount = null,
            estimated = false,
            target = null,
            share = 0.0,
            mark = 0.5,
            standing = MacroStandings.UNKNOWN,
            upper = null,
            listed = null,
            supplements = null,
            sources = emptyList(),
        )

    val READY = MacroNutrientsCard(days = 7, ready = true, count = 27, rows = listOf(SHORT, PAST_LIMIT))

    /** After two days. */
    val WAITING = MacroNutrientsCard(days = 2, ready = false, count = 27, rows = emptyList())

    val ALL =
        MacroNutrientsScreen(
            revision = 12,
            analysis = 7,
            today = "2026-12-14",
            days = 7,
            bands =
                listOf(
                    MacroNutrientBand(MacroNutrientStatuses.LOW, listOf(SHORT)),
                    MacroNutrientBand(MacroNutrientStatuses.HIGH, listOf(PAST_LIMIT)),
                    MacroNutrientBand(MacroNutrientStatuses.OK, listOf(FINE)),
                    MacroNutrientBand(MacroNutrientStatuses.UNKNOWN, listOf(UNKNOWN)),
                ),
        )

    /** Past the aim, and known for most of the food. */
    val QUALITY =
        MacroQualityCard(
            days = 7,
            ready = true,
            ultra = 22,
            aim = 20,
            ultraStatus = MacroQualityStatuses.FAIR,
            groups =
                listOf(
                    MacroFoodGroup(MacroFoodGroups.WHOLE, "Whole", 0.5, 50, listed = true),
                    MacroFoodGroup(MacroFoodGroups.CULINARY, "Cooking", 0.03125, 3, listed = false),
                    MacroFoodGroup(MacroFoodGroups.PROCESSED, "Processed", 0.25, 25, listed = true),
                    MacroFoodGroup(MacroFoodGroups.ULTRA_PROCESSED, "Ultra-processed", 0.21875, 22, listed = true),
                ),
            mostFrom = listOf(MacroUltraSource("Protein bar", 9), MacroUltraSource("Frozen pizza", 6)),
            trial = true,
            known = 81,
            partly = true,
            fermentedDays = 3,
            fermentedStatus = MacroQualityStatuses.FAIR,
            fermentedFoods = listOf("Greek yogurt", "Kefir"),
            fiber = FINE,
        )

    /** Quick adds, for the most part. */
    val QUALITY_UNKNOWN =
        MacroQualityCard(
            days = 3,
            ready = true,
            ultra = null,
            aim = 20,
            ultraStatus = MacroQualityStatuses.UNKNOWN,
            groups = emptyList(),
            mostFrom = emptyList(),
            trial = false,
            known = 41,
            partly = true,
            fermentedDays = 0,
            fermentedStatus = MacroQualityStatuses.OFF,
            fermentedFoods = emptyList(),
            fiber = null,
        )

    val QUALITY_WAITING =
        QUALITY_UNKNOWN.copy(
            days = 0,
            ready = false,
            known = 0,
            partly = false,
            fermentedStatus = MacroQualityStatuses.UNKNOWN,
        )

    private val SEVEN_DAYS =
        MacroWeekNumbers(
            days = 7,
            ultra =
                MacroWeekUltra(
                    percent = 22,
                    aim = 20,
                    share = 0.21875,
                    mark = 0.2,
                    status = MacroQualityStatuses.FAIR,
                ),
            fermentedDays = 3,
            fermentedShare = 0.375,
            fermentedStatus = MacroQualityStatuses.FAIR,
            fiber =
                MacroWeekFiber(
                    label = "Fiber",
                    shown = 31,
                    amount = MacroQuantity(31.0, "g"),
                    target = MacroQuantity(38.0, "g"),
                    share = 0.8125,
                ),
        )

    val SEEDS =
        MacroFixFood(
            id = "usda:170556|oz|1.0",
            name = "Pumpkin seeds",
            yours = true,
            portion = MacroPortion("1", "oz"),
            adds = MacroQuantity(156.0, "mg"),
        )

    /** Short of a nutrient, with the food that has it. */
    val LOW =
        MacroWeekFood(
            revision = 12,
            analysis = 7,
            today = "2026-12-14",
            numbers = SEVEN_DAYS,
            fix =
                MacroWeekFix(
                    kind = MacroWeekFixes.LOW,
                    key = "magnesium",
                    nutrient = "magnesium",
                    food = SEEDS,
                    sources = emptyList(),
                    says = "Muscles, sleep and blood sugar.",
                ),
            finding = false,
        )

    /** The same before its food has been looked for, with little known of the week. */
    val FINDING =
        LOW.copy(
            numbers =
                MacroWeekNumbers(
                    days = 3,
                    ultra = null,
                    fermentedDays = 0,
                    fermentedShare = 0.0,
                    fermentedStatus = MacroQualityStatuses.OFF,
                    fiber = null,
                ),
            fix = LOW.fix!!.copy(food = null),
            finding = true,
        )

    /** A food to swap. */
    val SWAP =
        LOW.copy(
            fix =
                MacroWeekFix(
                    kind = MacroWeekFixes.ULTRA,
                    key = "quality.ultra",
                    nutrient = null,
                    food = null,
                    sources = listOf("Frozen pizza"),
                    says = "A homemade one has fewer additives.",
                ),
        )

    val AWAY = listOf(MacroPutAway("sodium", 1_797_500_000_000))
}
