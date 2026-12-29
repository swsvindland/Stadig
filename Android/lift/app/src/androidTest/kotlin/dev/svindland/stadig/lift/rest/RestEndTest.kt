package dev.svindland.stadig.lift.rest

import android.app.AlarmManager
import android.app.Notification
import android.os.Build
import android.service.notification.StatusBarNotification
import androidx.test.ext.junit.runners.AndroidJUnit4
import dev.svindland.stadig.alerts.AppForeground
import dev.svindland.stadig.lift.LiftApplication
import dev.svindland.stadig.lift.session.SessionChannel
import dev.svindland.stadig.lift.shared.RestAlarmRequest
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith

/** A rest's end with the app's own alarm and notification, and the session's service: on time, once, and with the notification moving on. */
@RunWith(AndroidJUnit4::class)
class RestEndTest {
    private val context = RestTestSupport.context
    private val app = context.applicationContext as LiftApplication
    private val record = PreferencesRestRecord.of(context)
    private val session = RealSession(app.restAlarm, app.sessionNotification, inFront = { AppForeground.inFront })

    @Before
    fun setUp() {
        RestTestSupport.grantNotifications()
        RestTestSupport.clearNotifications()
        record.clear()
    }

    @After
    fun tearDown() {
        session.close()
        RestTestSupport.onMain {
            app.restAlarm.cancel()
            app.sessionNotification.gone()
        }
        RestTestSupport.shell("input keyevent KEYCODE_WAKEUP")
        RestTestSupport.clearNotifications()
    }

    /** Starts it with the app in front, as a person does, and leaves. When the rest ends. */
    private fun restEndingIn(seconds: Long): Long {
        AppForeground.resumed()
        try {
            val screen = session.restEndingIn(seconds)
            RestTestSupport.awaitService()
            return checkNotNull(screen.live?.dock?.rest).endsAtMillis
        } finally {
            AppForeground.paused()
        }
    }

    private fun assertOnTime(
        said: StatusBarNotification,
        ends: Long,
    ) {
        val late = said.postTime - ends
        assertTrue("It came $late ms late", late in 0..2_000)
    }

    /** Android 14 and later don't give a new app exact alarms, and no test here allows them. */
    @Test
    fun theRestEndsOnTimeWithExactAlarmsOff() {
        assumeTrue(Build.VERSION.SDK_INT > Build.VERSION_CODES.TIRAMISU)
        assertFalse(
            "They're still allowed from before: appops set ${RestTestSupport.PACKAGE} SCHEDULE_EXACT_ALARM default",
            context.getSystemService(AlarmManager::class.java).canScheduleExactAlarms(),
        )
        val ends = restEndingIn(20)
        RestTestSupport.shell("input keyevent KEYCODE_SLEEP")
        assertOnTime(RestTestSupport.awaitRestNotification(25_000).single(), ends)
    }

    @Test
    fun bothAlarmsRingAndOneSpeaks() {
        val next = RestAlarmRequest("session-1", System.currentTimeMillis() + 6_000, "Bench Press")
        RestTestSupport.onMain { app.restAlarm.set(next) }
        assertEquals("The broadcast is set beside the listener's", 1, waiting())
        assertOnTime(RestTestSupport.awaitRestNotification(10_000).single(), next.endsAtMillis)
        RestTestSupport.clearNotifications()
        ring(next)
        assertEquals("Said twice", emptyList<Any>(), RestTestSupport.awaitRestNotification(700))

        // And the other way about.
        val later = next.copy(endsAtMillis = System.currentTimeMillis() + 6_000)
        RestTestSupport.onMain { app.restAlarm.set(later) }
        ring(later)
        assertEquals("Next: Bench Press", RestTestSupport.text(RestTestSupport.awaitRestNotification().single()))
        // Android gives out both at once when both are due, so only here, before its time, does it show.
        assertEquals("The broadcast is taken back", 0, waiting())
        RestTestSupport.clearNotifications()
        val after = later.endsAtMillis + 2_000 - System.currentTimeMillis()
        assertEquals("Said twice", emptyList<Any>(), RestTestSupport.awaitRestNotification(after))
    }

    @Test
    fun restEndedInFrontSaysNothing() {
        AppForeground.resumed()
        try {
            val resting = session.restEndingIn(7).live
            val ends = checkNotNull(resting?.dock?.rest).endsAtMillis
            assertTrue("It counts down", counts(notice { counts(it) }))
            val upNow = notice { !counts(it) }
            assertTrue("It moved on before the rest was over", System.currentTimeMillis() >= ends)
            assertTrue(upNow.said, upNow.said.startsWith("Up now · "))
            assertNull("The alarm is spent", record.read())
            assertEquals(emptyList<Any>(), RestTestSupport.awaitRestNotification(700))
        } finally {
            AppForeground.paused()
        }
    }

    @Test
    fun theNotificationMovesOnAtTheRestsEnd() {
        val ends = restEndingIn(7)
        val resting = notice { counts(it) }
        assertEquals(ends, resting.`when`)
        assertTrue(resting.said, resting.said.startsWith("Next · "))
        assertOnTime(RestTestSupport.awaitRestNotification(12_000).single(), ends)
        val upNow = notice { !counts(it) }
        assertTrue(upNow.said, upNow.said.startsWith("Up now · "))
        assertTrue("The service holds the same one", RestTestSupport.serviceIsInTheForeground())
    }

    private fun ring(alarm: RestAlarmRequest) =
        RestTestSupport.onMain {
            RestAlarmReceiver().onReceive(context, RestAlarmReceiver.intent(context, alarm))
        }

    private fun waiting() = RestTestSupport.alarmsWaiting("${RestTestSupport.PACKAGE}/.rest.RestAlarmReceiver")

    /** The session's notification once it [reads] so. */
    private fun notice(reads: (Notification) -> Boolean): Notification {
        val until = System.currentTimeMillis() + 12_000
        while (System.currentTimeMillis() < until) {
            RestTestSupport.manager.activeNotifications
                .firstOrNull { it.notification.channelId == SessionChannel.ID && reads(it.notification) }
                ?.let { return it.notification }
            Thread.sleep(50)
        }
        error("The session's notification didn't come to that")
    }

    private fun counts(notification: Notification) = notification.extras.getBoolean(Notification.EXTRA_SHOW_CHRONOMETER)

    private val Notification.said get() = extras.getCharSequence(Notification.EXTRA_TEXT).toString()
}
