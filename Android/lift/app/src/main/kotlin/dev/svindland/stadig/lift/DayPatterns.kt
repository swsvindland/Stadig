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
        dayAndMonth = bestPattern(locale, "MMMd"),
        weekday = bestPattern(locale, "EEEMMMd"),
        date = bestPattern(locale, "yMMMd"),
    )

/**
 * The phone's own order for the fields of [skeleton] in [locale]. The days here are the Gregorian calendar's wherever the phone is, and
 * a pattern for another one has an era after the year: "Dec 7, 2026 AD".
 */
fun bestPattern(
    locale: Locale,
    skeleton: String,
): String {
    val gregorian =
        Locale
            .Builder()
            .setLocale(locale)
            .setUnicodeLocaleKeyword("ca", "gregory")
            .build()
    return DateFormat.getBestDateTimePattern(gregorian, skeleton)
}

/** For the app's own words, which are in [textLocale]. */
@Composable
fun dayPatterns(): DayPatterns {
    val locale = textLocale()
    return remember(locale) { dayPatterns(locale) }
}
