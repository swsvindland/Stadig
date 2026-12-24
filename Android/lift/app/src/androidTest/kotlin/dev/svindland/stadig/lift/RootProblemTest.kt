package dev.svindland.stadig.lift

import android.content.Intent
import android.view.View
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.core.graphics.Insets
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import androidx.lifecycle.SavedStateHandle
import androidx.test.core.app.ActivityScenario
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.lift.shared.AppProblem
import dev.svindland.stadig.lift.shared.AppStatus
import dev.svindland.stadig.lift.shared.LiftAppBridge
import dev.svindland.stadig.lift.shared.LiftAppModel
import dev.svindland.stadig.lift.shared.LiftStoreChoice
import dev.svindland.stadig.lift.shared.RealLiftAppBridge
import dev.svindland.stadig.lift.shared.RestAlarm
import dev.svindland.stadig.lift.shared.TodayRequest
import dev.svindland.stadig.lift.shared.TodayViewModel
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.DeviceZone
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
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger

/** The real Swift bridge, except for a read that is told to fail once, and the next taps. */
private class FailsOnce(
    private val real: LiftAppBridge,
) : LiftAppBridge by real {
    val failsAStatus = AtomicBoolean(false)
    val tapsToFail = AtomicInteger(0)
    val statuses = AtomicInteger(0)
    val taps = CopyOnWriteArrayList<TodayRequest>()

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

    private fun host(fontScale: Float? = null) {
        runBlocking { model.skipOnboarding() }
        rule.setContent {
            val base = LocalDensity.current
            CompositionLocalProvider(LocalDensity provides Density(base.density, fontScale ?: base.fontScale)) {
                StadigTheme(accent = Ink.lift) { RootScreen(model, LaunchArguments.NONE.copy(uiTesting = true)) }
            }
        }
        // The first call loads the Swift libraries: a slow emulator takes a while.
        rule.waitUntil(timeoutMillis = 30_000) {
            rule.onAllNodesWithTag("today.date").fetchSemanticsNodes().isNotEmpty()
        }
    }

    private fun waitFor(
        words: String,
        shown: Boolean = true,
    ) = rule.waitUntil(timeoutMillis = 10_000) {
        rule.onAllNodesWithText(words).fetchSemanticsNodes().isNotEmpty() == shown
    }

    @Test
    fun aTapThatFailedWasntSavedAndIsSentAgain() {
        host()
        val today = rule.runOnUiThread { TodayViewModel(model, SavedStateHandle()) }
        rule.waitUntil(timeoutMillis = 10_000) { today.state.value.screen != null }
        bridge.tapsToFail.set(1)
        rule.runOnUiThread { today.putWeekAway("2026-11-30") }
        waitFor(NOT_SAVED)
        rule.onAllNodesWithText(NOT_READ).assertCountEquals(0)
        rule.onNodeWithText("Try again").performClick()
        rule.waitUntil(timeoutMillis = 10_000) { bridge.taps.size == 2 }
        assertEquals(bridge.taps[0], bridge.taps[1])
        waitFor(NOT_SAVED, shown = false)
    }

    /** Neither is lost: the words stay past a snackbar's ten seconds and a read that failed since, and one press sends both. */
    @Test
    fun twoTapsThatFailedAreSaidUntilBothAreSaved() {
        host()
        val today = rule.runOnUiThread { TodayViewModel(model, SavedStateHandle()) }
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

        rule.onNodeWithText("Try again").performClick()
        rule.waitUntil(timeoutMillis = 10_000) { bridge.taps.size == 4 }
        assertEquals(bridge.taps.take(2), bridge.taps.drop(2))
        waitFor(NOT_SAVED, shown = false)
        rule.onAllNodesWithText(NOT_READ).assertCountEquals(0)
    }

    /** It wasn't saved the second time either: the words are still there, and so is the button. */
    @Test
    fun whatFailsAgainIsStillSaid() {
        host()
        val today = rule.runOnUiThread { TodayViewModel(model, SavedStateHandle()) }
        rule.waitUntil(timeoutMillis = 10_000) { today.state.value.screen != null }
        bridge.tapsToFail.set(2)
        rule.runOnUiThread { today.putWeekAway("2026-11-30") }
        waitFor(NOT_SAVED)
        rule.onNodeWithText("Try again").performClick()
        rule.waitUntil(timeoutMillis = 10_000) { bridge.taps.size == 2 }
        rule.waitForIdle()
        rule.onNodeWithText(NOT_SAVED).assertIsDisplayed()
        rule.onNodeWithText("Try again").performClick()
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
        val today = rule.runOnUiThread { TodayViewModel(model, SavedStateHandle()) }
        rule.waitUntil(timeoutMillis = 10_000) { today.state.value.screen != null }
        bridge.tapsToFail.set(1)
        rule.runOnUiThread { today.putWeekAway("2026-11-30") }
        waitFor(NOT_SAVED)
        rule.onNodeWithTag("root.dismiss").performClick()
        waitFor(NOT_SAVED, shown = false)
        assertEquals(1, bridge.taps.size)

        bridge.tapsToFail.set(1)
        rule.runOnUiThread { today.putWeekAway("2026-11-23") }
        waitFor(NOT_SAVED)
        rule.onNodeWithText("Try again").performClick()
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
        for ((words, write) in listOf(NOT_SAVED to true, NOT_READ to false)) {
            rule.runOnUiThread { model.say("it", AppProblem(BridgeProblem.Storage, write) {}) }
            waitFor(words)
            rule.waitForIdle()
            val bar = rule.onNodeWithTag("root.problem").fetchSemanticsNode().boundsInRoot
            for (text in listOf(words, "Dismiss", "Try again")) {
                val node = rule.onNodeWithText(text, useUnmergedTree = true).assertIsDisplayed()
                val laidOut = mutableListOf<TextLayoutResult>()
                val layout = node.fetchSemanticsNode().config[SemanticsActions.GetTextLayoutResult]
                rule.runOnUiThread { layout.action?.invoke(laidOut) }
                assertFalse("$text is cut off", laidOut.single().cutsOff())
                val bounds = node.fetchSemanticsNode().boundsInRoot
                val inside = bar.contains(bounds.topLeft) && bar.contains(bounds.bottomRight)
                assertTrue("$text at $bounds isn't in $bar", inside)
            }
            for (button in listOf("root.dismiss", "root.tryAgain")) {
                val size = rule.onNodeWithTag(button).fetchSemanticsNode().touchBoundsInRoot
                val least = with(rule.density) { 48.dp.toPx() }
                assertTrue("$button is $size", size.width >= least && size.height >= least)
            }
        }
        rule.onNodeWithTag("root.dismiss").performClick()
        waitFor(NOT_READ, shown = false)
    }

    /** Swift took the same answer another way: the words are no longer so, and go without being tapped. */
    @Test
    fun whatIsSavedAfterAllIsNoLongerSaid() {
        host()
        val today = rule.runOnUiThread { TodayViewModel(model, SavedStateHandle()) }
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
        rule.onNodeWithText("Try again").performClick()
        rule.waitUntil(timeoutMillis = 10_000) { bridge.statuses.get() == before + 1 }
        waitFor(NOT_READ, shown = false)
        assertEquals(emptyList<TodayRequest>(), bridge.taps)
    }

    private companion object {
        const val NOT_SAVED = "That wasn't saved."
        const val NOT_READ = "Couldn't read your data."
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
        rule.onNodeWithText("Try again").performClick()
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
    ) {
        val args = arrayOf("-inMemoryStore", "-uiTesting", "-skipOnboarding", *more)
        val intent = Intent(context, MainActivity::class.java).putExtra("args", args)
        val launched = ActivityScenario.launch<MainActivity>(intent).also { scenario = it }
        launched.onActivity { activity ->
            val content = activity.findViewById<View>(android.R.id.content)
            ViewCompat.setOnApplyWindowInsetsListener(content) { _, insets ->
                val bar = Insets.of(0, 0, 0, BAR)
                WindowInsetsCompat.Builder(insets).setInsets(WindowInsetsCompat.Type.navigationBars(), bar).build()
            }
            ViewCompat.requestApplyInsets(content)
        }
        rule.waitUntil(timeoutMillis = 30_000) {
            rule.onAllNodesWithTag(waitingFor).fetchSemanticsNodes().isNotEmpty()
        }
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

    @Test
    fun todayEndsAtTheBar() {
        launch(waitingFor = "today.date")
        assertEndsAtTheEdge("today.screen")
    }

    @Test
    fun theSessionEndsAtTheBar() {
        launch("-startSession", "-sessionAt", "set", waitingFor = "logger.load.entry")
        assertEndsAtTheEdge("session.screen")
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

    private companion object {
        /** The bar's height in pixels: what the three buttons' takes on this emulator's screen. */
        const val BAR = 48
    }
}
