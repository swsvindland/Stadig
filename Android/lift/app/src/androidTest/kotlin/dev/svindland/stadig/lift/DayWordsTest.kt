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
                "en-GB" to "Mon 7 Dec",
                "en-NO" to "Mon 7 Dec",
                "en-NZ" to "Mon 7 Dec",
                "en-IN" to "Mon 7 Dec",
                "en-BE" to "Mon 7 Dec",
                "en-US" to "Mon, Dec 7",
            )
        for ((tag, words) in days) {
            val locale = Locale.forLanguageTag(tag)
            assertEquals(tag, words, DayText.day("2026-12-07", dayAndMonthPattern(locale), locale))
        }
    }
}
