package dev.svindland.stadig.macro.shared

/** Progress and Your shape as Swift sends them, for the tests: the goldens' own values (`macro-progress.json` and those beside it). */
object ProgressFixtures {
    private fun axes(
        vitality: Int?,
        discipline: Int?,
        earlier: Pair<Int, Int>? = null,
    ) = listOf(
        MacroShapeAxis("strength", "Strength", null, null, MacroStatApps.LIFT),
        MacroShapeAxis("endurance", "Endurance", null, null, MacroStatApps.LIFT),
        MacroShapeAxis("agility", "Agility", null, null, MacroStatApps.LIFT),
        MacroShapeAxis("vitality", "Vitality", vitality, earlier?.first, MacroStatApps.MACRO),
        MacroShapeAxis(
            stat = "discipline",
            label = "Discipline",
            score = discipline,
            earlier = earlier?.second,
            app = if (discipline == null) MacroStatApps.LIFT else MacroStatApps.MACRO,
        ),
        MacroShapeAxis("physique", "Physique", null, null, MacroStatApps.LIFT),
    )

    /** Vitality and Discipline, which Stadig Macro measures, and Stadig Lift's four with no score. */
    private val FOOD =
        MacroShapeRow(axes(92, 28), listOf(MacroShapeScore("Vitality", 92), MacroShapeScore("Discipline", 28)))

    /** A week of a lean bulk with everything there is to say. */
    private val WEEK =
        MacroMealTimingCard(
            ready = true,
            bands =
                listOf(
                    MacroGapCount(MacroGapBands.CLOSE, "Under 2 h", 1, 0.125),
                    MacroGapCount(MacroGapBands.SPACED, "3–5 h", 7, 0.875),
                ),
            mealsADay = "3.4",
            gap = MacroDuration(null, 3, 50),
            overnight = MacroDuration(null, 12, 30),
            window = MacroDuration(null, 10, 5),
            toBed = MacroDuration(null, null, 40),
            isAfterBed = true,
            proteinGrams = 35,
            proteinMeals = "2.6",
            advice =
                MacroTimingAdvice(
                    MacroTimingAdvices.PROTEIN_MEALS,
                    "Spread protein over more meals",
                    "Muscle answers each meal's protein for a few hours.",
                ),
            fasts =
                listOf(
                    MacroPastFast(
                        id = "3F2504E0-4F89-41D3-9A0C-0305E82C3301",
                        lasted = MacroDuration(2, 4, null),
                        goal = MacroGoal(48, 2),
                        start = MacroMoment(1_796_600_000_000, onToday = false),
                        day = "2026-12-06",
                        reached = true,
                    ),
                ),
        )

    /** In a cut that began last Monday and goes the wrong way, over two months. */
    val CUT =
        MacroProgressScreen(
            revision = 12,
            analysis = 7,
            today = "2026-12-14",
            range = 60,
            place = MacroProgressPlace(MacroProgressPlaces.PHASE, "Cut", 2, 4),
            shape = FOOD,
            weight =
                MacroWeightCard(
                    latest = MacroWeight("82.3", "kg"),
                    weekly = MacroWeight("+0.20", "kg"),
                    verdict = MacroVerdicts.OFF_COURSE,
                    sentence =
                        MacroPaceSentence(
                            MacroPaceSentences.OFF_COURSE,
                            target = MacroWeight("80.5", "kg"),
                            day = "2027-01-03",
                            phase = "cut",
                            rate = null,
                        ),
                    chart =
                        MacroWeightChart(
                            points =
                                listOf(
                                    MacroWeightPoint(0.0, 0.25, 0.375),
                                    MacroWeightPoint(0.5, 0.5, null),
                                    MacroWeightPoint(1.0, 0.75, 0.625),
                                ),
                            marks =
                                listOf(
                                    MacroChartMark(0.25, "81.5"),
                                    MacroChartMark(0.5, "82"),
                                    MacroChartMark(0.75, "82.5"),
                                ),
                            first = "2026-10-15",
                            middle = "2026-11-14",
                            from = MacroWeight("81.5", "kg"),
                            to = MacroWeight("82.5", "kg"),
                        ),
                    misreads = 2,
                ),
            calories =
                MacroCaloriesCard(
                    days =
                        listOf(
                            MacroCalorieDay(null, full = false),
                            MacroCalorieDay(null, full = true),
                            MacroCalorieDay(1.0, full = true),
                            MacroCalorieDay(0.25, full = false),
                        ),
                    full = 1,
                    partial = 1,
                    maintenance = 2540,
                    maintenanceY = 0.8125,
                    target = 2040,
                    targetY = 0.625,
                    began = MacroPhaseBegan("Cut", MacroBegan.DATE, "2026-12-07"),
                ),
            discipline =
                MacroDisciplineCard(
                    percent = 92,
                    share = 0.92,
                    mark = 0.8,
                    below = false,
                    band = "In the zone",
                    note = "Steady. There's no extra credit past 90%.",
                    logged = 96,
                ),
            quality = NutrientFixtures.QUALITY,
            mealTiming = WEEK,
            nutrients = NutrientFixtures.READY,
        )

    /** The ninth day of the assessment, with weigh-ins and no phase. */
    val ASSESSMENT =
        MacroProgressScreen(
            revision = 5,
            analysis = 4,
            today = "2026-12-14",
            range = 30,
            place = MacroProgressPlace(MacroProgressPlaces.ASSESSMENT, null, 9, 21),
            shape = FOOD,
            weight =
                MacroWeightCard(
                    latest = MacroWeight("181.4", "lb"),
                    weekly = MacroWeight("-0.40", "lb"),
                    verdict = null,
                    sentence = MacroPaceSentence(MacroPaceSentences.SWINGS, null, null, null, null),
                    chart = null,
                    misreads = 0,
                ),
            calories =
                MacroCaloriesCard(
                    days = listOf(MacroCalorieDay(0.5, full = true), MacroCalorieDay(null, full = false)),
                    full = 1,
                    partial = 0,
                    maintenance = 2670,
                    maintenanceY = 1.0,
                    target = null,
                    targetY = null,
                    began = null,
                ),
            discipline =
                MacroDisciplineCard(
                    percent = 55,
                    share = 0.55,
                    mark = 0.8,
                    below = true,
                    band = "Below the zone",
                    note = "Below the zone.",
                    logged = 32,
                ),
            quality = NutrientFixtures.QUALITY_UNKNOWN,
            mealTiming =
                MacroMealTimingCard(
                    ready = false,
                    bands = emptyList(),
                    mealsADay = null,
                    gap = null,
                    overnight = null,
                    window = null,
                    toBed = null,
                    isAfterBed = false,
                    proteinGrams = null,
                    proteinMeals = null,
                    advice = null,
                    fasts = emptyList(),
                ),
            nutrients = NutrientFixtures.WAITING,
        )

    /** Just set up. */
    val FIRST_DAY =
        MacroProgressScreen(
            revision = 2,
            analysis = 1,
            today = "2026-12-14",
            range = 60,
            place = MacroProgressPlace(MacroProgressPlaces.ASSESSMENT, null, 1, 21),
            shape = MacroShapeRow(axes(null, null), emptyList()),
            weight =
                MacroWeightCard(
                    latest = MacroWeight("82", "kg"),
                    weekly = null,
                    verdict = null,
                    sentence = null,
                    chart = null,
                    misreads = 0,
                ),
            calories =
                MacroCaloriesCard(
                    days = listOf(MacroCalorieDay(null, full = false)),
                    full = 0,
                    partial = 0,
                    maintenance = 2670,
                    maintenanceY = 1.0,
                    target = null,
                    targetY = null,
                    began = null,
                ),
            discipline =
                MacroDisciplineCard(
                    percent = null,
                    share = 0.0,
                    mark = 0.8,
                    below = false,
                    band = null,
                    note = "Nothing planned yet.",
                    logged = null,
                ),
            quality = NutrientFixtures.QUALITY_WAITING,
            mealTiming = null,
            nutrients = NutrientFixtures.WAITING,
        )

    /** On targets of their own, losing at the pace they aim for. */
    val OWN =
        MacroProgressScreen(
            revision = 31,
            analysis = 20,
            today = "2026-12-14",
            range = 365,
            place = MacroProgressPlace(MacroProgressPlaces.TREND, null, null, null),
            shape = FOOD,
            weight =
                MacroWeightCard(
                    latest = MacroWeight("82.3", "kg"),
                    weekly = MacroWeight("-0.45", "kg"),
                    verdict = MacroVerdicts.ON_PACE,
                    sentence =
                        MacroPaceSentence(
                            MacroPaceSentences.OWN_ON_PACE,
                            null,
                            null,
                            null,
                            rate = MacroWeight("-0.40", "kg"),
                        ),
                    chart = null,
                    misreads = 1,
                ),
            calories =
                MacroCaloriesCard(
                    days = listOf(MacroCalorieDay(0.75, full = true)),
                    full = 1,
                    partial = 0,
                    maintenance = 2540,
                    maintenanceY = 1.0,
                    target = 2100,
                    targetY = 0.875,
                    began = MacroPhaseBegan("Lean bulk", MacroBegan.YESTERDAY, "2026-12-13"),
                ),
            discipline =
                MacroDisciplineCard(
                    percent = 80,
                    share = 0.8,
                    mark = 0.8,
                    below = false,
                    band = "In the zone",
                    note = "In the zone.",
                    logged = 100,
                ),
            quality = null,
            mealTiming = null,
            nutrients = null,
        )

    /** Two scores since October, one up and one down. */
    val SHAPE =
        MacroShapeScreen(
            revision = 12,
            analysis = 7,
            today = "2026-12-14",
            known = 2,
            axes = axes(92, 28, earlier = 71 to 40),
            rows =
                listOf(
                    MacroShapeLine(
                        stat = "vitality",
                        label = "Vitality",
                        score = 92,
                        app = MacroStatApps.MACRO,
                        lifts = false,
                        says = "Logged 96% of days",
                        change = MacroScoreChange(12, MacroPeriods.SINCE, MacroSince("2025-10-01", withYear = true)),
                    ),
                    MacroShapeLine(
                        stat = "discipline",
                        label = "Discipline",
                        score = 28,
                        app = MacroStatApps.MACRO,
                        lifts = false,
                        says = "Nutrition 28%",
                        change = MacroScoreChange(-1, MacroPeriods.THIS_MONTH, null),
                    ),
                    MacroShapeLine(
                        stat = "strength",
                        label = "Strength",
                        score = null,
                        app = MacroStatApps.LIFT,
                        lifts = true,
                        says = "Nothing from Stadig Lift yet",
                        change = null,
                    ),
                ),
            earlier = MacroSince("2026-10-01", withYear = false),
        )

    /** Your shape, just set up. */
    val SHAPE_FIRST_DAY =
        MacroShapeScreen(
            revision = 2,
            analysis = 1,
            today = "2026-12-14",
            known = 0,
            axes = axes(null, null),
            rows =
                listOf(
                    MacroShapeLine(
                        stat = "vitality",
                        label = "Vitality",
                        score = null,
                        app = MacroStatApps.MACRO,
                        lifts = false,
                        says = "Nothing from Stadig Macro yet",
                        change = null,
                    ),
                ),
            earlier = null,
        )

    /** All six known, so that none is counted. */
    val SHAPE_WHOLE =
        MacroShapeScreen(
            revision = 12,
            analysis = 7,
            today = "2026-12-14",
            known = null,
            axes = axes(92, 81).map { it.copy(score = it.score ?: 60) },
            rows =
                listOf(
                    MacroShapeLine(
                        stat = "strength",
                        label = "Strength",
                        score = 60,
                        app = MacroStatApps.LIFT,
                        lifts = false,
                        says = "Intermediate",
                        change = MacroScoreChange(0, MacroPeriods.THIS_MONTH, null),
                    ),
                ),
            earlier = null,
        )

    /** A page's topic with two studies, one with no year, and another the rest of the list has. */
    val SOURCES =
        SourcesView(
            topics =
                listOf(
                    SourceTopicView(
                        title = "Calorie targets",
                        summary = "Your maintenance, from what you eat and weigh.",
                        citations =
                            listOf(
                                CitationView(
                                    "Energy at rest",
                                    "Hansen et al.",
                                    "J Nutrition, 2018",
                                    "https://example.org/rest",
                                ),
                                CitationView(
                                    "Guidelines",
                                    "A health body",
                                    "example.org",
                                    "https://example.org/guidelines",
                                ),
                            ),
                    ),
                ),
            others =
                listOf(
                    SourceTopicView(
                        title = "Caffeine",
                        summary = "How long it stays with you.",
                        citations =
                            listOf(
                                CitationView(
                                    "Caffeine and sleep",
                                    "Berg",
                                    "Sleep Rev, 2020",
                                    "https://example.org/sleep",
                                ),
                            ),
                    ),
                ),
        )
}
