package dev.svindland.stadig.alerts

import org.junit.Assert.assertEquals
import org.junit.Test

class GivesListenersTest {
    /** One that Android 12 or 13 refuses ends the app at each Start, and at each opening while the session runs. */
    @Test
    fun before14ItTakesThePermission() {
        val without = (31..37).filter { OnTimeAlarm.givesListeners(it) { false } }
        assertEquals((34..37).toList(), without)
        assertEquals((31..37).toList(), (31..37).filter { OnTimeAlarm.givesListeners(it) { true } })
    }
}
