package dev.svindland.stadig.lift.rest

import android.app.Notification
import androidx.test.ext.junit.runners.AndroidJUnit4
import dev.svindland.stadig.alerts.AppForeground
import dev.svindland.stadig.lift.shared.RestAlarmRequest
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith

/** The receiver the alarm rings: it posts "Rest's up" only for the alarm the record holds, and only with the app out of sight. */
@RunWith(AndroidJUnit4::class)
class RestAlarmReceiverTest {
    private val context = RestTestSupport.context
    private val record = PreferencesRestRecord.of(context)
    private val request = RestAlarmRequest("session-1", 1_000L, "Bench Press")

    @Before
    fun setUp() {
        RestTestSupport.grantNotifications()
        RestTestSupport.clearNotifications()
        record.clear()
    }

    @After
    fun tearDown() {
        RestTestSupport.clearNotifications()
        record.clear()
    }

    /** On the main thread, where Android calls a receiver. */
    private fun ring(alarm: RestAlarmRequest = request) =
        RestTestSupport.onMain { RestAlarmReceiver().onReceive(context, RestAlarmReceiver.intent(context, alarm)) }

    @Test
    fun aMatchingAlarmPostsInTheBackground() {
        record.write(RestAlarmKey.of(request.sessionId, request.endsAtMillis))
        ring()
        val posted = RestTestSupport.awaitRestNotification().single().notification
        assertEquals("Rest's up", posted.extras.getCharSequence(Notification.EXTRA_TITLE).toString())
        assertEquals("Next: Bench Press", posted.extras.getCharSequence(Notification.EXTRA_TEXT).toString())
        assertEquals(Notification.CATEGORY_ALARM, posted.category)
        assertTrue("Tapping it opens the app", posted.contentIntent != null)
        assertTrue("A tap takes it away", posted.flags and Notification.FLAG_AUTO_CANCEL != 0)
        assertNull("The record is spent", record.read())
    }

    /** On a phone that hides what its notifications say while it's locked (P271). */
    @Test
    fun aLockedPhoneIsntToldTheExercise() {
        record.write(RestAlarmKey.of(request.sessionId, request.endsAtMillis))
        ring()
        val posted = RestTestSupport.awaitRestNotification().single().notification
        assertEquals(Notification.VISIBILITY_PRIVATE, posted.visibility)
        val locked = checkNotNull(posted.publicVersion)
        assertEquals("Rest's up", locked.extras.getCharSequence(Notification.EXTRA_TITLE).toString())
        assertNull(locked.extras.getCharSequence(Notification.EXTRA_TEXT))
    }

    @Test
    fun aRestWithNothingNextSaysOnlyThatItIsUp() {
        val plain = request.copy(upNext = null)
        record.write(RestAlarmKey.of(plain.sessionId, plain.endsAtMillis))
        ring(plain)
        val posted = RestTestSupport.awaitRestNotification().single()
        assertEquals("Rest's up", RestTestSupport.title(posted))
        assertNull(posted.notification.extras.getCharSequence(Notification.EXTRA_TEXT))
    }

    @Test
    fun aStaleAlarmPostsNothingAndLeavesTheRecordToItsOwnAlarm() {
        // Another session's record, another end's, and none at all (cancelled or already spent): each is a stale alarm.
        for (held in listOf("session-2|1000", "session-1|2000", null)) {
            if (held == null) record.clear() else record.write(held)
            ring()
            assertEquals("A stale alarm posted for $held", emptyList<Any>(), RestTestSupport.awaitRestNotification(700))
            assertEquals("A stale alarm touched the record held for $held", held, record.read())
        }
    }

    @Test
    fun aLateStaleBroadcastDoesNotCostTheRunningRestItsNotification() {
        // The running rest ends at 2000; a late broadcast for the earlier alarm (1000) arrives first, then its own.
        val running = request.copy(endsAtMillis = 2_000L)
        record.write(RestAlarmKey.of(running.sessionId, running.endsAtMillis))
        ring(request)
        assertEquals(emptyList<Any>(), RestTestSupport.awaitRestNotification(700))
        ring(running)
        assertEquals("Rest's up", RestTestSupport.title(RestTestSupport.awaitRestNotification().single()))
        assertNull("The record is spent by its own alarm", record.read())
    }

    @Test
    fun nothingIsPostedWhileTheAppIsInFront() {
        record.write(RestAlarmKey.of(request.sessionId, request.endsAtMillis))
        AppForeground.resumed()
        try {
            assertTrue(AppForeground.inFront)
            ring()
        } finally {
            AppForeground.paused()
        }
        assertEquals(emptyList<Any>(), RestTestSupport.awaitRestNotification(700))
        assertNull("The record is cleared either way", record.read())
        assertNotNull(RestTestSupport.manager.getNotificationChannel("rest"))
    }
}
