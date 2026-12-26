package dev.svindland.stadig.macro.logger

import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.remember
import dev.svindland.stadig.design.Strings
import dev.svindland.stadig.macro.log.LogFormat
import dev.svindland.stadig.macro.log.logFormat
import dev.svindland.stadig.macro.shared.LoggerClock
import dev.svindland.stadig.macro.shared.MacroRelativeDay
import dev.svindland.stadig.macro.shortDate
import java.time.LocalDate
import java.time.format.TextStyle
import java.util.Locale

/** What the logger writes with: the Log tab's words, numbers and times. */
@Immutable
internal class LoggerFormat(
    private val log: LogFormat,
) {
    val strings: Strings get() = log.strings
    val numbers: Locale get() = log.numbers

    val clock =
        LoggerClock(
            time = log::time,
            date = { shortDate(it.toString(), log.words) },
            weekday = { it.dayOfWeek.getDisplayName(TextStyle.SHORT, log.words) },
        )

    /** "Saturday": a day with no usual times is said by its name. */
    fun weekday(day: MacroRelativeDay): String =
        LocalDate.parse(day.day).dayOfWeek.getDisplayName(TextStyle.FULL_STANDALONE, log.words)
}

@Composable
internal fun loggerFormat(): LoggerFormat {
    val log = logFormat()
    return remember(log) { LoggerFormat(log) }
}
