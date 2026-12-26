package dev.svindland.stadig.design

import java.time.Instant
import java.time.ZoneId
import kotlin.test.Test
import kotlin.test.assertEquals

class MomentTest {
    private val oslo = ZoneId.of("Europe/Oslo")

    private fun millis(at: String) = Instant.parse(at).toEpochMilli()

    private fun picked(
        day: String,
        hour: Int,
        minute: Int,
        was: String,
    ) = Instant.ofEpochMilli(momentAt(day, hour, minute, oslo, millis(was))).toString()

    /** A picked day and time are a moment there; one the clocks skip is the hour after it. */
    @Test
    fun aPickedTimeIsAMoment() {
        assertEquals("2026-12-15T17:30:00Z", picked("2026-12-15", 18, 30, was = "2026-12-16T07:12:40Z"))
        assertEquals("2026-03-29T01:30:00Z", picked("2026-03-29", 2, 30, was = "2026-03-28T07:12:40Z"))
    }

    /** OK with nothing picked is no other time: not by the seconds the pickers don't show, nor by an hour where the clocks show it twice. */
    @Test
    fun theSameMinuteIsTheMomentItWas() {
        assertEquals("2026-12-16T07:12:40.250Z", picked("2026-12-16", 8, 12, was = "2026-12-16T07:12:40.250Z"))
        assertEquals("2026-10-25T01:30:05Z", picked("2026-10-25", 2, 30, was = "2026-10-25T01:30:05Z"))
        assertEquals("2026-12-16T07:13:00Z", picked("2026-12-16", 8, 13, was = "2026-12-16T07:12:40Z"))
    }

    /** A minute further on, in the second of the two hours, is in that one. */
    @Test
    fun anHourShownTwiceIsTheOneItWasIn() {
        assertEquals("2026-10-25T01:31:00Z", picked("2026-10-25", 2, 31, was = "2026-10-25T01:30:05Z"))
        assertEquals("2026-10-25T00:31:00Z", picked("2026-10-25", 2, 31, was = "2026-10-25T00:30:05Z"))
    }
}
