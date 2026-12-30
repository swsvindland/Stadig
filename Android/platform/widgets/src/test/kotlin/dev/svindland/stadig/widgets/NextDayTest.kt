package dev.svindland.stadig.widgets

import org.junit.Test
import java.time.Instant
import java.time.ZoneId
import kotlin.test.assertEquals

class NextDayTest {
    private fun next(
        now: String,
        zone: String,
    ) = Instant.ofEpochMilli(nextDay(Instant.parse(now).toEpochMilli(), ZoneId.of(zone))).toString()

    @Test
    fun itsAMinuteIntoTheNextDay() {
        assertEquals("2026-12-28T23:01:00Z", next("2026-12-28T14:30:00Z", "Europe/Oslo"))
        assertEquals("2026-12-29T23:01:00Z", next("2026-12-28T23:00:30Z", "Europe/Oslo"), "Not the one that has begun")
        assertEquals("2026-12-29T08:01:00Z", next("2026-12-28T23:00:30Z", "America/Los_Angeles"))
    }

    /** The night the clocks change, and a place where they do it at midnight, so that the day starts at one. */
    @Test
    fun theClocksChange() {
        assertEquals("2026-10-25T23:01:00Z", next("2026-10-25T10:00:00Z", "Europe/Oslo"))
        assertEquals("2026-03-29T22:01:00Z", next("2026-03-29T10:00:00Z", "Europe/Oslo"))
        assertEquals("2026-04-23T22:01:00Z", next("2026-04-23T10:00:00Z", "Africa/Cairo"))
    }
}
