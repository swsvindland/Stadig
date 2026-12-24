package dev.svindland.stadig.lift

import android.text.format.DateFormat
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.lift.shared.DayPatterns
import java.util.Locale

/** How the phone writes a day beside its month in [locale]: what DayText and the words that name a day take. */
fun dayPatterns(locale: Locale): DayPatterns =
    DayPatterns(
        dayAndMonth = DateFormat.getBestDateTimePattern(locale, "MMMd"),
        weekday = DateFormat.getBestDateTimePattern(locale, "EEEMMMd"),
        date = DateFormat.getBestDateTimePattern(locale, "yMMMd"),
    )

/** For the app's own words, which are in [textLocale]. */
@Composable
fun dayPatterns(): DayPatterns {
    val locale = textLocale()
    return remember(locale) { dayPatterns(locale) }
}
