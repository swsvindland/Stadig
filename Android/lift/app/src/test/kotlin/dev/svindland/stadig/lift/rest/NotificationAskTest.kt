package dev.svindland.stadig.lift.rest

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** When the first Start asks for notifications (P71). */
class NotificationAskTest {
    @Test
    fun asksOnceOnAndroid13AndLater() {
        assertTrue(NotificationAsk.needed(sdk = 33, uiTesting = false, asked = false, granted = false))
        assertFalse(NotificationAsk.needed(sdk = 33, uiTesting = false, asked = true, granted = false))
    }

    @Test
    fun neverBefore13UnderUiTestingOrWhenGranted() {
        assertFalse(NotificationAsk.needed(sdk = 32, uiTesting = false, asked = false, granted = false))
        assertFalse(NotificationAsk.needed(sdk = 36, uiTesting = true, asked = false, granted = false))
        assertFalse(NotificationAsk.needed(sdk = 36, uiTesting = false, asked = false, granted = true))
    }
}
