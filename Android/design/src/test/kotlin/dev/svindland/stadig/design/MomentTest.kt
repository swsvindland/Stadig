package dev.svindland.stadig.design

import java.time.Instant
import java.time.ZoneId
import kotlin.test.Test
import kotlin.test.assertEquals

class MomentTest {
    /** A picked day and time are a moment there; one the clocks skip is the hour after it. */
    @Test
    fun aPickedTimeIsAMoment() {
        val oslo = ZoneId.of("Europe/Oslo")
        assertEquals(Instant.parse("2026-12-15T17:30:00Z").toEpochMilli(), momentAt("2026-12-15", 18, 30, oslo))
        assertEquals(Instant.parse("2026-03-29T01:30:00Z").toEpochMilli(), momentAt("2026-03-29", 2, 30, oslo))
    }
}
