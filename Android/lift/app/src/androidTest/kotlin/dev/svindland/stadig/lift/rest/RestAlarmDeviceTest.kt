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
import dev.svindland.stadig.lift.shared.DockKind
import dev.svindland.stadig.lift.shared.FinishRequest
import dev.svindland.stadig.lift.shared.LiftAppModel
import dev.svindland.stadig.lift.shared.LiveSessionScreen
import dev.svindland.stadig.lift.shared.Rating
import dev.svindland.stadig.lift.shared.RealLiftAppBridge
import dev.svindland.stadig.lift.shared.RestAlarm
import dev.svindland.stadig.lift.shared.SessionActions
import dev.svindland.stadig.lift.shared.SessionRequest
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.SwiftThread
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withContext
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * The rest alarm end to end on the device: the real app model over a real bridge in memory, with the real AlarmManager alarm.
 * A rest end a few seconds away is reached through the model's clock (it logs at a time chosen so the end is the wall clock
 * plus three seconds), never by stepping the rest down. Exact alarms are allowed for the run and not put back: revoking the grant kills the instrumentation's own process, so the run's
 * uninstall is what clears it.
 */
@RunWith(AndroidJUnit4::class)
class RestAlarmDeviceTest {
    @get:Rule
    val rule = createEmptyComposeRule()

    private val context = RestTestSupport.context
    private val record = PreferencesRestRecord.of(context)
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
    private var model: LiftAppModel? = null
    private var scenario: ActivityScenario<MainActivity>? = null

    /** Added to the wall clock for the model's calls: how a test puts a rest's end where it wants it. */
    @Volatile private var offset = 0L

    @Before
    fun setUp() {
        RestTestSupport.grantNotifications()
        RestTestSupport.clearNotifications()
        record.clear()
    }

    @After
    fun tearDown() {
        scenario?.close()
        model?.close()
        scope.cancel()
        RestTestSupport.clearNotifications()
        record.clear()
    }

    private fun realModel(): LiftAppModel =
        LiftAppModel(
            bridge = RealLiftAppBridge("", "", inMemory = true),
            clock = { System.currentTimeMillis() + offset },
            zone = MutableStateFlow(OSLO),
            checkZone = {},
            scope = scope,
            restAlarm =
                AlarmManagerRestAlarm(AlarmManagerClock(context), record, takeBack = {
                    RestAlarmReceiver.takeBack(context)
                }),
            inFront = { true },
        ).also { model = it }

    /** How long the first set's rest is, from a bridge of its own that ends nothing here: the rest's length is Swift's. */
    private fun firstRestMillis(): Long =
        runBlocking {
            val probe =
                LiftAppModel(
                    RealLiftAppBridge("", "", inMemory = true),
                    { PROBE_NOW },
                    MutableStateFlow(OSLO),
                    {},
                    scope,
                    RestAlarm.None,
                    { true },
                )
            try {
                probe.skipOnboarding()
                val rest = logFirstSet(probe).live!!.dock.rest!!
                rest.endsAtMillis - rest.startedMillis
            } finally {
                withContext(SwiftThread.dispatcher) { probe.close() }
            }
        }

    private suspend fun logFirstSet(on: LiftAppModel): LiveSessionScreen {
        val started = on.session(SessionRequest.of(SessionActions.START)).ok()
        val setId = checkNotNull(started.live?.dock?.logger) { "The session is on a set" }.setID
        return on.session(SessionRequest.of(SessionActions.LOG, setID = setId, rating = Rating.JustRight.raw)).ok()
    }

    /** Starts a session and logs its first set so the rest ends [seconds] from now by the wall clock. */
    private suspend fun restEndingIn(seconds: Long): LiveSessionScreen {
        val app = realModel()
        app.skipOnboarding()
        offset = seconds * 1_000 - firstRestMillis()
        try {
            val screen = logFirstSet(app)
            val rest = checkNotNull(screen.live?.dock?.rest) { "The first set started no rest" }
            assertEquals(DockKind.Rest, screen.live?.dock?.kind)
            val away = rest.endsAtMillis - System.currentTimeMillis()
            assertTrue("The rest ends $away ms away", away in 1_000..seconds * 1_000)
            return screen
        } finally {
            offset = 0
        }
    }

    private fun waitForRestNotification(timeoutMillis: Long): Boolean {
        val until = System.currentTimeMillis() + timeoutMillis
        while (System.currentTimeMillis() < until) {
            if (RestTestSupport.restNotifications().isNotEmpty()) return true
            Thread.sleep(250)
        }
        return false
    }

    @Test
    fun aRestEndPostsTheNotificationInTheBackground() =
        RestTestSupport.withExactAlarmsAllowed {
            runBlocking {
                restEndingIn(3)
                assertTrue("The record holds the alarm", record.read() != null)
                assertTrue("Rest's up didn't arrive", waitForRestNotification(10_000))
                assertEquals("Rest's up", RestTestSupport.title(RestTestSupport.restNotifications().single()))
            }
        }

    @Test
    fun nothingIsPostedAfterTheSessionEnds() =
        RestTestSupport.withExactAlarmsAllowed {
            runBlocking {
                val screen = restEndingIn(3)
                val id = checkNotNull(screen.live).id
                val now = System.currentTimeMillis()
                app().finish(FinishRequest(id, energy = 3, soreness = 0, joints = emptyList(), tappedMillis = now)).ok()
                assertNull("Finishing clears the record", record.read())
                assertTrue("Rest's up came after the session ended", !waitForRestNotification(10_000))
            }
        }

    @Test
    fun tappingRestsUpOpensTheSessionAfterHome() =
        RestTestSupport.withExactAlarmsAllowed {
            assertTrue("Exact alarms should be allowed for the run", AlarmManagerClock(context).canScheduleExact())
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
    fun comingBackTakesRestsUpAway() =
        RestTestSupport.withExactAlarmsAllowed {
            runBlocking { restEndingIn(3) }
            assertTrue("Rest's up didn't arrive", waitForRestNotification(10_000))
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

    private fun app() = checkNotNull(model)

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

    private fun <T> BridgeResult<T>.ok(): T =
        when (this) {
            is BridgeResult.Ok -> value
            is BridgeResult.Failed -> error("A call into Swift failed: $problem")
        }

    private companion object {
        const val OSLO = "Europe/Oslo"
        const val PROBE_NOW = 1_797_066_000_000L

        /** A real rest (a warm-up's, the shortest) and the margin the alarm and the system take. */
        const val REST_WAIT = 240_000L
    }
}
