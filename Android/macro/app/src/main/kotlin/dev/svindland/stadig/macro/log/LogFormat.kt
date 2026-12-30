package dev.svindland.stadig.macro.log

import android.text.format.DateFormat
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.remember
import dev.svindland.stadig.design.Strings
import dev.svindland.stadig.design.clockHas24Hours
import dev.svindland.stadig.design.dayNumber
import dev.svindland.stadig.design.numberLocale
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.macro.shared.LogText
import dev.svindland.stadig.macro.shared.MacroMoment
import dev.svindland.stadig.macro.shared.MacroRelativeDay
import dev.svindland.stadig.macro.shortDate
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale

/** What the Log tab writes with: its words, and how this phone has numbers, days and the time. */
@Immutable
internal class LogFormat(
    val strings: Strings,
    val numbers: Locale,
    val words: Locale,
    hours24: Boolean,
) {
    private val time = pattern(if (hours24) "Hm" else "hm")
    private val hour = pattern(if (hours24) "H" else "h")
    private val month = pattern("yMMMM")
    private val moment = pattern(if (hours24) "yMMMdHm" else "yMMMdhm")
    private val weekdayAndTime = pattern(if (hours24) "EHm" else "Ehm")

    /** "12:30", or "12:30 PM". */
    fun time(millis: Long): String = whole(time.format(here(millis)))

    /** "12:30 PM", or "Mon 12:30 PM" for a time on another day than the one it's said on. */
    fun onItsDay(at: MacroMoment): String =
        if (at.onToday) time(at.millis) else whole(weekdayAndTime.format(here(at.millis)))

    /** "12", or "12 PM". */
    fun hour(millis: Long): String = whole(hour.format(here(millis)))

    /** "Dec 14, 2026, 12:30 PM": a day and its time, for a row that picks both. */
    fun moment(millis: Long): String = whole(moment.format(here(millis)))

    /** "December 2026", for a [day] of it. */
    fun month(day: String): String = month.format(LocalDate.parse(day))

    /** "14". */
    fun dayOfMonth(day: String): String = dayNumber(LocalDate.parse(day), words)

    /** "Mon, Dec 14". */
    fun day(millis: Long): String = shortDate(here(millis).toLocalDate().toString(), words)

    /** The hour itself, 0 to 23, which is what iOS names its buttons by. */
    fun hourOfDay(millis: Long): Int = here(millis).hour

    /** "yesterday", or "Sat, Dec 12", within a sentence. */
    fun relative(day: MacroRelativeDay): String = LogText.relative(day, strings) { shortDate(it.toString(), words) }

    /** Never broken over two lines, as "12:30" and "PM". */
    private fun whole(time: String) = time.replace(' ', '\u00A0')

    private fun here(millis: Long) = Instant.ofEpochMilli(millis).atZone(ZoneId.systemDefault())

    private fun pattern(skeleton: String) =
        DateTimeFormatter.ofPattern(DateFormat.getBestDateTimePattern(words, skeleton), words)
}

@Composable
internal fun logFormat(): LogFormat {
    val strings = strings()
    val numbers = numberLocale()
    val words = textLocale()
    val hours24 = clockHas24Hours()
    return remember(strings, numbers, words, hours24) { LogFormat(strings, numbers, words, hours24) }
}
