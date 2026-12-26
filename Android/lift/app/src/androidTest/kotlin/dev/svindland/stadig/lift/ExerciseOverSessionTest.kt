package dev.svindland.stadig.lift

import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.hapticfeedback.HapticFeedback
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.lift.shared.AppStatus
import dev.svindland.stadig.lift.shared.FinishRequest
import dev.svindland.stadig.lift.shared.FinishResult
import dev.svindland.stadig.lift.shared.LiftAppBridge
import dev.svindland.stadig.lift.shared.LiftAppModel
import dev.svindland.stadig.lift.shared.LiveSessionScreen
import dev.svindland.stadig.lift.shared.PlanAnswer
import dev.svindland.stadig.lift.shared.RealLiftAppBridge
import dev.svindland.stadig.lift.shared.RestAlarm
import dev.svindland.stadig.lift.shared.SessionActions
import dev.svindland.stadig.lift.shared.SessionRequest
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.DeviceZone
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.atomic.AtomicInteger

/** The real Swift bridge, except for a finish that's held or fails, a Set aside that fails, and a hold that's shorter. */
private class UnderThePage(
    private val real: LiftAppBridge,
) : LiftAppBridge by real {
    val finishesToFail = AtomicInteger(0)
    val asidesToFail = AtomicInteger(0)
    val finishes = CopyOnWriteArrayList<FinishRequest>()
    val stops = CopyOnWriteArrayList<SessionRequest>()

    @Volatile
    var finishHeld: CompletableDeferred<Unit>? = null

    override suspend fun session(
        request: SessionRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<LiveSessionScreen> {
        val stops = request.action == SessionActions.TEST_STOP
        if (stops) this.stops += request
        val answer = real.session(request, if (stops) minOf(nowMillis, holdEnds) else nowMillis, zoneId)
        return if (answer is BridgeResult.Ok) BridgeResult.Ok(withAShortHold(answer.value)) else answer
    }

    /** When the short hold is over. Swift counts nothing past a hold's end, but it knows only its own: on a busy phone the stop comes late. */
    @Volatile
    private var holdEnds = Long.MAX_VALUE

    /** Nobody waits a minute here. Swift counts what was held from the times it's given. */
    private fun withAShortHold(screen: LiveSessionScreen): LiveSessionScreen {
        val live = screen.live ?: return screen
        val logger = live.dock.logger ?: return screen
        val test = logger.test ?: return screen
        val started = test.holdStartedMillis?.takeIf { test.holdEndsAtMillis != null } ?: return screen
        holdEnds = started + HOLD_MILLIS
        val short = test.copy(holdEndsAtMillis = holdEnds)
        return screen.copy(live = live.copy(dock = live.dock.copy(logger = logger.copy(test = short))))
    }

    override suspend fun finishSession(
        request: FinishRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<FinishResult> {
        finishes += request
        finishHeld?.await()
        if (finishesToFail.getAndUpdate { maxOf(it - 1, 0) } > 0) return BridgeResult.Failed(BridgeProblem.Storage)
        return real.finishSession(request, nowMillis, zoneId)
    }

    override suspend fun planAnswer(
        answer: PlanAnswer,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<AppStatus> {
        if (asidesToFail.getAndUpdate { maxOf(it - 1, 0) } > 0) return BridgeResult.Failed(BridgeProblem.Storage)
        return real.planAnswer(answer, nowMillis, zoneId)
    }

    companion object {
        /** Long enough for a slow emulator to have the exercise's page up before it's over. */
        const val HOLD_MILLIS = 12_000L
    }
}

/** An exercise's page over the session's, on the main screen: what goes on under it meanwhile, and who says so. */
class ExerciseOverSessionTest {
    @get:Rule
    val rule = createComposeRule()

    /** How often the phone was felt to say that something is done. */
    private val confirmed = AtomicInteger(0)
    private val haptics =
        object : HapticFeedback {
            override fun performHapticFeedback(hapticFeedbackType: HapticFeedbackType) {
                if (hapticFeedbackType == HapticFeedbackType.Confirm) confirmed.incrementAndGet()
            }
        }

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private val bridge = UnderThePage(RealLiftAppBridge("", "", inMemory = true))
    private val model =
        LiftAppModel(
            bridge,
            System::currentTimeMillis,
            DeviceZone.zone,
            { DeviceZone.check().join() },
            scope,
            RestAlarm.None,
            { true },
        )

    @After
    fun letGo() {
        model.close()
        scope.cancel()
    }

    /** The session's page at [sessionAt], over Today. */
    private fun host(sessionAt: String) {
        runBlocking {
            model.skipOnboarding()
            val arguments = LaunchArguments.parse(listOf("-startSession", "-sessionAt", sessionAt), debug = true)
            model.debugSession(checkNotNull(arguments.debugSession))
        }
        val arguments = LaunchArguments.NONE.copy(uiTesting = true, startSession = true)
        rule.setContent {
            CompositionLocalProvider(LocalHapticFeedback provides haptics) {
                StadigTheme(accent = Ink.lift) { RootScreen(model, arguments) }
            }
        }
        waitFor("session.dock")
    }

    private fun exists(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    // The first call loads the Swift libraries: a slow emulator takes a while.
    private fun waitFor(tag: String) = rule.waitUntil("$tag is there", 30_000) { exists(tag) }

    private fun waitForNo(tag: String) = rule.waitUntil("$tag is gone", 10_000) { !exists(tag) }

    private fun waitForWords(
        words: String,
        count: Int,
    ) = rule.waitUntil("$words is said $count times", 10_000) {
        rule.onAllNodesWithText(words).fetchSemanticsNodes().size == count
    }

    /** A tap that's meant, not the second of two. */
    private fun tap(tag: String) {
        waitFor(tag)
        rule.letADoubleTapPass()
        rule.onNodeWithTag(tag).performClick()
        rule.waitForIdle()
    }

    private fun openAbout() {
        tap("session.options")
        tap("session.aboutExercise")
        waitFor("library.name")
        waitForNo("session.screen")
    }

    private fun finish() {
        tap("session.options")
        tap("session.finishNow")
        tap("feedback.save")
        rule.waitUntil("It's on its way", 10_000) { bridge.finishes.size == 1 }
    }

    /** Closed, its page would show a session that has ended. */
    @Test
    fun aSessionFinishedUnderItTakesItAway() {
        host("rest")
        val held = CompletableDeferred<Unit>().also { bridge.finishHeld = it }
        finish()
        openAbout()
        held.complete(Unit)
        waitFor("summary.done")
        waitForNo("library.detail")
        tap("summary.done")
        waitFor("today.screen")
        waitForNo("summary.screen")
        assertFalse(exists("session.screen") || exists("library.detail"))
    }

    /** Its own words for that are the session's page's, which nobody sees. Back on that, one of the two is enough. */
    @Test
    fun aFinishThatFailsUnderItIsSaidOnce() {
        host("rest")
        val held = CompletableDeferred<Unit>().also { bridge.finishHeld = it }
        bridge.finishesToFail.set(1)
        finish()
        openAbout()
        held.complete(Unit)
        waitFor("root.problem")
        assertTrue("The exercise is still there", exists("library.detail"))
        tap("library.close")
        waitFor("session.dock")
        waitForNo("root.problem")
        assertTrue("The page says it", exists("session.retry"))
    }

    /** It isn't about the session, so it's the root's to say, here and back on the session. */
    @Test
    fun aSetAsideThatFailsIsSaidByTheRootOnce() {
        host("rest")
        bridge.asidesToFail.set(1)
        openAbout()
        tap("library.setAside")
        waitForWords(NOT_SAVED, count = 1)
        assertTrue("It's as it was", exists("library.setAside"))
        tap("library.close")
        waitFor("session.dock")
        waitForNo("library.detail")
        waitForWords(NOT_SAVED, count = 1)
        assertFalse("It's nothing of the session's", exists("session.retry"))
        tap("root.tryAgain")
        waitForWords(NOT_SAVED, count = 0)
        openAbout()
        waitFor("library.allowBack")
    }

    /** Someone who reads about the hold while they're in it. */
    @Test
    fun aHoldThatRunsOutUnderItIsSaidThere() {
        host("mobility-hold")
        tap("mobilityTest.start")
        waitFor("mobilityTest.clock")
        openAbout()
        assertEquals("It's still running", emptyList<SessionRequest>(), bridge.stops.toList())
        hearThatItRanOut()
        assertTrue("The exercise is still there", exists("library.detail"))
        tap("library.close")
        waitFor("mobilityTest.held")
        saidOnce()
    }

    /** The same on the session's own page, whose clock is up at the same time. */
    @Test
    fun aHoldThatRunsOutOnItsOwnPageIsSaidOnce() {
        host("mobility-hold")
        tap("mobilityTest.start")
        waitFor("mobilityTest.clock")
        hearThatItRanOut()
        waitFor("mobilityTest.held")
        saidOnce()
    }

    private fun hearThatItRanOut() {
        rule.waitUntil("It's said", 20_000) { exists("session.holdRanOut") }
        val said =
            rule
                .onNodeWithTag("session.holdRanOut")
                .fetchSemanticsNode()
                .config
                .getOrNull(SemanticsProperties.ContentDescription)
                ?.joinToString()
                ?.replace("\u200B", "")
        assertEquals("12 seconds. That's all that counts.", said)
    }

    /** And it doesn't go on standing there, for a reader to find at the top of the next page. */
    private fun saidOnce() {
        // The page's own time, which goes only as fast as frames are asked for.
        rule.mainClock.advanceTimeBy(6_000)
        rule.waitForIdle()
        assertFalse(exists("session.holdRanOut"))
        rule.onAllNodesWithTag("mobilityTest.announcement").assertCountEquals(0)
        assertEquals("Stopped once", 1, bridge.stops.size)
        assertEquals("Felt once", 1, confirmed.get())
    }

    private companion object {
        const val NOT_SAVED = "That wasn't saved."
    }
}
