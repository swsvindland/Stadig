package dev.svindland.stadig.macro.shared

import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.time.format.TextStyle
import java.util.Locale
import java.util.concurrent.ConcurrentHashMap

/** How the phone writes a day beside its month, as patterns: only Android can say. `dayPatterns` in the app has them. */
data class DayPatterns(
    /** "d MMM" or "MMM d". */
    val dayAndMonth: String,
    /** "EEE d MMM" or "EEE, MMM d". */
    val weekdayAndDay: String,
)

/**
 * Days as a page writes them, in iOS's shapes (Format.day). A day comes from Swift as "2026-12-10", already the day it was where it
 * happened, so there is no zone here. The locale is the text's (`textLocale()`), whose region puts the month first or the day.
 */
object DayText {
    /** Made once for each shape and locale: a page asks for the same few on every draw. */
    private val formatters = ConcurrentHashMap<Pair<String, Locale>, DateTimeFormatter>()

    /** "Dec 20" in the United States, and "20 Dec" where the day comes first. */
    fun dayAndMonth(
        day: String,
        patterns: DayPatterns,
        locale: Locale,
    ): String = written(day, patterns.dayAndMonth, locale)

    /** "Sun, Dec 20" in the United States, and "Sun 20 Dec" where the day comes first. */
    fun weekdayAndDay(
        day: String,
        patterns: DayPatterns,
        locale: Locale,
    ): String = written(day, patterns.weekdayAndDay, locale)

    private fun written(
        day: String,
        pattern: String,
        locale: Locale,
    ): String =
        formatters
            .getOrPut(pattern to locale) { DateTimeFormatter.ofPattern(pattern, locale) }
            .format(LocalDate.parse(day))

    /** "Monday". */
    fun weekday(
        day: String,
        locale: Locale,
    ): String = LocalDate.parse(day).dayOfWeek.getDisplayName(TextStyle.FULL_STANDALONE, locale)

    /** "February". */
    fun month(
        day: String,
        locale: Locale,
    ): String = LocalDate.parse(day).month.getDisplayName(TextStyle.FULL_STANDALONE, locale)
}
