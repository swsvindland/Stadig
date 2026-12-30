package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.design.Strings
import dev.svindland.stadig.swift.BridgeJson
import java.time.DayOfWeek
import java.time.LocalDate
import java.time.format.TextStyle
import java.util.Locale

/** What the next session's widget says. */
data class NextSessionWords(
    /** "Next session", or in its place "Deload", "Assessment week 2" or the life mode; null with no session to say it of. */
    val eyebrow: String?,
    val isBadge: Boolean,
    val title: String,
    /** "Today · ~57 min", "Next: Thursday · ~60 min", or what to open the app for. */
    val line: String,
    /** [line] without the minutes, for where there's no room for them. */
    val day: String,
    val week: NextSessionWeek?,
    /** The session's first lifts, by name. */
    val lifts: List<String>,
    /** All but the lifts, as a sentence for TalkBack. */
    val spoken: String,
    /** [line] is what to open the app for, and says more than [title]: before setup, with nothing next, and once the session's day is over. */
    val isToOpen: Boolean,
) {
    /** Whether it's a session's name. If it isn't, it's the app's. */
    val hasSession: Boolean get() = eyebrow != null
}

/** This week's sessions. */
data class NextSessionWeek(
    val label: String,
    /** "1 of 4". */
    val count: String,
    val done: Int,
    val planned: Int,
    /** The next one is today's, so its segment is the one waiting. */
    val today: Boolean,
)

/** The next session's widget in the words of iOS's (LiftTrackWidgets.swift, WidgetSnapshot.swift). */
object NextSessionText {
    /**
     * What the widget says on [today], from the [text] it was last given: the last reading whose day has come, or the first when the clock is
     * behind them all. With nothing to read, or nothing that makes sense, it's as before setup.
     */
    fun words(
        text: String?,
        today: LocalDate,
        strings: Strings,
        locale: Locale,
    ): NextSessionWords {
        val card = text?.let(::card) ?: return nothing(strings.get(R.string.widget_set_up), strings)
        val title = card.title ?: return nothing(strings.get(R.string.widget_todays_plan), strings)
        // As texts they're in the order of their days.
        val day = today.toString()
        return words(card, title, card.readings.lastOrNull { it.from <= day } ?: card.readings.first(), strings, locale)
    }

    /** iOS's sample, for the list a widget is picked from. */
    fun sample(strings: Strings): NextSessionWords {
        val line = strings.get(R.string.widget_sample_line)
        val title = strings.get(R.string.widget_sample_title)
        val eyebrow = strings.get(R.string.today_next_session)
        return NextSessionWords(
            eyebrow = eyebrow,
            isBadge = false,
            title = title,
            line = line,
            day = line,
            week = week(1, SAMPLE_PLANNED, today = false, strings),
            lifts =
                listOf(
                    R.string.widget_sample_lift_1,
                    R.string.widget_sample_lift_2,
                    R.string.widget_sample_lift_3,
                    R.string.widget_sample_lift_4,
                ).map { strings.get(it) },
            spoken = listOf(eyebrow, title, line).joinToString(", "),
            isToOpen = false,
        )
    }

    private fun card(text: String): WidgetCard? =
        try {
            BridgeJson.decodeFromString<WidgetScreen>(text).card
        } catch (_: IllegalArgumentException) {
            // What isn't JSON, isn't a screen, or is one that says two things: all of them are this.
            null
        }

    private fun nothing(
        line: String,
        strings: Strings,
    ): NextSessionWords {
        val title = strings.get(R.string.widget_app)
        return NextSessionWords(
            null,
            isBadge = false,
            title,
            line,
            day = line,
            week = null,
            lifts = emptyList(),
            spoken = "$title, $line",
            isToOpen = true,
        )
    }

    private fun words(
        card: WidgetCard,
        title: String,
        reading: WidgetReading,
        strings: Strings,
        locale: Locale,
    ): NextSessionWords {
        val eyebrow = reading.badge?.let { badge(it, strings) } ?: strings.get(R.string.today_next_session)
        val day = day(reading, strings, locale)
        val isToday = reading.day == WidgetDay.Today
        val week = if (card.planned > 0) week(reading.done, card.planned, isToday, strings) else null
        val about = reading.minutes?.let { strings.get(R.string.plan_minutes_about, it) }
        return NextSessionWords(
            eyebrow = eyebrow,
            isBadge = reading.badge != null,
            title = title,
            line = about?.let { strings.get(R.string.live_joined, day, it) } ?: day,
            day = day,
            week = week,
            lifts = card.exercises,
            spoken =
                listOfNotNull(
                    eyebrow,
                    title,
                    day,
                    reading.minutes?.let { strings.plural(R.plurals.widget_spoken_minutes, it, it) },
                    week?.let { strings.plural(R.plurals.widget_spoken_week, it.planned, it.done, it.planned) },
                ).joinToString(", "),
            isToOpen = reading.day == WidgetDay.Past,
        )
    }

    private fun day(
        reading: WidgetReading,
        strings: Strings,
        locale: Locale,
    ): String =
        when (reading.day) {
            WidgetDay.Today -> {
                strings.get(R.string.plan_session_today)
            }

            WidgetDay.Next -> {
                val weekday = DayOfWeek.of(checkNotNull(reading.weekday)).getDisplayName(TextStyle.FULL, locale)
                strings.get(R.string.widget_next, weekday)
            }

            WidgetDay.UpNext -> {
                strings.get(R.string.widget_up_next)
            }

            WidgetDay.Past -> {
                strings.get(R.string.widget_todays_plan)
            }
        }

    private fun badge(
        badge: WidgetBadge,
        strings: Strings,
    ): String? =
        when (badge.kind) {
            WidgetBadgeKind.Deload -> strings.get(R.string.today_stage_deload)
            WidgetBadgeKind.Assessment -> badge.week?.let { strings.get(R.string.widget_assessment, it) }
            WidgetBadgeKind.Life -> badge.label
        }

    private fun week(
        done: Int,
        planned: Int,
        today: Boolean,
        strings: Strings,
    ) = NextSessionWeek(
        label = strings.get(R.string.plan_this_week),
        count = strings.get(R.string.widget_week_count, done, planned),
        done = done,
        planned = planned,
        today = today,
    )

    private const val SAMPLE_PLANNED = 4
}
