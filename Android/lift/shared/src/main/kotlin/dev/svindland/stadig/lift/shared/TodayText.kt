package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.design.Strings
import java.time.LocalDate
import java.time.format.TextStyle
import java.util.Locale

/**
 * The sentences Today assembles from facts Swift decides, in iOS's words (`HeroLine` and `dayNote` in TodayView.swift):
 * the facts are numbers, names and a stage, so there is nothing to calculate here, only words to put in order.
 */
object TodayText {
    /** "Session 2 of 4 · Block week 2", "Next session · Assessment · Check-in". */
    fun eyebrow(
        session: TodaySession,
        strings: Strings,
    ): String {
        val parts = mutableListOf<String>()
        val index = session.sessionIndex
        parts +=
            if (index !=
                null
            ) {
                strings.get(R.string.today_session_of, index, session.sessionCount)
            } else {
                strings.get(R.string.today_next_session)
            }
        when (session.stage) {
            "assessment" -> parts += strings.get(R.string.today_stage_assessment)
            "deload" -> parts += strings.get(R.string.today_stage_deload)
            "week" -> session.blockWeek?.let { parts += strings.get(R.string.today_stage_week, it) }
        }
        if (session.checkIn) parts += strings.get(R.string.today_check_in)
        return joined(parts, strings)
    }

    /**
     * "Squat, bench press, row and 3 more · 19 sets · +9 min mobility · 10 min sauna": the lifts by name with the first
     * letter capitalised, the sets where there are any, then what is offered after the hour (Swift sends each only when
     * there is one).
     */
    fun contents(
        session: TodaySession,
        strings: Strings,
        locale: Locale,
    ): String {
        var line =
            if (session.liftNames.isEmpty()) {
                strings.plural(R.plurals.today_exercises, session.exerciseCount, session.exerciseCount)
            } else {
                val names = session.liftNames.joinToString(", ").replaceFirstChar { it.uppercase(locale) }
                if (session.moreLifts >
                    0
                ) {
                    strings.plural(R.plurals.today_and_more, session.moreLifts, names, session.moreLifts)
                } else {
                    names
                }
            }
        if (session.sets >
            0
        ) {
            line = joined(listOf(line, strings.plural(R.plurals.today_sets, session.sets, session.sets)), strings)
        }
        val after = mutableListOf<String>()
        session.mobilityMinutes?.let { after += strings.get(R.string.today_mobility, it) }
        session.heatName?.let { name ->
            after += session.heatMinutes?.let { strings.get(R.string.today_heat_minutes, it, name) } ?: name
        }
        return joined(listOf(line) + after, strings)
    }

    /** "Rest day. Next planned: Thursday. Train today if you like; the plan just moves along.", or the plan's own note. */
    fun note(
        note: TodayNote,
        strings: Strings,
        locale: Locale,
    ): String =
        when (note.kind) {
            "restDay" -> {
                note.nextDay?.let { day ->
                    strings.get(
                        R.string.today_note_rest_day,
                        LocalDate.parse(day).dayOfWeek.getDisplayName(TextStyle.FULL, locale),
                    )
                } ?: strings.get(R.string.today_note_rest_day_no_day)
            }

            "nothingExpected" -> {
                strings.get(R.string.today_note_nothing_expected)
            }

            else -> {
                note.text.orEmpty()
            }
        }

    /** What the week strip says to a screen reader: "trained Monday, Tuesday; planned Thursday", or "Nothing planned". */
    fun weekSummary(
        week: List<WeekDayView>,
        strings: Strings,
        locale: Locale,
    ): String {
        fun names(days: List<WeekDayView>) =
            days
                .map { LocalDate.parse(it.day).dayOfWeek.getDisplayName(TextStyle.FULL, locale) }
                .reduce { all, next -> strings.get(R.string.onboarding_names_comma, all, next) }

        val parts = mutableListOf<String>()
        week.filter { it.trained }.takeIf { it.isNotEmpty() }?.let {
            parts +=
                strings.get(R.string.today_week_trained, names(it))
        }
        week.filter { it.planned }.takeIf { it.isNotEmpty() }?.let {
            parts +=
                strings.get(R.string.today_week_planned, names(it))
        }
        return if (parts.isEmpty()) {
            strings.get(R.string.today_week_nothing)
        } else {
            parts.reduce {
                all,
                next,
                ->
                strings.get(R.string.today_week_joined, all, next)
            }
        }
    }

    private fun joined(
        parts: List<String>,
        strings: Strings,
    ): String = parts.reduce { all, next -> strings.get(R.string.today_joined, all, next) }
}
