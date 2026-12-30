package dev.svindland.stadig.lift

import android.app.Notification
import android.content.Intent
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.work.WorkManager
import dev.svindland.stadig.lift.rest.PreferencesRestRecord
import dev.svindland.stadig.lift.rest.RestAlarmKey
import dev.svindland.stadig.lift.rest.RestAlarmReceiver
import dev.svindland.stadig.lift.rest.RestTestSupport
import dev.svindland.stadig.lift.session.SessionChannel
import dev.svindland.stadig.lift.session.SessionNoticeRecord
import dev.svindland.stadig.lift.session.SessionOverReceiver
import dev.svindland.stadig.lift.shared.RestAlarmRequest
import dev.svindland.stadig.lift.shared.SessionGlanceView
import dev.svindland.stadig.lift.shared.SessionNotice
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeFalse
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

/** Whether this process has loaded any Swift yet. */
internal fun swiftIsLoaded(): Boolean =
    File("/proc/self/maps").useLines { lines ->
        lines.any { "libswiftCore.so" in it }
    }

/**
 * What the app does in a process that was started for a restart, an update or an alarm, from what the one before wrote down. Android alone
 * may send those broadcasts, so the receivers are called by hand; the restart itself is tried on the emulator (agent-docs/verification.md).
 */
@RunWith(AndroidJUnit4::class)
class LiftAlertsReceiverTest {
    private val context = RestTestSupport.context
    private val app = context.applicationContext as LiftApplication
    private val session = SessionNoticeRecord.of(context)
    private val rest = PreferencesRestRecord.of(context)
    private val now = System.currentTimeMillis()

    @Before
    fun setUp() {
        RestTestSupport.grantNotifications()
        clear()
    }

    @After
    fun tearDown() {
        app.clock = System::currentTimeMillis
        clear()
    }

    private fun clear() {
        RestTestSupport.onMain {
            app.restAlarm.cancel()
            app.sessionNotification.putBack()
            app.sessionNotification.gone()
        }
        RestTestSupport.clearNotifications()
    }

    /** What the app wrote down of a session whose rest ends at [restEnds] before its process was gone. */
    private fun wasRunning(
        restEnds: Long?,
        openUntil: Long = now + SIX_HOURS,
    ) {
        val glance =
            SessionGlanceView(
                exercise = "Stair Climber",
                position = null,
                style = null,
                target = null,
                words = "10 min at level 8",
                short = "Level 8",
                mobilityTest = false,
                openUntilMillis = openUntil,
            )
        session.write(SessionNotice("session-1", "Upper A", progress = 0.45, glance, restEnds, message = null))
        if (restEnds != null) rest.write(RestAlarmKey.of("session-1", restEnds))
    }

    private fun restart(action: String = Intent.ACTION_BOOT_COMPLETED) =
        RestTestSupport.onMain { LiftAlertsReceiver().onReceive(context, Intent(action)) }

    private fun posted(): Notification? =
        RestTestSupport.manager.activeNotifications
            .singleOrNull { it.notification.channelId == SessionChannel.ID }
            ?.notification

    private fun awaitPosted(): Notification {
        val until = System.currentTimeMillis() + 5_000
        while (posted() == null && System.currentTimeMillis() < until) Thread.sleep(50)
        return checkNotNull(posted()) { "The session's notification isn't back" }
    }

    private fun assertBack() {
        val back = awaitPosted()
        assertEquals("Rest · Stair Climber", back.extras.getCharSequence(Notification.EXTRA_TITLE).toString())
        assertEquals(now + 60_000, back.`when`)
        assertEquals("Its alarm is set", 1, waiting(REST))
        assertEquals(RestAlarmKey.of("session-1", now + 60_000), rest.read())
        assertEquals("And the one for when it's left", 1, waiting(OVER))
        assertFalse("No service without the app in front", RestTestSupport.serviceIsInTheForeground())
    }

    private fun waiting(receiver: String) = RestTestSupport.alarmsWaiting("${RestTestSupport.PACKAGE}/$receiver")

    @Test
    fun aRestartBringsItBack() {
        wasRunning(restEnds = now + 60_000)
        restart()
        assertBack()
    }

    @Test
    fun anUpdateBringsItBack() {
        wasRunning(restEnds = now + 60_000)
        restart(Intent.ACTION_MY_PACKAGE_REPLACED)
        assertBack()
    }

    @Test
    fun aRestartAfterTheRestSaysNothing() {
        wasRunning(restEnds = now - 10_000)
        restart()
        val back = awaitPosted()
        assertEquals("Stair Climber", back.extras.getCharSequence(Notification.EXTRA_TITLE).toString())
        assertFalse(back.extras.getBoolean(Notification.EXTRA_SHOW_CHRONOMETER))
        assertEquals(0, waiting(REST))
        assertNull(rest.read())
        // Android would ring one that's past in five seconds.
        assertEquals(emptyList<Any>(), RestTestSupport.awaitRestNotification(7_000))
    }

    @Test
    fun aRestartSixHoursOnBringsNothing() {
        wasRunning(restEnds = now - SIX_HOURS, openUntil = now)
        restart()
        Thread.sleep(700)
        assertNull(posted())
        assertNull("What was written down is let go of", session.read())
        assertEquals(0, waiting(OVER))
    }

    @Test
    fun withoutASessionNothingHappens() {
        restart()
        Thread.sleep(700)
        assertNull(posted())
        assertEquals(0, waiting(REST))
        assertEquals(0, waiting(OVER))
    }

    /** As with the process gone and the app never opened again. */
    @Test
    fun aSessionThatsLeftIsTakenDown() {
        wasRunning(restEnds = null, openUntil = now + 60_000)
        restart()
        awaitPosted()
        over("session-2", now + 60_000)
        over("session-1", now + 50_000)
        Thread.sleep(700)
        assertNotNull("Another session's alarm, or one from before more was done", posted())
        over("session-1", now + 60_000)
        RestTestSupport.waitUntil("It's gone") { posted() == null }
        assertNull(session.read())
    }

    private fun over(
        id: String,
        openUntil: Long,
    ) = RestTestSupport.onMain {
        val intent = SessionOverReceiver.intent(context).putExtras(SessionOverReceiver.extras(id, openUntil))
        SessionOverReceiver().onReceive(context, intent)
    }

    /**
     * It only tells in a process that had none before, as the two after it: android_connected runs each once more by itself, and says so if
     * it was skipped there as well.
     */
    @Test
    fun swiftIsNotLoaded() =
        withoutSwift {
            wasRunning(restEnds = now + 60_000)
            restart()
            awaitPosted()
        }

    @Test
    fun swiftIsNotLoadedAtARestsEnd() =
        withoutSwift {
            val ends = now + 60_000
            wasRunning(restEnds = ends)
            restart()
            awaitPosted()
            val intent = RestAlarmReceiver.intent(context, RestAlarmRequest("session-1", ends, upNext = null))
            RestTestSupport.onMain { RestAlarmReceiver().onReceive(context, intent) }
            assertEquals("Rest's up", 1, RestTestSupport.awaitRestNotification().size)
        }

    @Test
    fun swiftIsNotLoadedWhenASessionWasLeft() =
        withoutSwift {
            wasRunning(restEnds = null, openUntil = now + 60_000)
            restart()
            awaitPosted()
            over("session-1", now + 60_000)
            RestTestSupport.waitUntil("It's gone") { posted() == null }
        }

    private fun withoutSwift(work: () -> Unit) {
        assumeFalse("Another test has loaded it", swiftIsLoaded())
        work()
        assertTrue(File("/proc/self/maps").canRead())
        assertFalse("Swift was loaded for an alarm", swiftIsLoaded())
    }

    /** It opens a database of its own at its start. It only tells in a process where no widget was drawn before: run by itself. */
    @Test
    fun workManagerIsntStarted() {
        assumeFalse("Another test has started it", WorkManager.isInitialized())
        wasRunning(restEnds = now + 60_000)
        restart()
        awaitPosted()
        assertFalse("It was started to put back a notification", WorkManager.isInitialized())
    }

    private companion object {
        const val SIX_HOURS = 6 * 3_600_000L
        const val REST = ".rest.RestAlarmReceiver"
        const val OVER = ".session.SessionOverReceiver"
    }
}
