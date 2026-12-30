package dev.svindland.stadig.macro.shared

/**
 * Plan, Replan and the list of phases as Swift sends them, for the tests: the goldens' own values (`macro-plan-running.json` and
 * those beside it).
 */
object PlanFixtures {
    // First, since the pages below are made with them.
    private const val BLOCKS =
        "Each cut runs for three training blocks at most, and changes land at the end of every 5 weeks, " +
            "so a block is never cut short. The forecast is redrawn each time."
    private const val RECOVER =
        "A slow gain between cuts lets hunger and training recover before the next one."
    private const val FROM_FORMULA =
        "Maintenance is about 2650 kcal (2050–3250). Targets adjust each week as the estimate sharpens."
    private const val EARLY_READ =
        "Early read: maintenance is still firming up, so the weekly check-ins will move the calories as " +
            "it does."
    private const val GAIN_NEXT =
        "5 weeks of slow gain, then back to cutting. Your calories can't go lower without going under " +
            "your resting burn."
    private val CUTS =
        listOf(
            MacroPhaseChip(label = "Cut", weeks = 15, percent = -0.5, energy = MacroEnergies.DEFICIT),
            MacroPhaseChip(label = "Lean bulk", weeks = 5, percent = 0.25, energy = MacroEnergies.SURPLUS),
            MacroPhaseChip(label = "Cut", weeks = 15, percent = -0.5, energy = MacroEnergies.DEFICIT),
        )

    /** Maintenance with nothing logged. */
    private val FORMULA =
        MacroMaintenance(
            kcal = 2650,
            low = 2050,
            high = 3250,
            label = "Early estimate, still learning",
            sureness = MacroSureness.WIDE,
            basis = MacroBases.FORMULA,
            days = 0,
            bar = MacroRangeBar(low = 0.1, high = 0.9, value = 0.5, formula = 0.5),
        )

    /** The ninth day of the assessment, with an early look. */
    val ASSESSMENT =
        MacroPlanScreen(
            revision = 3,
            analysis = 2,
            place = MacroPlanPlace(kind = MacroPlanPlaces.ASSESSMENT, start = null, end = null, day = 9, of = 21),
            canReplan = false,
            goals = null,
            decision = null,
            check = null,
            next = null,
            phase = null,
            targets = null,
            year = null,
            nextCheckIn = null,
            finishLine = null,
            life = emptyList(),
            assessment =
                MacroAssessment(
                    day = 9,
                    of = 21,
                    fraction = 0.42857142857142855,
                    learned =
                        listOf(
                            "Log what you eat today; nothing needs to change yet.",
                            "Early estimate, still learning: maintenance about 2650 kcal (2050–3250).",
                            "Daily weigh-ins sharpen this fastest: first thing, after the bathroom.",
                        ),
                    own = false,
                ),
            maintenance = FORMULA,
            recommendation =
                MacroOffer(
                    id = id(1),
                    kind = MacroOffers.EARLY,
                    checkIn = null,
                    headline = "A cut at about 0.5% a week.",
                    goals = null,
                    phases = CUTS,
                    arc = "Cuts with a slow gain between them.",
                    reasons =
                        listOf(
                            BLOCKS,
                            RECOVER,
                            FROM_FORMULA,
                        ),
                    confidence = EARLY_READ,
                    givesWay = false,
                ),
        )

    /** The assessment over, and a plan to start. */
    val READY =
        MacroPlanScreen(
            revision = 6,
            analysis = 1,
            place = MacroPlanPlace(kind = MacroPlanPlaces.PLAN, start = null, end = null, day = null, of = null),
            canReplan = false,
            goals = null,
            decision = null,
            check = null,
            next = null,
            phase = null,
            targets = null,
            year = null,
            nextCheckIn = null,
            finishLine = null,
            life = emptyList(),
            assessment =
                MacroAssessment(
                    day = 21,
                    of = 21,
                    fraction = 1.0,
                    learned =
                        listOf(
                            "22 full days logged so far.",
                            "Getting there: maintenance about 2700 kcal (2450–2950).",
                            "Trend: −0.84 kg a week while eating as usual.",
                            "Protein has averaged 117 g a day.",
                        ),
                    own = false,
                ),
            maintenance =
                MacroMaintenance(
                    kcal = 2700,
                    low = 2450,
                    high = 2950,
                    label = "Getting there",
                    sureness = MacroSureness.FAIR,
                    basis = MacroBases.DATA,
                    days = 16,
                    bar = MacroRangeBar(low = 0.1875, high = 0.8125, value = 0.5, formula = 0.5),
                ),
            recommendation =
                MacroOffer(
                    id = id(1),
                    kind = MacroOffers.RECOMMENDED,
                    checkIn = null,
                    headline = "A cut at about 0.5% a week.",
                    goals = null,
                    phases = CUTS,
                    arc = "Cuts with a slow gain between them.",
                    reasons =
                        listOf(
                            BLOCKS,
                            RECOVER,
                            "Maintenance is about 2700 kcal (2450–2950). Targets adjust each week as the estimate sharpens.",
                        ),
                    confidence = null,
                    givesWay = false,
                ),
        )

    /** The Sunday that ends the week a cut was decided in, with Monday's numbers there and the goals changed since it was planned. */
    val RUNNING =
        MacroPlanScreen(
            revision = 5,
            analysis = 3,
            place =
                MacroPlanPlace(
                    kind = MacroPlanPlaces.PHASE,
                    start = "2026-11-16",
                    end = "2026-12-20",
                    day = null,
                    of = null,
                ),
            canReplan = true,
            goals = "Planned for Leaner and Stronger; your goals are now Leaner.",
            decision =
                MacroPlanDecision(
                    plan = id(2),
                    title = "After this week",
                    detail = GAIN_NEXT,
                    keepCutting = true,
                ),
            check = null,
            next = null,
            phase =
                MacroPhaseCard(
                    label = "Cut",
                    week = 5,
                    weeks = 5,
                    percent = -0.05,
                    filled = listOf(1.0, 1.0, 1.0, 1.0, 1.0),
                    labels = listOf(1, 2, 3, 4, 5),
                    sparse = false,
                    next = MacroNextPhase(label = "Lean bulk", day = "2026-12-21"),
                    progress = "6 cm to your finish line",
                ),
            targets =
                MacroTargetsCard(
                    hasPlan = true,
                    kcal = 1760,
                    allMacros = true,
                    protein = 160,
                    carbs = 155,
                    fat = 55,
                    nextWeek = MacroNextWeek(day = "2026-12-21", kcal = 2020, protein = 135, carbs = 235, fat = 60),
                    own = null,
                    note = null,
                    trend =
                        MacroTrend(
                            kind = MacroTrends.CHANGE,
                            change = MacroWeight(text = "-0.45", unit = "kg"),
                            aim = null,
                            verdict = MacroVerdicts.ON_PACE,
                            words = "On pace.",
                        ),
                    reasons =
                        listOf(
                            BLOCKS,
                            RECOVER,
                            FROM_FORMULA,
                        ),
                    confidence = EARLY_READ,
                ),
            year =
                MacroYear(
                    until = "2027-09-26",
                    parts =
                        listOf(
                            MacroYearPart(
                                label = "Cut",
                                now = true,
                                weeks = 5,
                                weight = 5.0,
                                start = "2026-11-16",
                                near = true,
                            ),
                            MacroYearPart(
                                label = "Lean bulk",
                                now = false,
                                weeks = 5,
                                weight = 5.0,
                                start = "2026-12-21",
                                near = true,
                            ),
                            MacroYearPart(
                                label = "Cut",
                                now = false,
                                weeks = 15,
                                weight = 15.0,
                                start = "2027-01-25",
                                near = true,
                            ),
                            MacroYearPart(
                                label = "Lean bulk",
                                now = false,
                                weeks = 5,
                                weight = 5.0,
                                start = "2027-05-10",
                                near = false,
                            ),
                            MacroYearPart(
                                label = "Cut",
                                now = false,
                                weeks = 15,
                                weight = 15.0,
                                start = "2027-06-14",
                                near = false,
                            ),
                        ),
                    arc = "Cuts with a slow gain between them.",
                ),
            nextCheckIn = MacroNextCheckIn(day = "2026-12-27", on = MacroNextCheckIns.WEEK, keepsYours = false),
            finishLine = LifeFixtures.DEFAULT,
            life = emptyList(),
            assessment = null,
            maintenance = FORMULA,
            recommendation = null,
        )

    /** A slow gain on the person's own targets, with a change to it found that leaves them as they are. */
    val OWN =
        MacroPlanScreen(
            revision = 4,
            analysis = 2,
            place =
                MacroPlanPlace(
                    kind = MacroPlanPlaces.PHASE,
                    start = "2026-11-30",
                    end = "2027-02-21",
                    day = null,
                    of = null,
                ),
            canReplan = true,
            goals = null,
            decision = null,
            check =
                MacroOffer(
                    id = id(1),
                    kind = MacroOffers.CHECK,
                    checkIn = WEEK,
                    headline = "Weight is rising faster than planned, so the surplus comes down a little.",
                    goals = null,
                    phases =
                        listOf(
                            MacroPhaseChip(
                                label = "Lean bulk",
                                weeks = 12,
                                percent = 0.18,
                                energy = MacroEnergies.SURPLUS,
                            ),
                        ),
                    arc = null,
                    reasons =
                        listOf(
                            "Weight is rising faster than planned, so the surplus comes down a little.",
                            "Your goal is a leaner look.",
                        ),
                    confidence = "Based on four weeks of logs.",
                    givesWay = false,
                ),
            next = null,
            phase =
                MacroPhaseCard(
                    label = "Lean bulk",
                    week = 3,
                    weeks = 12,
                    percent = 0.25,
                    filled =
                        listOf(
                            1.0,
                            1.0,
                            0.1428571428571428,
                            0.0,
                            0.0,
                            0.0,
                            0.0,
                            0.0,
                            0.0,
                            0.0,
                            0.0,
                            0.0,
                        ),
                    labels = listOf(1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12),
                    sparse = false,
                    next = null,
                    progress = null,
                ),
            targets =
                MacroTargetsCard(
                    hasPlan = true,
                    kcal = 2100,
                    allMacros = true,
                    protein = 180,
                    carbs = 210,
                    fat = 60,
                    nextWeek = null,
                    own =
                        MacroOwnLine(
                            since = "2026-12-08",
                            source = MacroOwnSources.PLAN,
                            kcal = 2830,
                            protein = 145,
                        ),
                    note = null,
                    trend =
                        MacroTrend(
                            kind = MacroTrends.AIMS,
                            change = MacroWeight(text = "+0.68", unit = "kg"),
                            aim = MacroWeight(text = "-0.55", unit = "kg"),
                            verdict = null,
                            words = null,
                        ),
                    reasons =
                        listOf(
                            "Your goal is a leaner look.",
                        ),
                    confidence = "Based on four weeks of logs.",
                ),
            year =
                MacroYear(
                    until = null,
                    parts =
                        listOf(
                            MacroYearPart(
                                label = "Lean bulk",
                                now = true,
                                weeks = 12,
                                weight = 12.0,
                                start = "2026-11-30",
                                near = true,
                            ),
                        ),
                    arc = "Lean by spring.",
                ),
            nextCheckIn = MacroNextCheckIn(day = "2026-12-20", on = MacroNextCheckIns.WEEK, keepsYours = true),
            finishLine = null,
            life = emptyList(),
            assessment = null,
            maintenance =
                MacroMaintenance(
                    kcal = 2700,
                    low = 2100,
                    high = 3300,
                    label = "Early estimate, still learning",
                    sureness = MacroSureness.WIDE,
                    basis = MacroBases.FORMULA,
                    days = 0,
                    bar = MacroRangeBar(low = 0.1, high = 0.9, value = 0.5, formula = 0.5),
                ),
            recommendation = null,
        )

    /** Ill, the day after a plan's last phase. */
    val FINISHED =
        MacroPlanScreen(
            revision = 4,
            analysis = 2,
            place =
                MacroPlanPlace(
                    kind = MacroPlanPlaces.PHASE,
                    start = "2026-11-16",
                    end = "2026-12-13",
                    day = null,
                    of = null,
                ),
            canReplan = true,
            goals = null,
            decision = null,
            check = null,
            next =
                MacroOffer(
                    id = id(1),
                    kind = MacroOffers.FINISHED,
                    checkIn = null,
                    headline = "A cut at about 0.5% a week.",
                    goals = null,
                    phases = CUTS,
                    arc = "Cuts with a slow gain between them.",
                    reasons =
                        listOf(
                            BLOCKS,
                            RECOVER,
                            FROM_FORMULA,
                        ),
                    confidence = EARLY_READ,
                    givesWay = false,
                ),
            phase =
                MacroPhaseCard(
                    label = "Maintenance",
                    week = 4,
                    weeks = 4,
                    percent = null,
                    filled = listOf(1.0, 1.0, 1.0, 1.0),
                    labels = listOf(1, 2, 3, 4),
                    sparse = false,
                    next = null,
                    progress = null,
                ),
            targets =
                MacroTargetsCard(
                    hasPlan = true,
                    kcal = null,
                    allMacros = true,
                    protein = 95,
                    carbs = null,
                    fat = null,
                    nextWeek = null,
                    own = null,
                    note = "Eat what you can: fluids first, some protein if it's easy. A soup day is fine.",
                    trend =
                        MacroTrend(
                            kind = MacroTrends.CHANGE,
                            change = MacroWeight(text = "-0.44", unit = "kg"),
                            aim = null,
                            verdict = MacroVerdicts.OFF_COURSE,
                            words = "Off course.",
                        ),
                    reasons =
                        listOf(
                            "Your goal is a leaner look.",
                        ),
                    confidence = "Based on four weeks of logs.",
                ),
            year = MacroYear(until = null, parts = emptyList(), arc = "Lean by spring."),
            nextCheckIn = MacroNextCheckIn(day = "2026-12-20", on = MacroNextCheckIns.WEEK, keepsYours = false),
            finishLine = null,
            life =
                listOf(
                    MacroLifeRow("00000000-0000-0000-0000-000000000003", MacroLifeKinds.ILLNESS, "Illness", end = null),
                    MacroLifeRow(
                        "00000000-0000-0000-0000-000000000004",
                        MacroLifeKinds.VACATION,
                        "Vacation",
                        end = "2027-01-10",
                    ),
                ),
            assessment = null,
            maintenance = FORMULA,
            recommendation = null,
        )

    /** The sheet turned round with the offer it had. */
    val REPLAN_HELD =
        MacroReplanRequest(held = id(1))

    /** Replan in the second week of a cut. */
    val REPLAN =
        MacroReplanScreen(
            offer =
                MacroOffer(
                    id = id(1),
                    kind = MacroOffers.REPLAN,
                    checkIn = null,
                    headline = "Your cut carries on at about 0.5% a week.",
                    goals = "For Leaner, from today.",
                    phases = CUTS,
                    arc = "Cuts with a slow gain between them.",
                    reasons =
                        listOf(
                            "Counting the weeks you've been cutting, this is block 1 of the cut, so it carries on from there rather than starting over.",
                            BLOCKS,
                            RECOVER,
                            FROM_FORMULA,
                        ),
                    confidence = EARLY_READ,
                    givesWay = false,
                ),
        )

    /** The phases over an offer, asked for. */
    val CHOOSER_REQUEST =
        MacroChooserRequest(over = id(1))

    /** The phases to choose from. */
    val CHOOSER =
        MacroChooserScreen(
            over = id(1),
            own = false,
            kinds =
                listOf(
                    MacroPhaseKind(id = "cut", label = "Cut", recommended = true, asksLength = false),
                    MacroPhaseKind(id = "miniCut", label = "Mini-cut", recommended = false, asksLength = true),
                    MacroPhaseKind(
                        id = "maintenance",
                        label = "Maintenance",
                        recommended = false,
                        asksLength = false,
                    ),
                    MacroPhaseKind(
                        id = "reverseDiet",
                        label = "Reverse diet",
                        recommended = false,
                        asksLength = false,
                    ),
                    MacroPhaseKind(id = "recomp", label = "Recomp", recommended = false, asksLength = false),
                    MacroPhaseKind(
                        id = "leanBulk",
                        label = "Lean bulk",
                        recommended = false,
                        asksLength = false,
                    ),
                ),
            lengths =
                listOf(
                    MacroCutLength(
                        id = "weeks.2",
                        label = "2 weeks",
                        end = "2026-12-27",
                        trip = false,
                        chosen = false,
                    ),
                    MacroCutLength(
                        id = "weeks.3",
                        label = "3 weeks",
                        end = "2027-01-03",
                        trip = false,
                        chosen = false,
                    ),
                    MacroCutLength(
                        id = "weeks.4",
                        label = "4 weeks",
                        end = "2027-01-10",
                        trip = false,
                        chosen = true,
                    ),
                    MacroCutLength(
                        id = "weeks.5",
                        label = "5 weeks",
                        end = "2027-01-17",
                        trip = false,
                        chosen = false,
                    ),
                    MacroCutLength(
                        id = "weeks.6",
                        label = "6 weeks",
                        end = "2027-01-24",
                        trip = false,
                        chosen = false,
                    ),
                ),
        )

    /** With a vacation three weeks out, which a mini-cut can run until. */
    val CHOOSER_TRIP =
        MacroChooserScreen(
            over = id(1),
            own = false,
            kinds =
                listOf(
                    MacroPhaseKind(id = "cut", label = "Cut", recommended = true, asksLength = false),
                    MacroPhaseKind(id = "miniCut", label = "Mini-cut", recommended = false, asksLength = true),
                    MacroPhaseKind(
                        id = "maintenance",
                        label = "Maintenance",
                        recommended = false,
                        asksLength = false,
                    ),
                    MacroPhaseKind(
                        id = "reverseDiet",
                        label = "Reverse diet",
                        recommended = false,
                        asksLength = false,
                    ),
                    MacroPhaseKind(id = "recomp", label = "Recomp", recommended = false, asksLength = false),
                    MacroPhaseKind(
                        id = "leanBulk",
                        label = "Lean bulk",
                        recommended = false,
                        asksLength = false,
                    ),
                ),
            lengths =
                listOf(
                    MacroCutLength(
                        id = "trip",
                        label = "Until your trip · 3 weeks",
                        end = "2027-01-03",
                        trip = true,
                        chosen = true,
                    ),
                    MacroCutLength(
                        id = "weeks.2",
                        label = "2 weeks",
                        end = "2026-12-27",
                        trip = false,
                        chosen = false,
                    ),
                    MacroCutLength(
                        id = "weeks.3",
                        label = "3 weeks",
                        end = "2027-01-03",
                        trip = false,
                        chosen = false,
                    ),
                    MacroCutLength(
                        id = "weeks.4",
                        label = "4 weeks",
                        end = "2027-01-10",
                        trip = false,
                        chosen = false,
                    ),
                    MacroCutLength(
                        id = "weeks.5",
                        label = "5 weeks",
                        end = "2027-01-17",
                        trip = false,
                        chosen = false,
                    ),
                    MacroCutLength(
                        id = "weeks.6",
                        label = "6 weeks",
                        end = "2027-01-24",
                        trip = false,
                        chosen = false,
                    ),
                ),
        )

    /** Four weeks of mini-cut, chosen over an offer. */
    val START_MINI_CUT =
        MacroPlanStart(action = id(4), offer = id(1), choice = "weeks.4")

    private const val WEEK = "3B9F6E2C-8A41-4D7E-F491-1E6A9D4F2C87"

    /** Keep my plan, on the Monday's check-in. */
    val KEEP_PLAN = MacroPlanChange(action = id(4), kind = MacroPlanChanges.KEEP_PLAN, of = WEEK)

    /** "A lot" to "How hungry were you?", on the same. */
    val HUNGRY = MacroWeekAnswer(action = id(4), checkIn = WEEK, question = "hunger", choice = "aLot")

    /** The third week of a cut, on a coach's numbers since the Tuesday, with last week answered and one question of this one's. */
    val CHECK_INS =
        MacroCheckInsScreen(
            revision = 5,
            analysis = 3,
            maintenance =
                MacroMaintenance(
                    kcal = 2650,
                    low = 2050,
                    high = 3250,
                    label = "Early estimate, still learning",
                    sureness = MacroSureness.WIDE,
                    basis = MacroBases.FORMULA,
                    days = 0,
                    bar = MacroRangeBar(low = 0.1, high = 0.9, value = 0.5, formula = 0.5),
                ),
            rows =
                listOf(
                    MacroCheckInRow(
                        id = WEEK,
                        day = "2026-12-14",
                        own = true,
                        kcal = 2100,
                        reason =
                            "Your own targets hold. With maintenance at about 2,600 kcal, the plan would set " +
                                "2,160.",
                        said = null,
                        questions =
                            MacroWeekQuestions(
                                checkIn = WEEK,
                                questions =
                                    listOf(
                                        MacroWeekQuestion(
                                            id = "hunger",
                                            text = "How hungry were you?",
                                            spoken = "How hungry",
                                            choices =
                                                listOf(
                                                    MacroChoice("notReally", "Not really"),
                                                    MacroChoice("some", "Some"),
                                                    MacroChoice("aLot", "A lot"),
                                                    MacroChoice("allTheTime", "All the time"),
                                                ),
                                            chosen = null,
                                        ),
                                        MacroWeekQuestion(
                                            id = "tiredness",
                                            text = "How tired?",
                                            spoken = "How tired",
                                            choices =
                                                listOf(
                                                    MacroChoice("fresh", "Fresh"),
                                                    MacroChoice("fine", "Fine"),
                                                    MacroChoice("tired", "Tired"),
                                                    MacroChoice("wipedOut", "Wiped out"),
                                                ),
                                            chosen = "fine",
                                        ),
                                        MacroWeekQuestion(
                                            id = "keepGoing",
                                            text = "Can you keep going?",
                                            spoken = "Can you keep going",
                                            choices =
                                                listOf(
                                                    MacroChoice("yes", "Yes"),
                                                    MacroChoice("notSure", "Not sure"),
                                                    MacroChoice("no", "No"),
                                                ),
                                            chosen = null,
                                        ),
                                    ),
                            ),
                    ),
                    MacroCheckInRow(
                        id = "3B9F6E2C-8A41-4D7E-8E91-1E6A9D4F2C87",
                        day = "2026-12-08",
                        own = true,
                        kcal = 2100,
                        reason =
                            "Set by you. Each weekly check-in keeps learning your maintenance and leaves these as " +
                                "they are.",
                        said = null,
                        questions = null,
                    ),
                    MacroCheckInRow(
                        id = "3B9F6E2C-8A41-4D7E-8F91-1E6A9D4F2C87",
                        day = "2026-12-07",
                        own = false,
                        kcal = 2200,
                        reason = "",
                        said = "Hunger: A lot · Keep going: Yes",
                        questions = null,
                    ),
                    MacroCheckInRow(
                        id = "3B9F6E2C-8A41-4D7E-8691-1E6A9D4F2C87",
                        day = "2026-11-30",
                        own = false,
                        kcal = 2200,
                        reason = "",
                        said = null,
                        questions = null,
                    ),
                ),
            more = false,
        )

    /** What came of it. */
    val STARTED =
        MacroPlanResult(
            result = MacroPlanResults.SAVED,
            finished = listOf(id(4)),
            status =
                MacroAppStatus(
                    onboarded = true,
                    revision = 3,
                    analysis = 2,
                    today = "2026-12-14",
                    supplements = false,
                ),
        )

    /** An id that's the same in every run, as Swift's fixtures have them. */
    private fun id(number: Int) = "00000000-0000-0000-0000-%012X".format(number)
}
