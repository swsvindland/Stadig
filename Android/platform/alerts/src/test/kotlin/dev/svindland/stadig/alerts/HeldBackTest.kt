package dev.svindland.stadig.alerts

import dev.svindland.stadig.alerts.HeldBack.CHANNEL_OFF
import dev.svindland.stadig.alerts.HeldBack.LATE
import dev.svindland.stadig.alerts.HeldBack.NOTIFICATIONS_OFF
import dev.svindland.stadig.alerts.HeldBack.RESTRICTED
import org.junit.Assert.assertEquals
import org.junit.Test

/** What's said to hold an app's notifications back, by what Android answers. */
class HeldBackTest {
    private fun heldBack(
        version: Int = 36,
        notifies: Boolean = true,
        wasAsked: Boolean = true,
        channelIsOn: Boolean = true,
        isRestricted: Boolean = false,
        isExact: Boolean = false,
    ) = HeldBack.of(version, notifies, wasAsked, channelIsOn, isRestricted) { isExact }

    /** Exact alarms are off for a new install from Android 14, and the app needs none there. */
    @Test
    fun nothingOnAPhoneAsItComes() {
        for (version in listOf(34, 35, 36, 37)) assertEquals("Android $version", null, heldBack(version))
        for (version in listOf(31, 33)) assertEquals("Android $version", null, heldBack(version, isExact = true))
    }

    @Test
    fun oneOfThemOff() {
        assertEquals(NOTIFICATIONS_OFF, heldBack(notifies = false))
        assertEquals(CHANNEL_OFF, heldBack(channelIsOn = false))
        assertEquals(RESTRICTED, heldBack(isRestricted = true))
    }

    @Test
    fun exactAlarmsOffHoldBackOnAndroid12And13Alone() {
        assertEquals(
            listOf(LATE, LATE, LATE, null),
            listOf(31, 32, 33, 34).map { heldBack(it, isExact = false) },
        )
    }

    /** Off because nobody has been asked yet isn't somebody's choice, and the first Start asks. */
    @Test
    fun notificationsNobodyWasAskedForAreNotOff() {
        assertEquals(null, heldBack(notifies = false, wasAsked = false))
        // Before Android 13 they're on until somebody turns them off.
        assertEquals(NOTIFICATIONS_OFF, heldBack(32, notifies = false, wasAsked = false))
    }

    /** What lets nothing through is said before what makes it late, or is about something that wouldn't be seen. */
    @Test
    fun theWorstIsSaid() {
        val all = { notifies: Boolean, channel: Boolean, restricted: Boolean ->
            heldBack(33, notifies, channelIsOn = channel, isRestricted = restricted)
        }
        assertEquals(NOTIFICATIONS_OFF, all(false, false, true))
        assertEquals(CHANNEL_OFF, all(true, false, true))
        assertEquals(RESTRICTED, all(true, true, true))
        assertEquals(LATE, all(true, true, false))
    }
}
