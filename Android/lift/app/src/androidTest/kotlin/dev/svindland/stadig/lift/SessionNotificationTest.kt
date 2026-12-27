package dev.svindland.stadig.lift

import android.app.Notification
import android.content.Intent
import android.service.notification.StatusBarNotification
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.test.core.app.ActivityScenario
import androidx.test.ext.junit.runners.AndroidJUnit4
import dev.svindland.stadig.alerts.AppForeground
import dev.svindland.stadig.lift.rest.RestTestSupport
import dev.svindland.stadig.lift.session.SessionChannel
import dev.svindland.stadig.lift.session.SessionNoticeRecord
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/** The running session's notification over the app itself, with Swift's session, from Start to its end. */
@RunWith(AndroidJUnit4::class)
class SessionNotificationTest {
    @get:Rule
    val rule = createEmptyComposeRule()

    private val context = RestTestSupport.context
    private val record = SessionNoticeRecord.of(context)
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
        RestTestSupport.clearNotifications()
        record.clear()
    }

    private fun launch(vararg more: String) {
        scenario =
            ActivityScenario.launch(
                // As the launcher starts it, so a notification's tap finds this task and brings it back, not a new one.
                Intent(context, MainActivity::class.java)
                    .setAction(Intent.ACTION_MAIN)
                    .addCategory(Intent.CATEGORY_LAUNCHER)
                    .putExtra("args", arrayOf("-uiTesting", "-skipOnboarding", *more)),
            )
    }

    @Test
    fun theNotificationFollowsTheSession() {
        launch("-liveNotice")
        waitFor("today.startSession")
        assertNull("Nothing runs yet", posted())
        click("today.startSession")
        toTheFirstWorkSet()

        val exercise = checkNotNull(record.read()?.glance?.exercise)
        val upNow = notice { it.title == exercise && it.text.startsWith("Up now · Set 1 of ") }
        assertTrue("It goes on", upNow.isOngoing)
        assertFalse(
            "There's nothing to count to",
            upNow.notification.extras.getBoolean(Notification.EXTRA_SHOW_CHRONOMETER),
        )
        assertEquals(Notification.CATEGORY_WORKOUT, upNow.notification.category)
        assertEquals("Session running", checkNotNull(upNow.notification.publicVersion).title)

        click("logger.ratingOrange")
        waitFor("rest.clock")
        val resting = notice { it.title == "Rest · $exercise" && it.text.startsWith("Next · Set 2 of ") }
        val ends = checkNotNull(record.read()?.restEndsAtMillis)
        assertEquals("It counts to the rest's end", ends, resting.notification.`when`)
        assertTrue(resting.notification.extras.getBoolean(Notification.EXTRA_CHRONOMETER_COUNT_DOWN))
        val locked = checkNotNull(resting.notification.publicVersion)
        assertEquals("Rest", locked.title)
        assertNull("Neither the exercise nor its weight", locked.extras.getCharSequence(Notification.EXTRA_TEXT))

        click("rest.skip")
        notice { it.title == exercise && it.text.startsWith("Up now · Set 2 of ") }

        click("session.options")
        click("session.finishNow")
        click("feedback.save")
        waitFor("summary.done")
        waitForNone()
        assertNull(record.read())
    }

    @Test
    fun aDiscardTakesItDown() {
        launch("-startSession", "-liveNotice")
        notice()
        discard()
        waitForNone()
        assertNull(record.read())
    }

    /** Google asks that one swiped away isn't posted again (P276). Another session has its own. */
    @Test
    fun aSwipeAwayLastsTheSessionAndNotTheNext() {
        launch("-startSession", "-liveNotice")
        toTheFirstWorkSet()
        val first = checkNotNull(record.read()).sessionID
        notice { it.text.startsWith("Up now · Set 1 of ") }.notification.deleteIntent.send()
        waitForNone()

        click("logger.ratingOrange")
        waitFor("rest.clock")
        // The app has said so by the time it's written down, and Android would have it up within a second.
        rule.waitUntil("The rest is written down", 10_000) { record.read()?.restEndsAtMillis != null }
        Thread.sleep(1_000)
        assertNull("It came back in the same session", posted())

        discard()
        click("today.startSession")
        notice()
        assertTrue("It's another session's", checkNotNull(record.read()).sessionID != first)
    }

    @Test
    fun aTapOpensTheSession() {
        launch("-startSession", "-liveNotice")
        waitFor("session.screen")
        val notice = notice()
        RestTestSupport.shell("input keyevent KEYCODE_HOME")
        val until = System.currentTimeMillis() + 10_000
        while (AppForeground.inFront && System.currentTimeMillis() < until) Thread.sleep(100)
        assertFalse("The app is still in front", AppForeground.inFront)
        assertNotNull("It's there with the app away", posted())
        notice.notification.contentIntent.send()
        rule.waitUntil("The app is back", 15_000) { AppForeground.inFront }
        waitFor("session.screen")
    }

    /** A test's session, and one in memory alone, stay out of the phone's shade. */
    @Test
    fun aTestsSessionHasNone() {
        launch("-startSession")
        waitFor("session.screen")
        Thread.sleep(1_000)
        assertNull(posted())
        assertNull(record.read())
    }

    /** Without a sound, and high enough for a Live Update. */
    @Test
    fun itsChannelMakesNoSound() {
        val channel = checkNotNull(RestTestSupport.manager.getNotificationChannel(SessionChannel.ID))
        assertEquals("Session in progress", channel.name)
        assertNull(channel.sound)
        assertFalse(channel.shouldVibrate())
        assertFalse(channel.canShowBadge())
        assertEquals(android.app.NotificationManager.IMPORTANCE_DEFAULT, channel.importance)
    }

    /** Skips the warm-ups of the first lift, and the mobility before it, until its first work set is in front. */
    private fun toTheFirstWorkSet() {
        waitFor("session.dock")
        var steps = 0
        while (!exists("logger.ratingOrange")) {
            assertTrue("The work set didn't come after $steps steps", steps++ < 12)
            when {
                exists("session.mobilitySkip") -> click("session.mobilitySkip")
                exists("logger.done") -> click("logger.done")
                exists("rest.skip") -> click("rest.skip")
            }
            rule.waitForIdle()
        }
    }

    private fun discard() {
        click("session.options")
        click("session.discard")
        click("session.confirmDiscard")
        waitFor("today.screen")
    }

    private fun posted(): StatusBarNotification? =
        RestTestSupport.manager.activeNotifications.singleOrNull { it.notification.channelId == SessionChannel.ID }

    /** The notification once it [reads] so: it's posted a moment after the screen has the answer. */
    private fun notice(reads: (Notification) -> Boolean = { true }): StatusBarNotification {
        var last: StatusBarNotification? = null
        val until = System.currentTimeMillis() + 10_000
        while (System.currentTimeMillis() < until) {
            last = posted()
            if (last != null && reads(last.notification)) return last
            Thread.sleep(100)
        }
        error("The notification says ${last?.notification?.let { "${it.title}, ${it.text}" }}")
    }

    private fun waitForNone() = rule.waitUntil("The notification has gone", 10_000) { posted() == null }

    private val Notification.title get() = extras.getCharSequence(Notification.EXTRA_TITLE).toString()
    private val Notification.text get() = extras.getCharSequence(Notification.EXTRA_TEXT).toString()

    private fun exists(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    private fun waitFor(tag: String) = rule.waitUntil("$tag shows", 30_000) { exists(tag) }

    private fun click(tag: String) {
        waitFor(tag)
        rule.onNodeWithTag(tag).performClick()
    }
}
