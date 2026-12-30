package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.design.Strings
import java.time.ZoneId
import java.util.Locale

/** How the phone writes History's months, days and times, as patterns, which only Android can say; and the zone the times are in. */
data class HistoryPatterns(
    /** "MMMM y". */
    val month: String,
    /** A day to a reader: "EEEE d". */
    val day: String,
    /** By the person's own clock: "HH:mm" or "h:mm a". */
    val time: String,
    val zone: ZoneId,
)

/**
 * The sentences of History and of a finished session in full, assembled from the facts Swift sends, in iOS's words (ProgressTab.swift). A
 * word that stands alone is only a resource, for the screens to look up.
 */
object HistoryText {
    /** Under History's title, and its row on Progress: "42 sessions · 1 activity". */
    fun counts(
        sessions: Int,
        activities: Int,
        strings: Strings,
    ): String =
        joined(
            listOf(
                strings.plural(R.plurals.history_sessions, sessions, sessions),
                strings.plural(R.plurals.history_activities, activities, activities),
            ),
            strings,
        )

    /** Over a month's rows: "December 2026". */
    fun month(
        month: HistoryMonthView,
        patterns: HistoryPatterns,
        locale: Locale,
    ): String = DayText.written(month.month, patterns.month, locale)

    /** Under a row's title: "17:30 · 62 min · 14 sets · Apple Watch", "18:00 · 60 min · effort 7 · Health Connect (Rock Log)". */
    fun row(
        row: HistoryRowView,
        patterns: HistoryPatterns,
        strings: Strings,
        locale: Locale,
    ): String = joined(facts(row, patterns, strings, locale), strings)

    /** All of a row to a screen reader, which hears no abbreviated day: "Thursday 12, Upper A, 17:30, 62 min, 14 sets". */
    fun rowSpoken(
        row: HistoryRowView,
        patterns: HistoryPatterns,
        strings: Strings,
        locale: Locale,
    ): String {
        val day = DayText.written(row.day, patterns.day, locale)
        return (listOf(day, row.title) + facts(row, patterns, strings, locale)).reduce { all, next ->
            strings.get(R.string.onboarding_names_comma, all, next)
        }
    }

    private fun facts(
        row: HistoryRowView,
        patterns: HistoryPatterns,
        strings: Strings,
        locale: Locale,
    ): List<String> =
        listOfNotNull(
            DayText.moment(row.startMillis, patterns.zone, patterns.time, locale),
            strings.get(R.string.history_minutes, row.minutes),
            row.sets?.let { strings.plural(R.plurals.history_sets, it, it) },
            row.effort?.let { strings.get(R.string.history_effort, it) },
            row.device,
            row.source?.let { source(it, strings) },
        )

    /** Not every app has a name there: one that has been taken off the phone since hasn't. */
    private fun source(
        app: String,
        strings: Strings,
    ): String = if (app.isBlank()) strings.get(R.string.health) else strings.get(R.string.history_from_health, app)

    /** Over a session's title: "History · Thu 12 Nov". */
    fun eyebrow(
        day: String,
        strings: Strings,
        patterns: DayPatterns,
        locale: Locale,
    ): String = joined(listOf(strings.get(R.string.history_title), DayText.day(day, patterns, locale)), strings)

    /** What was done of a cardio piece: "Level 8 · 120 floors · 15 min · avg 142 bpm". */
    fun cardio(
        cardio: DetailCardioView,
        strings: Strings,
    ): String {
        val average = cardio.averageBpm?.let { strings.get(R.string.session_detail_average, it) }
        return joined(listOfNotNull(cardio.summary, average), strings)
    }

    /** The sauna: "12.5 min at 80°C", or the minutes alone when nobody read the thermometer. */
    fun heat(
        heat: DetailHeatView,
        strings: Strings,
        locale: Locale,
    ): String {
        val minutes = formatNumber(heat.minutes, 1, locale)
        val temperature = heat.temperature ?: return strings.get(R.string.session_detail_heat, minutes)
        val reading = LiveText.temperature(temperature, heat.fahrenheit, strings)
        return strings.get(R.string.session_detail_heat_at, minutes, reading)
    }

    /** The summary's row to them: "14 work sets across 5 exercises". */
    fun everySet(
        sets: Int,
        exercises: Int,
        strings: Strings,
    ): String =
        strings.get(
            R.string.summary_every_set_line,
            strings.plural(R.plurals.summary_work_sets, sets, sets),
            strings.plural(R.plurals.summary_exercises, exercises, exercises),
        )

    private fun joined(
        parts: List<String>,
        strings: Strings,
    ): String = parts.reduce { all, next -> strings.get(R.string.today_joined, all, next) }
}
