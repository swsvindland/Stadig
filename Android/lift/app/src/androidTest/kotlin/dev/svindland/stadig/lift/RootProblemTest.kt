package dev.svindland.stadig.lift

import android.content.Intent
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

    private fun host() {
        runBlocking { model.skipOnboarding() }
        rule.setContent {
            StadigTheme(accent = Ink.lift) { RootScreen(model, LaunchArguments.NONE.copy(uiTesting = true)) }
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
        val words = rule.onNodeWithTag("root.snackbar").assertIsDisplayed().getUnclippedBoundsInRoot()
        val beside = page.getUnclippedBoundsInRoot()
        assertTrue("The page ends at ${beside.bottom}, the words start at ${words.top}", beside.bottom <= words.top)
        rule.runOnUiThread { model.settle("a tap") }
        waitFor(NOT_SAVED, shown = false)
        rule.waitForIdle()
        assertEquals(before, page.getUnclippedBoundsInRoot())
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
