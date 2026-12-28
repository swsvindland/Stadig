package dev.svindland.stadig.macro.shared

import java.time.DayOfWeek
import java.time.LocalDate
import java.time.format.TextStyle
import java.time.temporal.WeekFields
import java.util.Locale

/** A month as a calendar lays it out where [Locale] is spoken: its weeks begin on that one's first weekday. Days are "2026-12-14". */
data class MonthOfDays(
    val first: String,
    /** A letter for each weekday, in the weeks' order. */
    val weekdays: List<String>,
    /** Seven to a week, with null for a day of another month. */
    val weeks: List<List<String?>>,
    /** A day of the month before, and of the one after. */
    val previous: String,
    val next: String,
) {
    companion object {
        /** The month that [day] is in. */
        fun of(
            day: String,
            locale: Locale,
        ): MonthOfDays {
            val first = LocalDate.parse(day).withDayOfMonth(1)
            val begins = WeekFields.of(locale).firstDayOfWeek
            val before = (first.dayOfWeek.value - begins.value + DayOfWeek.entries.size) % DayOfWeek.entries.size
            val days = (0L until first.lengthOfMonth()).map { first.plusDays(it).toString() }
            val weeks = (List<String?>(before) { null } + days).chunked(DayOfWeek.entries.size)
            return MonthOfDays(
                first.toString(),
                (0L until DayOfWeek.entries.size).map {
                    begins.plus(it).getDisplayName(TextStyle.NARROW_STANDALONE, locale)
                },
                weeks.map { it + List(DayOfWeek.entries.size - it.size) { null } },
                first.minusMonths(1).toString(),
                first.plusMonths(1).toString(),
            )
        }
    }
}
