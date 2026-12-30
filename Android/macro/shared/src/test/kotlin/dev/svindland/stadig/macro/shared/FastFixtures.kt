package dev.svindland.stadig.macro.shared

import kotlinx.serialization.Serializable

/** A fast's page and the taps on it, as Swift sends and reads them, for the tests: the goldens' own values (`macro-fast-*.json`). */
object FastFixtures {
    /** The fast the taps are on, and the one that runs. */
    val FAST = TrackerFixtures.id(30)

    private const val CAVEAT =
        "The hours are typical, not exact: a big or carb-heavy last meal pushes them later, and training, a low-carb " +
            "diet or being lean brings them earlier. Autophagy timed to the hour comes from mice; nobody can say at " +
            "which hour it rises in people."

    private const val SALT =
        "Past a day, sodium, potassium and magnesium matter: water with a pinch of salt helps, and dizziness on " +
            "standing is the sign you need more."

    private fun phases(vararg states: String) =
        listOf(
            MacroFastPhase(
                phase = 0,
                title = "Digesting",
                hours = "0–4 h",
                detail =
                    "Blood sugar and insulin rise with the meal and settle over 2–4 hours; a big or fatty meal takes " +
                        "longer.",
                state = states[0],
            ),
            MacroFastPhase(
                phase = 1,
                title = "Insulin low",
                hours = "4–12 h",
                detail =
                    "Insulin is low and the liver's glycogen keeps blood sugar steady. Fat burning picks up as the " +
                        "hours pass. Most overnight fasts end here.",
                state = states[1],
            ),
            MacroFastPhase(
                phase = 2,
                title = "Fat burning",
                hours = "12–24 h",
                detail =
                    "Fat is now the main fuel. The liver's glycogen runs low by about a day in, and ketones start to " +
                        "rise: sooner after training or a low-carb meal.",
                state = states[2],
            ),
            MacroFastPhase(
                phase = 3,
                title = "Ketosis",
                hours = "1–3 days",
                detail =
                    "The liver makes ketones and new glucose. Growth hormone rises several-fold, metabolic rate " +
                        "holds or rises slightly, and hunger usually peaks on day 2, then eases. Sodium, potassium " +
                        "and magnesium matter now.",
                state = states[3],
            ),
            MacroFastPhase(
                phase = 4,
                title = "Deep ketosis",
                hours = "3 days +",
                detail =
                    "Ketones keep climbing and the brain runs more on them, so protein breakdown slows. Past 5 days, " +
                        "breaking the fast needs care, best with a doctor.",
                state = states[4],
            ),
        )

    private val ALL_AHEAD = phases(*Array(5) { MacroFastPhases.AHEAD })

    /** One that reached its goal, and one that didn't. */
    val PAST =
        listOf(
            MacroPastFast(
                id = TrackerFixtures.id(31),
                lasted = MacroDuration(days = null, hours = 16, minutes = 5),
                goal = MacroGoal(16, days = null),
                start = MacroMoment(1_797_035_400_000, onToday = false),
                day = "2026-12-11",
                reached = true,
            ),
            MacroPastFast(
                id = TrackerFixtures.id(32),
                lasted = MacroDuration(days = null, hours = 11, minutes = null),
                goal = MacroGoal(16, days = null),
                start = MacroMoment(1_796_864_400_000, onToday = false),
                day = "2026-12-09",
                reached = false,
            ),
        )

    /** Monday at 09:00, as it opens after a dinner at eight for somebody who weighs too little to be offered more than a day. */
    val NEW =
        MacroFastScreen(
            today = "2026-12-14",
            revision = 3,
            analysis = 2,
            asksAgainMillis = 1_797_296_400_001,
            new =
                MacroNewFast(
                    draft = MacroFastDraft(16, fromLastMeal = true, startMillis = 1_797_256_800_000, read = false),
                    goal = MacroGoal(16, days = null),
                    chips = listOf(13, 16, 18, 24).map { MacroGoal(it, days = null) },
                    less = 15,
                    more = 17,
                    hasMeal = true,
                    start = MacroMoment(1_797_210_000_000, onToday = false),
                    earliestMillis = 1_797_210_000_000,
                    notes = emptyList(),
                    salt = null,
                    caution =
                        "Fasting isn't for everyone. Ask a doctor first if you have diabetes or take medicine for " +
                            "it, are pregnant or breastfeeding, are under 18 or underweight, or have had an eating " +
                            "disorder.",
                    canStart = true,
                ),
            running = null,
            block = "Fasts over a day aren't offered at a BMI of 17.9: there's too little in reserve.",
            safety = null,
            phases = ALL_AHEAD,
            caveat = CAVEAT,
            past = PAST,
        )

    /** One of four days in a lean bulk, from a start picked by hand, before the notes are read. */
    val LONG =
        NEW.copy(
            new =
                MacroNewFast(
                    draft = MacroFastDraft(96, fromLastMeal = false, startMillis = 1_797_221_700_000, read = false),
                    goal = MacroGoal(96, days = 4),
                    chips =
                        listOf(13, 16, 18, 24, 36).map { MacroGoal(it, days = null) } +
                            listOf(MacroGoal(48, days = 2), MacroGoal(72, days = 3)),
                    less = 84,
                    more = 108,
                    hasMeal = true,
                    start = MacroMoment(1_797_221_700_000, onToday = false),
                    earliestMillis = 1_797_210_000_000,
                    notes =
                        listOf(
                            "Fasts over 3 days are best done with a doctor who knows: they can check your minerals " +
                                "and medicines.",
                            "A fast this long works against the lean bulk: a day without protein is a day without " +
                                "building.",
                        ),
                    salt = SALT,
                    caution = null,
                    canStart = false,
                ),
            block = null,
            safety =
                MacroFastSafety(
                    whoShouldnt =
                        listOf(
                            "Diabetes treated with insulin or a sulfonylurea (gliclazide, glipizide): blood sugar " +
                                "can fall dangerously.",
                            "An SGLT2 inhibitor (empagliflozin, dapagliflozin): fasting can bring on ketoacidosis.",
                            "Pregnancy or breastfeeding.",
                            "An eating disorder, now or in the past.",
                            "Under 18, or underweight.",
                            "Gout, or medicines for blood pressure or the heart: ask your doctor first.",
                        ),
                    stop =
                        "Stop and eat if you're dizzy or faint on standing, heart racing or skipping, confused, or " +
                            "unusually weak, vomiting, or unable to keep water down.",
                ),
            past = emptyList(),
        )

    /** Forty hours into one of two days. */
    val RUNNING =
        NEW.copy(
            asksAgainMillis = 1_797_256_860_000,
            new = null,
            running =
                MacroRunningFast(
                    id = FAST,
                    lasted = MacroDuration(days = null, hours = 40, minutes = null),
                    fraction = 0.8333333333333334,
                    goal = MacroGoal(48, days = 2),
                    toGo = MacroDuration(days = null, hours = 8, minutes = null),
                    less = 36,
                    more = 60,
                    start = MacroMoment(1_797_112_800_000, onToday = false),
                    earliestMillis = 1_797_112_800_000,
                    breaking =
                        "Break it with something small and easy (eggs, yogurt, soup), then an ordinary meal a couple " +
                            "of hours later.",
                    salt = SALT,
                ),
            block = null,
            phases =
                phases(
                    MacroFastPhases.PASSED,
                    MacroFastPhases.PASSED,
                    MacroFastPhases.PASSED,
                    MacroFastPhases.NOW,
                    MacroFastPhases.AHEAD,
                ),
        )

    /** One of each tap. */
    internal val REQUESTS =
        MacroFastRequests(
            page = MacroFastRequest(MacroFastDraft(18, fromLastMeal = true, startMillis = null, read = false)),
            start =
                MacroFastStart(
                    action = TrackerFixtures.ACTION,
                    draft = MacroFastDraft(36, fromLastMeal = false, startMillis = 1_797_221_700_000, read = true),
                    atMillis = 1_797_256_800_000,
                ),
            end = MacroFastEnd(TrackerFixtures.ACTION, FAST, atMillis = 1_797_256_800_000),
            goal = MacroFastEdit(TrackerFixtures.ACTION, FAST, MacroFastEdits.GOAL, goalHours = 18, startMillis = null),
            begin =
                MacroFastEdit(
                    TrackerFixtures.ACTION,
                    FAST,
                    MacroFastEdits.START,
                    goalHours = null,
                    startMillis = 1_797_211_800_000,
                ),
            read =
                MacroFastEdit(
                    TrackerFixtures.ACTION,
                    id = null,
                    kind = MacroFastEdits.READ,
                    goalHours = null,
                    startMillis = null,
                ),
            delete = MacroFastDelete(TrackerFixtures.ACTION, FAST),
        )
}

/** The taps on a fast's page, which are in one file (`macro-fast-requests.json`). */
@Serializable
internal data class MacroFastRequests(
    val page: MacroFastRequest,
    val start: MacroFastStart,
    val end: MacroFastEnd,
    val goal: MacroFastEdit,
    val begin: MacroFastEdit,
    val read: MacroFastEdit,
    val delete: MacroFastDelete,
)
