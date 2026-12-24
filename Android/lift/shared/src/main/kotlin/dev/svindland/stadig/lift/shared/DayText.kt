package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.design.Strings
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.time.format.TextStyle
import java.util.Locale
import java.util.concurrent.ConcurrentHashMap

/** How the phone writes a day beside its month and in a form, as patterns: only Android can say. */
data class DayPatterns(
    /** "d MMM" or "MMM d". */
    val dayAndMonth: String,
    /** With its weekday, which some regions set off with a comma and some don't: "EEE d MMM", "EEE, d MMM" or "EEE, MMM d". */
    val weekday: String,
    /** With its year: "d MMM y" or "MMM d, y". */
    val date: String,
)

/**
 * Days as the screens write them, in iOS's shapes (Format.day and Format.range). A day comes from Swift as "2026-12-10", already the
 * day it was where it happened, so there is no zone here. The locale is the app's text language with the device's region, which is
 * what puts the month first for American English.
 *
 * iOS names the parts it wants and has the locale order them (a skeleton). Java has no skeletons before 19 and Android does, so the
 * shapes of a day beside its month are handed in ([DayPatterns]; `dayPatterns` in the app).
 */
object DayText {
    /** Made once for each shape and locale: a page of days asks for the same few on every draw. */
    private val formatters = ConcurrentHashMap<Pair<String, Locale>, DateTimeFormatter>()
    private val dates = ConcurrentHashMap<Locale, DateTimeFormatter>()

    /** "Thu 10 Dec" in the United Kingdom, "Thu, 10 Dec" in Norway and "Thu, Dec 10" in the United States. */
    fun day(
        day: String,
        patterns: DayPatterns,
        locale: Locale,
    ): String = format(day, patterns.weekday, locale)

    /** "20 Dec", and "Dec 20" where the month comes first. */
    fun dayAndMonth(
        day: String,
        patterns: DayPatterns,
        locale: Locale,
    ): String = format(day, patterns.dayAndMonth, locale)

    /** A day in a form, with its year: "10 Dec 2026", and "Dec 10, 2026" where the month comes first. */
    fun date(
        day: String,
        patterns: DayPatterns,
        locale: Locale,
    ): String = format(day, patterns.date, locale)

    /** In Java's shape for it, which is "10/12/2026" in some regions on some phones. Only a form's `DayRow` still asks for this one. */
    fun date(
        day: String,
        locale: Locale,
    ): String =
        dates
            .getOrPut(locale) { DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM).withLocale(locale) }
            .format(LocalDate.parse(day))

    /** A moment in a form, where the person is, in the shape [pattern] gives it: "16 Dec 2026, 12:00". */
    fun moment(
        millis: Long,
        zone: ZoneId,
        pattern: String,
        locale: Locale,
    ): String = formatter(pattern, locale).format(Instant.ofEpochMilli(millis).atZone(zone))

    /** The moment a clock there showed that time on that [day]. One the clocks went past in spring is as much later. */
    fun millis(
        day: String,
        hour: Int,
        minute: Int,
        zone: ZoneId,
    ): Long =
        LocalDate
            .parse(day)
            .atTime(hour, minute)
            .atZone(zone)
            .toInstant()
            .toEpochMilli()

    /** A period's last day, "Sun 20". */
    fun until(
        day: String,
        locale: Locale,
    ): String = format(day, "EEE d", locale)

    /** "7 Dec – 13 Dec", and "Dec 7 – Dec 13" where the month comes first. */
    fun range(
        from: String,
        to: String,
        strings: Strings,
        patterns: DayPatterns,
        locale: Locale,
    ): String = strings.get(R.string.day_range, dayAndMonth(from, patterns, locale), dayAndMonth(to, patterns, locale))

    /** "Mon". */
    fun weekday(
        day: String,
        locale: Locale,
    ): String = LocalDate.parse(day).dayOfWeek.getDisplayName(TextStyle.SHORT, locale)

    /** "Monday". */
    fun weekdayName(
        day: String,
        locale: Locale,
    ): String = LocalDate.parse(day).dayOfWeek.getDisplayName(TextStyle.FULL, locale)

    private fun format(
        day: String,
        pattern: String,
        locale: Locale,
    ): String = formatter(pattern, locale).format(LocalDate.parse(day))

    private fun formatter(
        pattern: String,
        locale: Locale,
    ): DateTimeFormatter = formatters.getOrPut(pattern to locale) { DateTimeFormatter.ofPattern(pattern, locale) }
}
