package dev.svindland.stadig.lift

import android.app.ActivityManager
import android.app.Notification
import android.content.Intent
import android.service.notification.StatusBarNotification
import androidx.compose.ui.test.ComposeTimeoutException
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.test.core.app.ActivityScenario
import androidx.test.ext.junit.runners.AndroidJUnit4
import dev.svindland.stadig.alerts.AppForeground
import dev.svindland.stadig.alerts.OngoingNotice
import dev.svindland.stadig.lift.rest.RestTestSupport
import dev.svindland.stadig.lift.session.SessionChannel
import dev.svindland.stadig.lift.session.SessionNoticeRecord
import dev.svindland.stadig.lift.session.SessionNotification
import dev.svindland.stadig.lift.session.SessionService
import dev.svindland.stadig.lift.shared.SessionGlanceView
import dev.svindland.stadig.lift.shared.SessionNotice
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
import java.io.File

/** The running session's notification over the app itself, with Swift's session, from Start to its end. */
@RunWith(AndroidJUnit4::class)
class SessionNotificationTest {
    @get:Rule
    val rule = createEmptyComposeRule()

    private val context = RestTestSupport.context
    private val record = SessionNoticeRecord.of(context)
    private val app = context.applicationContext as LiftApplication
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
        app.sessionNotification.keep = SessionService::start
        RestTestSupport.onMain { app.sessionNotification.gone() }
        RestTestSupport.clearNotifications()
        record.clear()
    }

    private fun launch(vararg more: String) {
        scenario =
            ActivityScenario.launch(
                // Not as the launcher starts it: a tap has to bring this one back all the same.
                Intent(context, MainActivity::class.java)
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

    /** The app can be closed right after a finish, and what's in the file then is what a restart of the phone brings back. */
    @Test
    fun aRecordIsOffTheDiskWhenItsCleared() {
        val file = File(context.dataDir, "shared_prefs/session_notice.xml")
        val glance =
            SessionGlanceView(
                exercise = "Stair Climber",
                position = null,
                style = null,
                target = null,
                words = "10 min at level 8",
                short = "Level 8",
                mobilityTest = false,
                openUntilMillis = 0,
            )
        record.write(
            SessionNotice("session-1", "Upper A", progress = 0.45, glance, restEndsAtMillis = null, message = null),
        )
        assertTrue("It's written", "session-1" in file.readText())
        record.clear()
        assertFalse("It's still there", "session-1" in file.readText())
    }

    @Test
    fun theServiceRunsFromStartToFinish() {
        launch("-liveNotice")
        waitFor("today.startSession")
        assertFalse("Nothing runs yet", RestTestSupport.serviceRuns())
        click("today.startSession")
        toTheFirstWorkSet()
        RestTestSupport.awaitService()
        click("logger.ratingOrange")
        waitFor("rest.clock")
        assertTrue("In a rest too", RestTestSupport.serviceIsInTheForeground())
        val held = notice { it.title.startsWith("Rest · ") }
        assertTrue(
            "It's the notification itself",
            held.notification.flags and Notification.FLAG_FOREGROUND_SERVICE != 0,
        )

        click("session.options")
        click("session.finishNow")
        click("feedback.save")
        waitFor("summary.done")
        waitForNone()
        assertFalse("It's over", RestTestSupport.serviceRuns())
    }

    @Test
    fun aDiscardStopsIt() {
        launch("-startSession", "-liveNotice")
        waitFor("session.screen")
        RestTestSupport.awaitService()
        discard()
        RestTestSupport.waitUntil("The service stops") { !RestTestSupport.serviceRuns() }
        waitForNone()
    }

    /** As Android can, and some makers' phones do: by an error in the app's own call. */
    @Test
    fun aRefusedServiceLeavesTheNotification() {
        for (refusal in listOf(IllegalStateException("not now"), SecurityException("not you"))) {
            app.sessionNotification.keep = { throw refusal }
            launch("-startSession", "-liveNotice")
            toTheFirstWorkSet()
            notice { it.text.startsWith("Up now · Set 1 of ") }
            assertFalse(RestTestSupport.serviceRuns())
            discard()
            waitForNone()
            scenario?.close()
        }
    }

    /** It would put the notification up again: a service can't be without one. */
    @Test
    fun oneSwipedAwayHasNoNewService() {
        launch("-startSession", "-liveNotice")
        toTheFirstWorkSet()
        RestTestSupport.awaitService()
        swipeAway(notice())
        // As Android does when it has no memory to spare.
        RestTestSupport.onMain { SessionService.stop(context) }
        RestTestSupport.waitUntil("The service stops") { !RestTestSupport.serviceRuns() }
        waitForNone()

        click("logger.ratingOrange")
        waitFor("rest.clock")
        rule.waitUntil("The rest is written down", 10_000) { record.read()?.restEndsAtMillis != null }
        Thread.sleep(1_000)
        assertFalse("It was started again", RestTestSupport.serviceRuns())
        assertNull("It came back in the same session", posted())
    }

    /** Google asks that one swiped away isn't posted again (P276). Another session has its own. */
    @Test
    fun aSwipeAwayLastsTheSessionAndNotTheNext() {
        // A service holds its notification up against all but a finger, and there's none here.
        app.sessionNotification.keep = {}
        launch("-startSession", "-liveNotice")
        toTheFirstWorkSet()
        val first = checkNotNull(record.read()).sessionID
        swipeAway(notice { it.text.startsWith("Up now · Set 1 of ") })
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
        val manager = checkNotNull(context.getSystemService(ActivityManager::class.java))
        val tasks = manager.appTasks.mapNotNull { it.taskInfo }
        val pages = tasks.filter { it.topActivity?.className == MainActivity::class.java.name }.map { it.numActivities }
        assertEquals("A second one lies on top", listOf(1), pages)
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
        val until = System.currentTimeMillis() + 60_000
        while (!exists("logger.ratingOrange")) {
            assertTrue("The work set didn't come", System.currentTimeMillis() < until)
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

    /** What Android tells the app of a swipe, until it has heard. */
    private fun swipeAway(shown: StatusBarNotification) {
        val session = checkNotNull(record.read()).sessionID
        shown.notification.deleteIntent.send()
        val notice = OngoingNotice(context, SessionNotification.ID, SessionChannel.ID)
        RestTestSupport.waitUntil("The swipe is written down") { notice.isDismissed(session) }
    }

    private fun posted(): StatusBarNotification? =
        RestTestSupport.manager.activeNotifications.singleOrNull { it.notification.channelId == SessionChannel.ID }

    /** The notification once it [reads] so: it's posted a moment after the screen has the answer. */
    private fun notice(reads: (Notification) -> Boolean = { true }): StatusBarNotification {
        var last: StatusBarNotification? = null
        try {
            rule.waitUntil("The notification reads so", 30_000) {
                last = posted()
                last?.let { reads(it.notification) } == true
            }
        } catch (late: ComposeTimeoutException) {
            throw AssertionError("It says ${last?.notification?.let { "${it.title}, ${it.text}" }}", late)
        }
        return checkNotNull(last)
    }

    private fun waitForNone() = rule.waitUntil("The notification has gone", 10_000) { posted() == null }

    private val Notification.title get() = extras.getCharSequence(Notification.EXTRA_TITLE).toString()
    private val Notification.text get() = extras.getCharSequence(Notification.EXTRA_TEXT).toString()

    private fun exists(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    private fun waitFor(tag: String) = rule.waitUntil("$tag shows", 30_000) { exists(tag) }

    private fun click(tag: String) {
        waitFor(tag)
        rule.letADoubleTapPass()
        rule.onNodeWithTag(tag).performClick()
    }
}
