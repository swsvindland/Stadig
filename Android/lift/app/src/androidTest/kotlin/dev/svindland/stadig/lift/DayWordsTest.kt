package dev.svindland.stadig.lift

import dev.svindland.stadig.lift.shared.DayText
import org.junit.Assert.assertEquals
import org.junit.Test
import java.util.Locale

/** A day in the phone's own shape for it, which only the phone can say. */
class DayWordsTest {
    @Test
    fun aDayIsWrittenAsItsRegionDoes() {
        val days =
            mapOf(
                "en-GB" to ("Mon 7 Dec" to "7 Dec 2026"),
                "en-NO" to ("Mon, 7 Dec" to "7 Dec 2026"),
                "en-NZ" to ("Mon, 7 Dec" to "7 Dec 2026"),
                "en-IN" to ("Mon, 7 Dec" to "7 Dec 2026"),
                "en-BE" to ("Mon, 7 Dec" to "7 Dec 2026"),
                "en-US" to ("Mon, Dec 7" to "Dec 7, 2026"),
                // Whose own calendar isn't the Gregorian one, which the days here are in: no era after the year. Some versions of
                // Android go by the region, and all by the calendar a locale names.
                "en-TH" to ("Mon, Dec 7" to "Dec 7, 2026"),
                "en-SA" to ("Mon, Dec 7" to "Dec 7, 2026"),
                "en-US-u-ca-buddhist" to ("Mon, Dec 7" to "Dec 7, 2026"),
            )
        for ((tag, words) in days) {
            val locale = Locale.forLanguageTag(tag)
            val patterns = dayPatterns(locale)
            assertEquals(
                tag,
                words,
                DayText.day("2026-12-07", patterns, locale) to DayText.date("2026-12-07", patterns, locale),
            )
        }
    }
}
