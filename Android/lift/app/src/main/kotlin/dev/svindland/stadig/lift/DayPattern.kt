package dev.svindland.stadig.lift

import android.text.format.DateFormat
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import dev.svindland.stadig.design.textLocale
import java.util.Locale

/**
 * How the phone writes a day beside its month in [locale], "d MMM" or "MMM d": what DayText and the words that name a day take. Only
 * Android has it, so it's handed to them.
 */
fun dayAndMonthPattern(locale: Locale): String = DateFormat.getBestDateTimePattern(locale, "MMMd")

/** For the app's own words, which are in [textLocale]. */
@Composable
fun dayAndMonthPattern(): String {
    val locale = textLocale()
    return remember(locale) { dayAndMonthPattern(locale) }
}
