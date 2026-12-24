package dev.svindland.stadig.lift.shared

import java.util.Locale
import kotlin.test.Test
import kotlin.test.assertEquals

/** The check-in's words, iOS's (CheckInView.swift). A hold's and "It hurt" are the session's mobility test's, in the app. */
class CheckInTextTest {
    private val strings = XmlStrings()

    private fun assertWords(vararg words: Pair<Int, String>) =
        assertEquals(words.map { it.second }, words.map { strings.get(it.first) })

    @Test
    fun theHeading() =
        assertWords(
            R.string.check_in_eyebrow to "Body · end of the block",
            R.string.check_in_title to "Check-in",
            R.string.check_in_detail to
                "Take them fresh, the same way every time. Pain during a test means a physio, not more stretching.",
        )

    @Test
    fun whatARatedTestIsAskedFor() {
        assertEquals("Reach", CheckInText.rating("toeTouch", strings))
        assertEquals("Result", CheckInText.rating("overheadReach", strings))
    }

    @Test
    fun theBenchmark() {
        assertWords(
            R.string.check_in_benchmark to "Conditioning benchmark",
            R.string.check_in_benchmark_pick to "Test",
            R.string.check_in_record to "Record it",
            R.string.check_in_benchmark_footer to
                "Every four weeks or so, the same test. A stalled benchmark puts intervals in the post-lift block.",
            R.string.check_in_minutes_spoken to "Minutes",
            R.string.check_in_seconds_spoken to "Seconds",
        )
        val measures = listOf("timeSeconds", "distanceMeters", "floors").map { CheckInText.measure(it, strings) }
        assertEquals(listOf("Time", "Metres", "Floors"), measures)
        assertEquals("8 min", CheckInText.minutes(8, strings))
        assertEquals("32 s", CheckInText.seconds(32, strings))
    }

    /** iOS's `.number`: every decimal that was typed, and the thousands apart. */
    @Test
    fun aValueReadsAsItWasTyped() {
        val written = listOf(5400.0, 5400.5, 12.345, 0.0, null).map { CheckInText.value(it, Locale.US) }
        assertEquals(listOf("5,400", "5,400.5", "12.345", "0", ""), written)
        assertEquals("5.400,5", CheckInText.value(5400.5, Locale.GERMANY))
    }

    /** Swift reads one mark in a number, as a decimal's, so what's in a field that's typed in has no other. */
    @Test
    fun aValueToTypeInHasOnlyItsDecimalMark() {
        val typing = listOf(5400.0, 5400.5, 1_234_567.891, null).map { CheckInText.typing(it, Locale.US) }
        assertEquals(listOf("5400", "5400.5", "1234567.891", ""), typing)
        assertEquals("5400,5", CheckInText.typing(5400.5, Locale.GERMANY))
        // The two are made and kept apart.
        assertEquals("5,400.5", CheckInText.value(5400.5, Locale.US))
    }
}
