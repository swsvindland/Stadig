package dev.svindland.stadig.alerts

import dev.svindland.stadig.alerts.DueAlarm.Waiting
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** When an alarm is left to come rather than set again. The first clock is the phone's own time, the second one counts since it started. */
class DueAlarmTest {
    /** Set an hour ahead. */
    private val hour = Waiting(NOON, setAt = NOON - HOUR, setAtElapsed = 0)

    private fun Waiting.isLeft(
        now: Long,
        elapsed: Long,
        atMillis: Long = NOON,
    ) = isAboutToCome(atMillis, now, elapsed)

    @Test
    fun inItsLastSecondsItsLeft() {
        assertFalse("Five seconds are enough", hour.isLeft(NOON - 5_000, HOUR - 5_000))
        for (left in listOf(4_999L, 1_000L, 1L)) {
            assertTrue("$left ms before", hour.isLeft(NOON - left, HOUR - left))
        }
    }

    /** What was due hasn't been said, or nobody would set it again. */
    @Test
    fun oneThatHasComeIsSetAgain() {
        for (late in listOf(0L, 1L, HOUR)) assertFalse("$late ms after", hour.isLeft(NOON + late, HOUR + late))
    }

    /** Set two seconds ahead it comes three late, and setting it again a second after its time would make that six. */
    @Test
    fun oneThatsSetLateIsLeftUntilItComes() {
        val late = Waiting(NOON, setAt = NOON - 2_000, setAtElapsed = 0)
        assertTrue(late.isLeft(NOON + 1_000, elapsed = 3_000))
        assertTrue(late.isLeft(NOON + 2_999, elapsed = 4_999))
        assertFalse(late.isLeft(NOON + 3_000, elapsed = 5_000))
        val past = Waiting(NOON, setAt = NOON + HOUR, setAtElapsed = 0)
        assertTrue("One that was due an hour ago", past.isLeft(NOON + HOUR + 1_000, elapsed = 1_000))
    }

    @Test
    fun anotherMomentIsAnother() {
        assertFalse(hour.isLeft(NOON - 1_000, HOUR - 1_000, atMillis = NOON + 1))
        assertFalse(hour.isLeft(NOON - 1_000, HOUR - 1_000, atMillis = NOON - 1))
    }

    /** Android moves it with the clock, and may have brought it at once. Small corrections are the phone's own. */
    @Test
    fun aChangedClockHasItSetAgain() {
        val late = Waiting(NOON, setAt = NOON - 1_000, setAtElapsed = 0)
        assertFalse("Set forward past it", late.isLeft(NOON + 3_500, elapsed = 1_000))
        assertFalse("And back", hour.isLeft(NOON - 1_000, elapsed = HOUR + 2_000))
        assertTrue(hour.isLeft(NOON - 1_000, elapsed = HOUR - 1_500))
    }

    private companion object {
        const val NOON = 1_800_000_000_000L
        const val HOUR = 3_600_000L
    }
}
