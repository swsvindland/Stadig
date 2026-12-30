package dev.svindland.stadig.lift

import dev.svindland.stadig.lift.shared.DayText
import org.junit.Assert.assertEquals
import org.junit.Test
import java.util.Locale

/**
 * A day in the phone's own shape for it, which only the phone can say. That isn't the same on every Android: 17 has no comma after a
 * British weekday, and 12 has one. What's ours to hold is what's in it: the weekday, the day and the month, or the day, the month and the
 * year, and nothing else.
 */
class DayWordsTest {
    private fun written(tag: String): Pair<List<String>, List<String>> {
        val locale = Locale.forLanguageTag(tag)
        val patterns = dayPatterns(locale)
        return words(DayText.day("2026-12-07", patterns, locale)) to words(DayText.date("2026-12-07", patterns, locale))
    }

    private fun words(text: String) = text.split(' ', ',').filter { it.isNotEmpty() }

    @Test
    fun aDayHasItsPartsAndNoOthers() {
        val regions = listOf("GB", "US", "NO", "NZ", "IN", "BE").map { "en-$it" }
        // Whose own calendar isn't the Gregorian one, which the days here are in: no era after the year. Some versions of Android go by
        // the region, and all by the calendar a locale names.
        val otherCalendars = listOf("en-TH", "en-SA", "en-US-u-ca-buddhist")
        for (tag in regions + otherCalendars) {
            val (day, date) = written(tag)
            assertEquals(tag, setOf("Mon", "7", "Dec") to 3, day.toSet() to day.size)
            assertEquals(tag, setOf("7", "Dec", "2026") to 3, date.toSet() to date.size)
        }
    }

    /** With the day first, and with the month. */
    @Test
    fun aDayIsWrittenAsItsRegionDoes() {
        assertEquals(listOf("Mon", "7", "Dec") to listOf("7", "Dec", "2026"), written("en-GB"))
        assertEquals(listOf("Mon", "Dec", "7") to listOf("Dec", "7", "2026"), written("en-US"))
    }
}
