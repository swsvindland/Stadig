package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.design.Strings
import java.time.DateTimeException
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.DateTimeFormatterBuilder
import java.time.format.SignStyle
import java.time.format.TextStyle
import java.time.temporal.ChronoField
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

/** The most digits a year can have in [LocalDate], and more than any that Swift counts to. */
private const val MOST_DIGITS = 10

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

    /** A moment in a form, where the person is, in the shape [pattern] gives it: "16 Dec 2026, 12:00". */
    fun moment(
        millis: Long,
        zone: ZoneId,
        pattern: String,
        locale: Locale,
    ): String = formatter(pattern, locale).format(Instant.ofEpochMilli(millis).atZone(zone))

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

    /** A day in the shape [pattern] gives it, for one that's made of other parts: "December 2026", "Thursday 12". */
    fun written(
        day: String,
        pattern: String,
        locale: Locale,
    ): String = format(day, pattern, locale)

    /** The day of the month alone: "12". */
    fun number(
        day: String,
        locale: Locale,
    ): String = format(day, "d", locale)

    /** "Mon". */
    fun weekday(
        day: String,
        locale: Locale,
    ): String = read(day).dayOfWeek.getDisplayName(TextStyle.SHORT, locale)

    /** "Monday". */
    fun weekdayName(
        day: String,
        locale: Locale,
    ): String = read(day).dayOfWeek.getDisplayName(TextStyle.FULL, locale)

    /**
     * Swift's [day], "2026-12-20". A damaged record's can be in a year of more digits or before the first, which it writes as it is
     * ("506713-02-01", "-5947-12-14") and ISO's own form doesn't take: such a day is drawn, and doesn't stop its page. One past every
     * calendar is the first a phone counts from.
     */
    fun read(day: String): LocalDate =
        try {
            LocalDate.parse(day, anyYear)
        } catch (_: DateTimeException) {
            LocalDate.ofEpochDay(0)
        }

    private val anyYear: DateTimeFormatter =
        DateTimeFormatterBuilder()
            .appendValue(ChronoField.YEAR, 1, MOST_DIGITS, SignStyle.NORMAL)
            .appendPattern("-MM-dd")
            .toFormatter(Locale.ROOT)

    private fun format(
        day: String,
        pattern: String,
        locale: Locale,
    ): String = formatter(pattern, locale).format(read(day))

    private fun formatter(
        pattern: String,
        locale: Locale,
    ): DateTimeFormatter = formatters.getOrPut(pattern to locale) { DateTimeFormatter.ofPattern(pattern, locale) }
}
