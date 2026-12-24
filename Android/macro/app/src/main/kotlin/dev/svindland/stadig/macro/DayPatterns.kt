package dev.svindland.stadig.macro

import android.text.format.DateFormat
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.macro.shared.DayPatterns
import java.util.Locale

/**
 * How the phone writes a day beside its month in [locale]: what DayText and the words that name a day take. The days are the Gregorian
 * calendar's, whichever one the region goes by: Android would order another's parts, and name its era.
 */
fun dayPatterns(locale: Locale): DayPatterns {
    val gregorian =
        Locale
            .Builder()
            .setLocale(locale)
            .setUnicodeLocaleKeyword("ca", "gregory")
            .build()
    return DayPatterns(
        dayAndMonth = DateFormat.getBestDateTimePattern(gregorian, "MMMd"),
        weekdayAndDay = DateFormat.getBestDateTimePattern(gregorian, "EEEMMMd"),
    )
}

/** For the app's own words, which are in [textLocale]. */
@Composable
fun dayPatterns(): DayPatterns {
    val locale = textLocale()
    return remember(locale) { dayPatterns(locale) }
}
