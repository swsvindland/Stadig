package dev.svindland.stadig.lift

import android.content.Intent
import android.view.View
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.click
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.ComposeTestRule
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.core.graphics.Insets
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import androidx.lifecycle.SavedStateHandle
import androidx.test.core.app.ActivityScenario
import androidx.test.espresso.Espresso
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.lift.shared.AppProblem
import dev.svindland.stadig.lift.shared.AppStatus
import dev.svindland.stadig.lift.shared.FinishRequest
import dev.svindland.stadig.lift.shared.FinishResult
import dev.svindland.stadig.lift.shared.LiftAppBridge
import dev.svindland.stadig.lift.shared.LiftAppModel
import dev.svindland.stadig.lift.shared.LiftStoreChoice
import dev.svindland.stadig.lift.shared.LiveBarScreen
import dev.svindland.stadig.lift.shared.LiveSessionScreen
import dev.svindland.stadig.lift.shared.PlanScreen
import dev.svindland.stadig.lift.shared.RealLiftAppBridge
import dev.svindland.stadig.lift.shared.RestAlarm
import dev.svindland.stadig.lift.shared.SessionActions
import dev.svindland.stadig.lift.shared.SessionRequest
import dev.svindland.stadig.lift.shared.TodayRequest
import dev.svindland.stadig.lift.shared.TodayScreen
import dev.svindland.stadig.lift.shared.TodayViewModel
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.DeviceZone
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger

/** Taps a button of the message, once it has been up for longer than a double tap takes: one made as it comes isn't for it. */
private fun ComposeTestRule.tapOnTheMessage(tag: String) {
    letADoubleTapPass()
    onNodeWithTag(tag).performClick()
}

/** The real Swift bridge, except for the reads, the taps and the session's end that are told to fail. */
private class FailsOnce(
    private val real: LiftAppBridge,
) : LiftAppBridge by real {
    val failsAStatus = AtomicBoolean(false)
    val tapsToFail = AtomicInteger(0)
    val statuses = AtomicInteger(0)
    val taps = CopyOnWriteArrayList<TodayRequest>()
    val barFails = AtomicBoolean(false)
    val todayFails = AtomicBoolean(false)
    val finishesToFail = AtomicInteger(0)
    val finishes = CopyOnWriteArrayList<FinishRequest>()
    val planFails = AtomicBoolean(false)
    val logsToFail = AtomicInteger(0)
    val logs = CopyOnWriteArrayList<SessionRequest>()

    @Volatile
    var logHeld: CompletableDeferred<Unit>? = null

    @Volatile
    var finishHeld: CompletableDeferred<Unit>? = null

    override suspend fun liveBar(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<LiveBarScreen> {
        if (barFails.get()) return BridgeResult.Failed(BridgeProblem.Storage)
        return real.liveBar(nowMillis, zoneId)
    }

    override suspend fun today(
        minutes: Int?,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<TodayScreen> {
        if (todayFails.get()) return BridgeResult.Failed(BridgeProblem.Storage)
        return real.today(minutes, nowMillis, zoneId)
    }

    override suspend fun plan(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<PlanScreen> {
        if (planFails.get()) return BridgeResult.Failed(BridgeProblem.Storage)
        return real.plan(nowMillis, zoneId)
    }

    override suspend fun session(
        request: SessionRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<LiveSessionScreen> {
        if (request.action == SessionActions.LOG) {
            logs += request
            logHeld?.await()
            if (logsToFail.getAndUpdate { maxOf(it - 1, 0) } > 0) return BridgeResult.Failed(BridgeProblem.Storage)
        }
        return real.session(request, nowMillis, zoneId)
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

    override suspend fun status(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<AppStatus> {
        statuses.incrementAndGet()
        if (failsAStatus.getAndSet(false)) return BridgeResult.Failed(BridgeProblem.Storage)
        return real.status(nowMillis, zoneId)
    }

    override suspend fun todayAnswer(
        request: TodayRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<AppStatus> {
        taps += request
        if (tapsToFail.getAndUpdate { maxOf(it - 1, 0) } > 0) return BridgeResult.Failed(BridgeProblem.Storage)
        return real.todayAnswer(request, nowMillis, zoneId)
    }
}

/** What the root says of something that failed with the app open: whether it wasn't saved or wasn't read, and what Try again does. */
class RootProblemTest {
    @get:Rule
    val rule = createComposeRule()

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private val bridge = FailsOnce(RealLiftAppBridge("", inMemory = true))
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

    /** [zoom] draws everything smaller than the phone would, which makes its screen a taller one. */
    private fun host(
        fontScale: Float? = null,
        zoom: Float = 1f,
        session: Boolean = false,
        atASet: Boolean = false,
    ) {
        runBlocking {
            model.skipOnboarding()
            if (atASet) {
                val arguments = LaunchArguments.parse(listOf("-startSession", "-sessionAt", "set"), debug = true)
                model.debugSession(checkNotNull(arguments.debugSession))
            } else if (session) {
                model.session(SessionRequest.of(SessionActions.START))
            }
        }
        val arguments = LaunchArguments.NONE.copy(uiTesting = true, startSession = session)
        rule.setContent {
            val base = LocalDensity.current
            val density = Density(base.density * zoom, fontScale ?: base.fontScale)
            CompositionLocalProvider(LocalDensity provides density) {
                StadigTheme(accent = Ink.lift) { RootScreen(model, arguments) }
            }
        }
        // The first call loads the Swift libraries: a slow emulator takes a while.
        rule.waitUntil(timeoutMillis = 30_000) { shows(if (session) "session.dock" else "today.date") }
    }

    /** Today with its page showing, to tap what the one on screen doesn't ask. */
    private fun today() = TodayViewModel(model, SavedStateHandle()).also { scope.launch { it.state.collect {} } }

    private fun waitFor(
        words: String,
        shown: Boolean = true,
    ) = rule.waitUntil(timeoutMillis = 10_000) {
        rule.onAllNodesWithText(words).fetchSemanticsNodes().isNotEmpty() == shown
    }

    @Test
    fun aTapThatFailedWasntSavedAndIsSentAgain() {
        host()
        val today = rule.runOnUiThread { today() }
        rule.waitUntil(timeoutMillis = 10_000) { today.state.value.screen != null }
        bridge.tapsToFail.set(1)
        rule.runOnUiThread { today.putWeekAway("2026-11-30") }
        waitFor(NOT_SAVED)
        rule.onAllNodesWithText(NOT_READ).assertCountEquals(0)
        rule.tapOnTheMessage("root.tryAgain")
        rule.waitUntil(timeoutMillis = 10_000) { bridge.taps.size == 2 }
        assertEquals(bridge.taps[0], bridge.taps[1])
        waitFor(NOT_SAVED, shown = false)
    }

    /** Neither is lost: the words stay past a snackbar's ten seconds and a read that failed since, and one press sends both. */
    @Test
    fun twoTapsThatFailedAreSaidUntilBothAreSaved() {
        host()
        val today = rule.runOnUiThread { today() }
        rule.waitUntil(timeoutMillis = 10_000) { today.state.value.screen != null }
        bridge.tapsToFail.set(2)
        rule.runOnUiThread {
            today.putWeekAway("2026-11-30")
            today.putWeekAway("2026-11-23")
        }
        rule.waitUntil(timeoutMillis = 10_000) { bridge.taps.size == 2 }
        waitFor(NOT_SAVED)
        val before = bridge.statuses.get()
        bridge.failsAStatus.set(true)
        rule.runOnUiThread { model.refresh() }
        rule.waitUntil(timeoutMillis = 10_000) { bridge.statuses.get() == before + 1 }
        rule.mainClock.advanceTimeBy(30_000)
        rule.onNodeWithText(NOT_SAVED).assertIsDisplayed()
        rule.onAllNodesWithText(NOT_READ).assertCountEquals(0)

        rule.tapOnTheMessage("root.tryAgain")
        rule.waitUntil(timeoutMillis = 10_000) { bridge.taps.size == 4 }
        assertEquals(bridge.taps.take(2), bridge.taps.drop(2))
        waitFor(NOT_SAVED, shown = false)
        rule.onAllNodesWithText(NOT_READ).assertCountEquals(0)
    }

    /** It wasn't saved the second time either: the words are still there, and so is the button. */
    @Test
    fun whatFailsAgainIsStillSaid() {
        host()
        val today = rule.runOnUiThread { today() }
        rule.waitUntil(timeoutMillis = 10_000) { today.state.value.screen != null }
        bridge.tapsToFail.set(2)
        rule.runOnUiThread { today.putWeekAway("2026-11-30") }
        waitFor(NOT_SAVED)
        rule.tapOnTheMessage("root.tryAgain")
        rule.waitUntil(timeoutMillis = 10_000) { bridge.taps.size == 2 }
        rule.waitForIdle()
        rule.onNodeWithText(NOT_SAVED).assertIsDisplayed()
        rule.tapOnTheMessage("root.tryAgain")
        rule.waitUntil(timeoutMillis = 10_000) { bridge.taps.size == 3 }
        waitFor(NOT_SAVED, shown = false)
    }

    /** It can stay for long, so it's under the page and not over it, where the session has its dock and setup its button. */
    @Test
    fun whatItSaysCoversNothing() {
        host()
        val page = rule.onNodeWithTag("today.screen")
        val before = page.getUnclippedBoundsInRoot()
        rule.runOnUiThread { model.say("a tap", AppProblem(BridgeProblem.Storage, write = true) {}) }
        waitFor(NOT_SAVED)
        rule.waitForIdle()
        val words = rule.onNodeWithTag("root.problem").assertIsDisplayed().getUnclippedBoundsInRoot()
        val beside = page.getUnclippedBoundsInRoot()
        assertTrue("The page ends at ${beside.bottom}, the words start at ${words.top}", beside.bottom <= words.top)
        rule.runOnUiThread { model.settle("a tap") }
        waitFor(NOT_SAVED, shown = false)
        rule.waitForIdle()
        assertEquals(before, page.getUnclippedBoundsInRoot())
    }

    /** Dismissed, it's let go and not only hidden: the next failure is said, and Try again sends only that. */
    @Test
    fun whatIsDismissedIsNotSentWithTheNext() {
        host()
        val today = rule.runOnUiThread { today() }
        rule.waitUntil(timeoutMillis = 10_000) { today.state.value.screen != null }
        bridge.tapsToFail.set(1)
        rule.runOnUiThread { today.putWeekAway("2026-11-30") }
        waitFor(NOT_SAVED)
        rule.tapOnTheMessage("root.dismiss")
        waitFor(NOT_SAVED, shown = false)
        assertEquals(1, bridge.taps.size)

        bridge.tapsToFail.set(1)
        rule.runOnUiThread { today.putWeekAway("2026-11-23") }
        waitFor(NOT_SAVED)
        rule.tapOnTheMessage("root.tryAgain")
        waitFor(NOT_SAVED, shown = false)
        assertEquals(listOf("2026-11-30", "2026-11-23", "2026-11-23"), bridge.taps.map { it.week })
    }

    /**
     * Whether any of the text is lost: a line dropped or shortened, or past its box. (`hasVisualOverflow` also counts the room a short
     * text was offered and didn't take.)
     */
    private fun TextLayoutResult.cutsOff(): Boolean =
        didOverflowHeight ||
            multiParagraph.didExceedMaxLines ||
            (0 until lineCount).any { isLineEllipsized(it) || getLineRight(it) > multiParagraph.width + 0.5f }

    /** The largest text on the narrowest phone: every word is there, on the message, and both buttons can be hit. */
    @Test
    fun itAllFitsAtTwiceTheTextSize() {
        host(fontScale = 2f)
        val both = listOf("Dismiss" to "root.dismiss", "Try again" to "root.tryAgain")
        val dismiss = both.take(1)
        val problems =
            listOf(
                Triple(NOT_SAVED, AppProblem(BridgeProblem.Storage, write = true) {}, both),
                // Nothing to try again: that's to be done in the session.
                Triple(
                    IN_THE_SESSION,
                    AppProblem(BridgeProblem.Storage, write = true, inTheSession = true) {},
                    dismiss,
                ),
                // Nor would trying again do anything for these.
                Triple(NOT_SAVED, AppProblem(BridgeProblem.InvalidInput, write = true) {}, dismiss),
                Triple(NEWER_DATA, AppProblem(BridgeProblem.NewerData, write = false) {}, dismiss),
                Triple(NOT_READ, AppProblem(BridgeProblem.Storage, write = false) {}, both),
            )
        for ((words, problem, buttons) in problems) {
            rule.runOnUiThread { model.say("it", problem) }
            waitFor(words)
            rule.waitForIdle()
            val bar = rule.onNodeWithTag("root.problem").fetchSemanticsNode().boundsInRoot
            rule.onAllNodesWithTag("root.tryAgain").assertCountEquals(buttons.size - 1)
            for (text in listOf(words) + buttons.map { it.first }) {
                val node = rule.onNodeWithText(text, useUnmergedTree = true).assertIsDisplayed()
                val laidOut = mutableListOf<TextLayoutResult>()
                val layout = node.fetchSemanticsNode().config[SemanticsActions.GetTextLayoutResult]
                rule.runOnUiThread { layout.action?.invoke(laidOut) }
                assertFalse("$text is cut off", laidOut.single().cutsOff())
                val bounds = node.fetchSemanticsNode().boundsInRoot
                val inside = bar.contains(bounds.topLeft) && bar.contains(bounds.bottomRight)
                assertTrue("$text at $bounds isn't in $bar", inside)
            }
            for ((_, button) in buttons) {
                val size = rule.onNodeWithTag(button).fetchSemanticsNode().touchBoundsInRoot
                val least = with(rule.density) { 48.dp.toPx() }
                assertTrue("$button is $size", size.width >= least && size.height >= least)
            }
        }
        rule.tapOnTheMessage("root.dismiss")
        waitFor(NOT_READ, shown = false)
    }

    /** The dock grows with the text until it scrolls. It has the page's height to go by, or it would leave the sets none. */
    @Test
    fun theSetsKeepAPlaceOverTheDock() {
        host(fontScale = 2f, session = true)

        fun assertSetsShow(whether: String) {
            rule.waitForIdle()
            val sets = bounds("session.dock").top - bounds("session.strip").bottom
            assertTrue("$whether, the sets have ${sets}px", sets >= with(rule.density) { 64.dp.toPx() })
        }
        assertSetsShow("With nothing said")
        rule.runOnUiThread { model.say("it", AppProblem(BridgeProblem.Storage, write = true) {}) }
        waitFor(NOT_SAVED)
        assertSetsShow("With the message up")
    }

    /** Another exercise's sets have no room over the dock on a short page, and a tall phone's is one with the message under it. */
    @Test
    fun theDockFoldsWhereTheMessageMakesThePageShort() {
        host(zoom = 0.8f, session = true)
        rule.onAllNodesWithTag("session.exercise")[2].performScrollTo().performClick()
        rule.waitUntil(timeoutMillis = 10_000) { shows("session.backToCurrent") }
        assertTrue("The dock is there on a tall page", shows("session.dock"))
        rule.runOnUiThread { model.say("it", AppProblem(BridgeProblem.Storage, write = true) {}) }
        waitFor(NOT_SAVED)
        rule.waitUntil(timeoutMillis = 10_000) { !shows("session.dock") }
        rule.runOnUiThread { model.dismiss() }
        rule.waitUntil(timeoutMillis = 10_000) { shows("session.dock") }
    }

    private fun shows(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    private fun waitForTag(tag: String) = rule.waitUntil("$tag is there", 10_000) { shows(tag) }

    /** A tap that's meant, not the second of two. */
    private fun tap(tag: String) {
        waitForTag(tag)
        rule.letADoubleTapPass()
        rule.onNodeWithTag(tag).performClick()
        rule.waitForIdle()
    }

    /** The session's page, whose own words are for whoever is on it, has gone by the time Swift says no. */
    @Test
    fun aFinishThatFailedWithItsPageGoneIsSaidAndSentAgain() {
        host(session = true)
        val held = CompletableDeferred<Unit>().also { bridge.finishHeld = it }
        bridge.finishesToFail.set(1)
        tap("session.options")
        tap("session.finishNow")
        tap("feedback.save")
        rule.waitUntil("It's on its way", 10_000) { bridge.finishes.size == 1 }
        Espresso.pressBack()
        waitForTag("today.resumeSession")
        rule.onAllNodesWithText(NOT_SAVED).assertCountEquals(0)
        held.complete(Unit)
        waitFor(NOT_SAVED)
        assertTrue("The session goes on", shows("today.resumeSession"))
        rule.tapOnTheMessage("root.tryAgain")
        waitForTag("today.startSession")
        waitFor(NOT_SAVED, shown = false)
        assertEquals("The same finish", bridge.finishes[0], bridge.finishes[1])
        assertEquals(2, bridge.finishes.size)
    }

    /** The page opened in its place says so for the root, and has the same button. */
    @Test
    fun aFinishThatFailedIsSaidByThePageOpenedAgain() {
        host(session = true)
        val held = CompletableDeferred<Unit>().also { bridge.finishHeld = it }
        bridge.finishesToFail.set(1)
        tap("session.options")
        tap("session.finishNow")
        tap("feedback.save")
        rule.waitUntil("It's on its way", 10_000) { bridge.finishes.size == 1 }
        Espresso.pressBack()
        waitForTag("session.accessory")
        held.complete(Unit)
        waitFor(NOT_SAVED)
        tap("session.accessory")
        waitForTag("session.dock")
        rule.waitUntil("The root says it no more", 10_000) { !shows("root.problem") }
        assertSaidOnTheSessionsPage()
        tap("session.retry")
        waitForTag("today.startSession")
        assertEquals("The same finish", List(2) { bridge.finishes[0] }, bridge.finishes.toList())
        rule.onAllNodesWithText(NOT_SAVED).assertCountEquals(0)
    }

    private fun assertSaidOnTheSessionsPage() {
        rule.onAllNodesWithText(NOT_SAVED).assertCountEquals(1)
        rule.onNode(hasText(NOT_SAVED) and hasAnyAncestor(hasTestTag("session.screen"))).assertExists()
    }

    /** The page it was tapped on has gone. The one in its place says it, until the person goes on with the session. */
    @Test
    fun aFinishThatFailsAfterTheSessionWasOpenedAgainIsSaid() {
        host(session = true, atASet = true)
        val held = CompletableDeferred<Unit>().also { bridge.finishHeld = it }
        bridge.finishesToFail.set(1)
        tap("session.options")
        tap("session.finishNow")
        tap("feedback.save")
        rule.waitUntil("It's on its way", 10_000) { bridge.finishes.size == 1 }
        Espresso.pressBack()
        tap("session.accessory")
        // What it shows is asked for behind the finish.
        waitForTag("session.screen")
        rule.waitForIdle()
        held.complete(Unit)
        waitFor(NOT_SAVED)
        waitForTag("session.dock")
        assertSaidOnTheSessionsPage()
        tap("logger.load.plus")
        waitFor(NOT_SAVED, shown = false)
        assertEquals(1, bridge.finishes.size)
    }

    /** A set that failed, and the page left and opened again before the finish. One message, one button, and both go. */
    @Test
    fun aSetAndAFinishFromTwoPagesAreSaidOnce() {
        host(session = true, atASet = true)
        bridge.logsToFail.set(1)
        bridge.finishesToFail.set(1)
        tap("logger.ratingGreen")
        waitFor(NOT_SAVED)
        assertSaidOnTheSessionsPage()
        tap("session.minimize")
        rule.waitUntil("The root says it", 10_000) { shows("root.problem") }
        rule.onAllNodesWithText(NOT_SAVED).assertCountEquals(1)
        tap("session.accessory")
        waitForTag("session.dock")
        rule.waitUntil("The page says it", 10_000) { !shows("root.problem") }
        tap("session.options")
        tap("session.finishNow")
        tap("feedback.save")
        rule.waitUntil("It failed too", 10_000) { bridge.finishes.size == 1 && shows("session.retry") }
        assertSaidOnTheSessionsPage()
        tap("session.retry")
        waitForTag("summary.screen")
        assertEquals(2 to 2, bridge.logs.size to bridge.finishes.size)
        rule.onAllNodesWithText(NOT_SAVED).assertCountEquals(0)
    }

    /** It's the person's training, and they've gone back to Today believing it's in. */
    @Test
    fun aSetThatFailedWithItsPageGoneIsSaidAndSentAgain() {
        host(session = true, atASet = true)
        val held = CompletableDeferred<Unit>().also { bridge.logHeld = it }
        bridge.logsToFail.set(1)
        tap("logger.ratingGreen")
        rule.waitUntil("It's on its way", 10_000) { bridge.logs.size == 1 }
        Espresso.pressBack()
        waitForTag("session.accessory")
        rule.onAllNodesWithText(NOT_SAVED).assertCountEquals(0)
        held.complete(Unit)
        waitFor(NOT_SAVED)
        rule.tapOnTheMessage("root.tryAgain")
        waitFor(NOT_SAVED, shown = false)
        assertEquals("The same set, once more", List(2) { bridge.logs[0] }, bridge.logs.toList())
        tap("session.accessory")
        waitForTag("rest.length")
    }

    /** The session would be recorded without the set, so it isn't yet: Try again saves the one and then the other. */
    @Test
    fun aFinishBehindASetThatFailedWaitsForIt() {
        host(session = true, atASet = true)
        val held = CompletableDeferred<Unit>().also { bridge.logHeld = it }
        bridge.logsToFail.set(1)
        tap("logger.ratingGreen")
        rule.waitUntil("It's on its way", 10_000) { bridge.logs.size == 1 }
        tap("session.options")
        tap("session.finishNow")
        tap("feedback.save")
        Espresso.pressBack()
        waitForTag("session.accessory")
        held.complete(Unit)
        waitFor(NOT_SAVED)
        rule.waitForIdle()
        assertEquals(emptyList<FinishRequest>(), bridge.finishes.toList())
        assertTrue("The session goes on", shows("session.accessory"))
        rule.tapOnTheMessage("root.tryAgain")
        waitForTag("summary.screen")
        waitFor(NOT_SAVED, shown = false)
        assertEquals(2 to 1, bridge.logs.size to bridge.finishes.size)
    }

    /** What couldn't be read comes in its button's place: here the header, with its menu under the finger. */
    @Test
    fun theSecondTapOnTryAgainIsntForWhatCameUpUnderIt() {
        host(session = true)
        bridge.todayFails.set(true)
        tap("session.minimize")
        waitForTag("today.retry")
        bridge.todayFails.set(false)
        rule.doubleTapInPlace("today.retry", within = "today.screen", at = Offset(0.93f, 0.1f)) { shows("today.add") }
        assertFalse("The menu opened", shows("today.addVacation"))
        assertTrue(shows("today.date"))
    }

    /** The page under it was read, so nothing else says that there's a session to go back to. */
    @Test
    fun aBarThatCouldntBeReadIsSaidAndReadAgain() {
        host(session = true)
        bridge.barFails.set(true)
        tap("session.minimize")
        waitForTag("today.date")
        waitFor(NOT_READ)
        assertFalse("There's no bar", shows("session.accessory"))
        bridge.barFails.set(false)
        rule.tapOnTheMessage("root.tryAgain")
        waitForTag("session.accessory")
        waitFor(NOT_READ, shown = false)
    }

    /** Neither was read. The page says so once for both, and its one button reads both. */
    @Test
    fun tryAgainOnATabReadsTheBarToo() {
        host(session = true)
        bridge.barFails.set(true)
        bridge.todayFails.set(true)
        tap("session.minimize")
        waitForTag("today.retry")
        rule.waitForIdle()
        rule.onAllNodesWithText(NOT_READ).assertCountEquals(0)
        bridge.barFails.set(false)
        bridge.todayFails.set(false)
        tap("today.retry")
        waitForTag("today.date")
        waitForTag("session.accessory")
        rule.onAllNodesWithText(NOT_READ).assertCountEquals(0)
    }

    /** Today was read, so the root said it of the bar there. Plan wasn't, and its words and its button are for both. */
    @Test
    fun tryAgainOnPlanReadsTheBarToo() {
        host(session = true)
        bridge.barFails.set(true)
        bridge.planFails.set(true)
        tap("session.minimize")
        waitFor(NOT_READ)
        tap("tab.plan")
        waitForTag("plan.retry")
        waitFor(NOT_READ, shown = false)
        bridge.barFails.set(false)
        bridge.planFails.set(false)
        tap("plan.retry")
        waitForTag("plan.eyebrow")
        waitForTag("session.accessory")
        rule.onAllNodesWithText(NOT_READ).assertCountEquals(0)
    }

    private fun bounds(tag: String) = rule.onNodeWithTag(tag).fetchSemanticsNode().boundsInRoot

    /** Swift took the same answer another way: the words are no longer so, and go without being tapped. */
    @Test
    fun whatIsSavedAfterAllIsNoLongerSaid() {
        host()
        val today = rule.runOnUiThread { today() }
        rule.waitUntil(timeoutMillis = 10_000) { today.state.value.screen != null }
        bridge.tapsToFail.set(1)
        rule.runOnUiThread { today.putWeekAway("2026-11-30") }
        waitFor(NOT_SAVED)
        rule.runOnUiThread { today.putWeekAway("2026-11-30") }
        waitFor(NOT_SAVED, shown = false)
        assertEquals(2, bridge.taps.size)
    }

    @Test
    fun aReadThatFailedIsReadAgain() {
        host()
        bridge.failsAStatus.set(true)
        rule.runOnUiThread { model.refresh() }
        waitFor(NOT_READ)
        rule.onAllNodesWithText(NOT_SAVED).assertCountEquals(0)
        val before = bridge.statuses.get()
        rule.tapOnTheMessage("root.tryAgain")
        rule.waitUntil(timeoutMillis = 10_000) { bridge.statuses.get() == before + 1 }
        waitFor(NOT_READ, shown = false)
        assertEquals(emptyList<TodayRequest>(), bridge.taps)
    }

    private companion object {
        const val NOT_SAVED = "That wasn't saved."
        const val IN_THE_SESSION = "That wasn't saved. Check the session."
        const val NOT_READ = "Couldn't read your data."
        const val NEWER_DATA = "Your data is from a newer Stadig Lift. Update the app to open it."
    }
}

/** The same through the activity: the app's model keeps what wasn't saved, so an activity made again (a rotation) says it too. */
class RootProblemRecreateTest {
    @get:Rule
    val rule = createEmptyComposeRule()

    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private var scenario: ActivityScenario<MainActivity>? = null

    @After
    fun close() {
        scenario?.close()
    }

    private fun waitFor(
        words: String,
        shown: Boolean = true,
    ) = rule.waitUntil(timeoutMillis = 30_000) {
        rule.onAllNodesWithText(words).fetchSemanticsNodes().isNotEmpty() == shown
    }

    @Test
    fun aRecreatedActivityStillSaysIt() {
        val intent =
            Intent(context, MainActivity::class.java)
                .putExtra("args", arrayOf("-inMemoryStore", "-uiTesting", "-skipOnboarding"))
        val launched = ActivityScenario.launch<MainActivity>(intent).also { scenario = it }
        rule.waitUntil(timeoutMillis = 30_000) {
            rule.onAllNodesWithTag("today.date").fetchSemanticsNodes().isNotEmpty()
        }
        val app = context.applicationContext as LiftApplication
        val model = app.model(LiftStoreChoice.InMemory, freshLaunch = false, uiTesting = true)
        val sent = AtomicInteger(0)
        rule.runOnUiThread {
            val problem =
                AppProblem(BridgeProblem.Storage, write = true) {
                    sent.incrementAndGet()
                    model.settle("a tap")
                }
            model.say("a tap", problem)
        }
        waitFor("That wasn't saved.")
        launched.recreate()
        waitFor("That wasn't saved.")
        rule.tapOnTheMessage("root.tryAgain")
        waitFor("That wasn't saved.", shown = false)
        assertEquals(1, sent.get())
    }
}

/**
 * Where the lowest thing on the screen ends, against the window's edge: one bottom inset above it, for the system's bar or the keyboard,
 * and never two. Through the activity, whose window goes under the bars. The emulator has no bar at the bottom, so the window is given
 * one; the keyboard is its own.
 */
class RootInsetsTest {
    @get:Rule
    val rule = createEmptyComposeRule()

    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private var scenario: ActivityScenario<MainActivity>? = null

    @After
    fun close() {
        scenario?.close()
    }

    private fun launch(
        vararg more: String,
        waitingFor: String,
        side: Int = 0,
    ) {
        val args = arrayOf("-inMemoryStore", "-uiTesting", "-skipOnboarding", *more)
        val intent = Intent(context, MainActivity::class.java).putExtra("args", args)
        val launched = ActivityScenario.launch<MainActivity>(intent).also { scenario = it }
        launched.onActivity { activity ->
            val content = activity.findViewById<View>(android.R.id.content)
            ViewCompat.setOnApplyWindowInsetsListener(content) { _, insets ->
                val bar = Insets.of(0, 0, side, BAR)
                WindowInsetsCompat.Builder(insets).setInsets(WindowInsetsCompat.Type.navigationBars(), bar).build()
            }
            ViewCompat.requestApplyInsets(content)
        }
        rule.waitUntil(timeoutMillis = 30_000) {
            rule.onAllNodesWithTag(waitingFor).fetchSemanticsNodes().isNotEmpty()
        }
        rule.letADoubleTapPass()
    }

    private fun model() =
        (context.applicationContext as LiftApplication)
            .model(LiftStoreChoice.InMemory, freshLaunch = false, uiTesting = true)

    private fun bounds(tag: String) = rule.onNodeWithTag(tag).fetchSemanticsNode().boundsInWindow

    /** The keyboard's height; 0 while it's away. */
    private fun keyboard(): Int {
        var height = 0
        scenario?.onActivity { activity ->
            val insets = ViewCompat.getRootWindowInsets(activity.window.decorView)
            height = insets?.getInsets(WindowInsetsCompat.Type.ime())?.bottom ?: 0
        }
        return height
    }

    /** The window's height less one bottom inset. */
    private fun edge(): Float {
        var height = 0
        scenario?.onActivity { height = it.window.decorView.height }
        return (height - maxOf(BAR, keyboard())).toFloat()
    }

    /** [page] ends at the edge with nothing to say. With something, the message does, and the page ends where the message starts. */
    private fun assertEndsAtTheEdge(page: String) {
        rule.waitForIdle()
        assertEquals("$page, with nothing to say", edge(), bounds(page).bottom, 1f)
        val model = model()
        rule.runOnUiThread { model.say("a tap", AppProblem(BridgeProblem.Storage, write = true) {}) }
        rule.waitUntil(timeoutMillis = 10_000) {
            rule.onAllNodesWithTag("root.problem").fetchSemanticsNodes().isNotEmpty()
        }
        rule.waitForIdle()
        val message = bounds("root.problem")
        assertTrue("The message has a height", message.height > 0)
        assertEquals("The message", edge(), message.bottom, 1f)
        assertEquals("$page, over the message", edge() - message.height, bounds(page).bottom, 1f)
        rule.runOnUiThread { model.dismiss() }
        rule.waitForIdle()
        assertEquals("$page, once it's dismissed", edge(), bounds(page).bottom, 1f)
    }

    /** The tabs are the lowest thing there, and Today ends where they start: it doesn't keep clear of the bar a second time. */
    @Test
    fun theTabsEndAtTheBarAndTodayAtTheTabs() {
        launch(waitingFor = "today.date")
        assertEndsAtTheEdge("tab.today")
        assertEquals(bounds("tab.today").top, bounds("today.screen").bottom, 1f)
    }

    @Test
    fun theSessionEndsAtTheBar() {
        launch("-startSession", "-sessionAt", "set", waitingFor = "logger.load.entry")
        assertEndsAtTheEdge("session.screen")
    }

    /** A phone on its side has its three buttons at one, where the bar would end: it's beside them, Resume and all. */
    @Test
    fun theSessionsBarKeepsClearOfButtonsAtTheSide() {
        launch("-startSession", "-sessionAt", "set", waitingFor = "session.minimize", side = BAR)
        rule.mainClock.advanceTimeBy(1_000)
        rule.onNodeWithTag("session.minimize").performClick()
        rule.waitUntil(timeoutMillis = 10_000) { shows("session.accessory") }
        rule.waitForIdle()
        val width =
            rule
                .onRoot()
                .fetchSemanticsNode()
                .boundsInWindow.right
        assertEquals("The bar ends at the buttons", width - BAR, bounds("session.accessory").right, 1f)
        val resume = rule.onNodeWithText("Resume", useUnmergedTree = true).fetchSemanticsNode().boundsInWindow
        assertTrue("Resume ends at ${resume.right} of $width", resume.right <= width - BAR)
    }

    /** The load in the dock being typed: the keyboard is the inset then, and the bar behind it isn't added to it. */
    @Test
    fun theSessionEndsAtTheKeyboard() {
        launch("-startSession", "-sessionAt", "set", waitingFor = "logger.load.entry")
        rule.onNodeWithTag("logger.load.entry").performClick()
        // It slides up, and the page with it: wait until the page has stopped, wherever that is.
        var last = 0f
        var still = 0
        rule.waitUntil(timeoutMillis = 20_000) {
            val now = bounds("session.screen").bottom
            still = if (keyboard() > BAR && now == last) still + 1 else 0
            last = now
            still >= 20
        }
        assertEndsAtTheEdge("session.screen")
        assertTrue("The keyboard stayed up", keyboard() > BAR)
    }

    /**
     * Dismissed or tried again, the message goes and the dock comes down under the finger. The second tap of a double tap would rate
     * the set and log it.
     */
    @Test
    fun aSecondTapOnTheMessageDoesntLogASet() {
        launch("-startSession", "-sessionAt", "set", waitingFor = "logger.load.entry")
        val model = model()
        for (button in listOf("root.dismiss", "root.tryAgain")) {
            rule.runOnUiThread {
                model.say("a tap", AppProblem(BridgeProblem.Storage, write = true) { model.settle("a tap") })
            }
            rule.waitUntil(timeoutMillis = 10_000) { shows(button) }
            // The message has been up for longer than a double tap takes.
            rule.mainClock.advanceTimeBy(1_000)
            val at = bounds(button).center
            assertTrue("The dock's ratings come down to $at", at.y > bounds("session.dock").bottom)
            rule.onRoot().performTouchInput {
                click(at)
                advanceEventTime(100)
                click(at)
            }
            rule.waitForIdle()
            assertFalse("$button took the message away", shows("root.problem"))
            assertTrue("$button's second tap logged a set", shows("logger.panel"))
        }
        // The dock is only passing over that one.
        rule.mainClock.advanceTimeBy(1_000)
        rule.onNodeWithTag("logger.ratingGreen").performClick()
        rule.waitUntil(timeoutMillis = 10_000) { !shows("logger.panel") }
    }

    private fun shows(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    private companion object {
        /** The bar's height in pixels: what the three buttons' takes on this emulator's screen. */
        const val BAR = 48
    }
}
