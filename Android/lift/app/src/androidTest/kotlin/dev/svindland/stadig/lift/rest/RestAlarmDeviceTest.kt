package dev.svindland.stadig.lift.rest

import android.content.Intent
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.test.core.app.ActivityScenario
import androidx.test.ext.junit.runners.AndroidJUnit4
import dev.svindland.stadig.alerts.AppForeground
import dev.svindland.stadig.lift.MainActivity
import kotlinx.coroutines.cancel
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * The rest alarm end to end on the device: the real app model over a real bridge in memory ([RealSession]), with the real AlarmManager
 * alarm. Nothing here allows exact alarms: with the process there, as a session's service keeps it, the listener's alarm needs no leave.
 */
@RunWith(AndroidJUnit4::class)
class RestAlarmDeviceTest {
    @get:Rule
    val rule = createEmptyComposeRule()

    private val context = RestTestSupport.context
    private val record = PreferencesRestRecord.of(context)
    private val alarm =
        AlarmManagerRestAlarm(RestAlarmClock(context), record, takeBack = { RestAlarmReceiver.takeBack(context) })
    private val session = RealSession(alarm)
    private var scenario: ActivityScenario<MainActivity>? = null

    @Before
    fun setUp() {
        RestTestSupport.grantNotifications()
        RestTestSupport.clearNotifications()
        record.clear()
    }

    @After
    fun tearDown() {
        scenario?.close()
        session.close()
        RestTestSupport.onMain(alarm::cancel)
        RestTestSupport.clearNotifications()
    }

    private fun waitForRestNotification(timeoutMillis: Long): Boolean =
        RestTestSupport.awaitRestNotification(timeoutMillis).isNotEmpty()

    @Test
    fun aRestEndPostsTheNotificationInTheBackground() {
        session.restEndingIn(7)
        assertTrue("The record holds the alarm", record.read() != null)
        assertTrue("Rest's up didn't arrive", waitForRestNotification(12_000))
        assertEquals("Rest's up", RestTestSupport.title(RestTestSupport.restNotifications().single()))
    }

    @Test
    fun nothingIsPostedAfterTheSessionEnds() {
        val id = checkNotNull(session.restEndingIn(7).live).id
        session.finish(id)
        assertNull("Finishing clears the record", record.read())
        assertTrue("Rest's up came after the session ended", !waitForRestNotification(12_000))
    }

    @Test
    fun tappingRestsUpOpensTheSessionAfterHome() {
        // The app itself: its own model, the system clock, a real rest, and no -uiTesting (that has no alarm).
        scenario =
            ActivityScenario.launch(
                // As the launcher starts it, so the notification's tap finds this task and brings it back, not a new one.
                Intent(context, MainActivity::class.java)
                    .setAction(Intent.ACTION_MAIN)
                    .addCategory(Intent.CATEGORY_LAUNCHER)
                    .putExtra("args", arrayOf("-inMemoryStore", "-skipOnboarding")),
            )
        click("today.startSession")
        waitFor("session.dock", 30_000)
        // Warm-ups end in short rests: log the first set as it stands, whichever it is.
        var steps = 0
        while (!exists("rest.clock")) {
            assertTrue("No rest began after $steps steps", steps++ < 12)
            when {
                exists("session.mobilitySkip") -> click("session.mobilitySkip")
                exists("logger.done") -> click("logger.done")
                exists("logger.ratingOrange") -> click("logger.ratingOrange")
            }
            rule.waitForIdle()
        }
        RestTestSupport.shell("input keyevent KEYCODE_HOME")
        waitUntilOutOfFront()
        assertTrue("Rest's up didn't arrive", waitForRestNotification(REST_WAIT))
        val posted = RestTestSupport.restNotifications().single()
        assertEquals("Rest's up", RestTestSupport.title(posted))
        assertTrue(
            "Next: ... is said: ${RestTestSupport.text(posted)}",
            RestTestSupport.text(posted).startsWith("Next: "),
        )
        posted.notification.contentIntent.send()
        waitFor("session.screen", 15_000)
        assertTrue(AppForeground.inFront)
    }

    /** Back by the launcher, they haven't tapped it, and it has nothing more to say. */
    @Test
    fun comingBackTakesRestsUpAway() {
        session.restEndingIn(7)
        assertTrue("Rest's up didn't arrive", waitForRestNotification(12_000))
        scenario =
            ActivityScenario.launch(
                Intent(context, MainActivity::class.java)
                    .setAction(Intent.ACTION_MAIN)
                    .addCategory(Intent.CATEGORY_LAUNCHER)
                    .putExtra("args", arrayOf("-inMemoryStore", "-skipOnboarding")),
            )
        waitFor("today.screen", 30_000)
        rule.waitUntil("Rest's up has gone", 5_000) { RestTestSupport.restNotifications().isEmpty() }
    }

    private fun waitUntilOutOfFront() {
        val until = System.currentTimeMillis() + 10_000
        while (AppForeground.inFront && System.currentTimeMillis() < until) Thread.sleep(100)
        assertTrue("The app is still in front", !AppForeground.inFront)
    }

    private fun exists(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    private fun waitFor(
        tag: String,
        timeout: Long,
    ) = rule.waitUntil(timeoutMillis = timeout) { exists(tag) }

    private fun click(tag: String) {
        waitFor(tag, 30_000)
        rule.onNodeWithTag(tag).performClick()
    }

    private companion object {
        /** A real rest (a warm-up's, the shortest) and the margin the alarm and the system take. */
        const val REST_WAIT = 240_000L
    }
}
