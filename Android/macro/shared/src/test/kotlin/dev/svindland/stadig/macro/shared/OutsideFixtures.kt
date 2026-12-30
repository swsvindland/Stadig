package dev.svindland.stadig.macro.shared

import kotlinx.serialization.Serializable

/** What shows outside the window and which reminders there are, as Swift sends them, for the tests: the goldens' own values. */
object OutsideFixtures {
    /** Seven in the morning of Monday, December 14, 2026 in New York, and the hours of that day. */
    private const val SEVEN = 1_797_249_600_000

    private fun hour(hour: Int) = SEVEN + (hour - 7) * 3_600_000L

    private fun dose(
        supplement: Int,
        dose: Int,
        name: String,
        count: Double,
        unit: String,
    ) = MacroReminderDose(TrackerFixtures.id(supplement), TrackerFixtures.id(dose), name, MacroServing(count, unit))

    private fun reminder(
        day: String,
        time: String,
        minutes: Int,
        untilMinutes: Int,
        title: String,
        dose: MacroReminderDose,
    ) = MacroDoseReminder("dose-$day-$time", day, minutes, untilMinutes, title, listOf(dose), time)

    private val fastId = TrackerFixtures.id(40)

    private fun left(
        fromMillis: Long? = null,
        eaten: Int = 0,
        counted: String = "eaten",
        share: Double = 0.0,
        grams: List<Int> = listOf(180, 210, 60),
    ) = MacroLeftReading(
        fromMillis = fromMillis,
        kind = "left",
        kcal = 2_100 - eaten,
        target = 2_100,
        eaten = eaten,
        fraction = share,
        counted = counted,
        macros =
            listOf(
                MacroLeftMacro("protein", "left", grams[0], share / 2),
                MacroLeftMacro("carbs", "left", grams[1], share),
                MacroLeftMacro("fat", "left", grams[2], share / 2),
            ),
        badge = "Your targets",
        weighed = false,
    )

    private fun dinner(
        fromMillis: Long?,
        counted: String,
    ) = left(fromMillis, eaten = 1_050, counted, share = 0.5, grams = listOf(135, 105, 45))

    private fun fasting(
        fromHour: Int,
        phase: String,
        symbol: String,
    ) = MacroFastReading(
        fromMillis = hour(fromHour),
        untilMillis = null,
        kind = "fasting",
        countsFromMillis = hour(-7),
        towardMillis = hour(29),
        goalHours = 36,
        phase = phase,
        symbol = symbol,
    )

    /**
     * Doses at three times of the day and one on the next, a fast of 36 hours in its 14th, dinner logged for seven, and a coach's targets
     * (`macro-outside.json`).
     */
    val MORNING =
        MacroOutside(
            revision = 3,
            reminders =
                MacroReminders(
                    doses =
                        listOf(
                            reminder(
                                "2026-12-14",
                                "morning",
                                480,
                                750,
                                "Morning supplements",
                                dose(1, 11, "Fish oil", 2.0, "softgels"),
                            ),
                            reminder(
                                "2026-12-14",
                                "midday",
                                750,
                                900,
                                "Midday supplements",
                                dose(2, 21, "Vitamin D 2.5", 0.5, "tablet"),
                            ),
                            reminder(
                                "2026-12-14",
                                "evening",
                                1_140,
                                1_350,
                                "Evening supplements",
                                dose(1, 12, "Fish oil", 1.0, "softgel"),
                            ),
                            reminder(
                                "2026-12-15",
                                "morning",
                                480,
                                750,
                                "Morning supplements",
                                dose(2, 22, "Vitamin D 2.5", 0.5, "tablet"),
                            ),
                        ),
                    fast =
                        listOf(
                            MacroFastReminder(
                                id = "fast-$fastId-1-${hour(17) / 1_000}",
                                fast = fastId,
                                hour = "phase-24",
                                atMillis = hour(17),
                                untilMillis = hour(19),
                                title = "24 h in: ketosis",
                                text =
                                    "Past a day, sodium, potassium and magnesium matter: water with a pinch of salt " +
                                        "helps, and dizziness on standing is the sign you need more.",
                            ),
                        ),
                    open = listOf("dose-2026-12-14-morning", "dose-2026-12-14-midday", "dose-2026-12-14-evening"),
                ),
            fast =
                MacroFastNotice(
                    id = fastId,
                    overMillis = hour(19),
                    faces =
                        listOf(
                            MacroFastFace(hour(7), hour(-7), hour(29), "Fat burning", "Ketosis", hour(17)),
                            MacroFastFace(hour(17), hour(-7), hour(29), "Ketosis", "Deep ketosis", hour(65)),
                        ),
                ),
            widgets =
                MacroWidgetReadings(
                    today = MacroLeftDay("2026-12-14", listOf(dinner(null, "logged"), dinner(hour(19), "eaten"))),
                    tomorrow = MacroLeftDay("2026-12-15", listOf(left())),
                    after = left(),
                    fast =
                        listOf(
                            fasting(7, "Fat burning", "flame"),
                            fasting(17, "Ketosis", "bolt.heart"),
                            MacroFastReading(
                                fromMillis = hour(19),
                                untilMillis = null,
                                kind = "since",
                                countsFromMillis = hour(19),
                                towardMillis = hour(24),
                                goalHours = null,
                                phase = null,
                                symbol = "fork.knife",
                            ),
                        ),
                    tracksMealTiming = true,
                ),
        )

    private val nothing =
        MacroLeftReading(
            fromMillis = null,
            kind = "eaten",
            kcal = 0,
            target = null,
            eaten = 0,
            fraction = null,
            counted = "eaten",
            macros = listOf(MacroLeftMacro("protein", "eaten", 0, null)),
            badge = null,
            weighed = false,
        )

    /** Before setup (`macro-outside-empty.json`). */
    val EMPTY =
        MacroOutside(
            revision = 0,
            reminders = MacroReminders(doses = emptyList(), fast = emptyList(), open = emptyList()),
            fast = null,
            widgets =
                MacroWidgetReadings(
                    today = MacroLeftDay("2026-12-14", listOf(nothing)),
                    tomorrow = MacroLeftDay("2026-12-15", listOf(nothing)),
                    after = nothing,
                    fast = emptyList(),
                    tracksMealTiming = false,
                ),
        )

    /** The last of a fast with no meal before it to count from after (`macro-fast-reading-last.json`). */
    val LAST_READING = fasting(17, "Ketosis", "bolt.heart").copy(untilMillis = hour(41))

    /** Reminded of doses at two times of day and not of fasts (`macro-reminder-settings.json`). */
    val SETTINGS =
        MacroReminderSettings(
            revision = 3,
            on = true,
            times =
                listOf(
                    MacroReminderTime("morning", "Morning", "sunrise", 480),
                    MacroReminderTime("bedtime", "Bedtime", "moon.zzz", 1_410),
                ),
            fastAlerts = false,
            tracksMealTiming = true,
        )

    /** What Settings asks for of them (`macro-reminder-requests.json`). */
    val CHANGES =
        MacroReminderRequests(
            doses = change("reminders", on = true),
            fast = change("fastAlerts", on = false),
            time = change("doseTime", time = "bedtime", minutes = 1_410),
        )

    private fun change(
        kind: String,
        on: Boolean? = null,
        time: String? = null,
        minutes: Int? = null,
    ) = MacroReminderChange(TrackerFixtures.ACTION, kind, on, time, minutes)
}

/** `macro-reminder-requests.json`. */
@Serializable
data class MacroReminderRequests(
    val doses: MacroReminderChange,
    val fast: MacroReminderChange,
    val time: MacroReminderChange,
)
