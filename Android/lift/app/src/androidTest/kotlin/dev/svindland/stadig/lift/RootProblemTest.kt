package dev.svindland.stadig.lift

import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.lifecycle.SavedStateHandle
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.lift.shared.AppStatus
import dev.svindland.stadig.lift.shared.LiftAppBridge
import dev.svindland.stadig.lift.shared.LiftAppModel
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
import org.junit.Rule
import org.junit.Test
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger

/** The real Swift bridge, except for a read or a tap that is told to fail once. */
private class FailsOnce(
    private val real: LiftAppBridge,
) : LiftAppBridge by real {
    val failsAStatus = AtomicBoolean(false)
    val failsATap = AtomicBoolean(false)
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
        if (failsATap.getAndSet(false)) return BridgeResult.Failed(BridgeProblem.Storage)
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
        bridge.failsATap.set(true)
        rule.runOnUiThread { today.putWeekAway("2026-11-30") }
        waitFor(NOT_SAVED)
        rule.onAllNodesWithText(NOT_READ).assertCountEquals(0)
        rule.onNodeWithText("Try again").performClick()
        rule.waitUntil(timeoutMillis = 10_000) { bridge.taps.size == 2 }
        assertEquals(bridge.taps[0], bridge.taps[1])
        waitFor(NOT_SAVED, shown = false)
    }

    /** Swift took the same answer another way: the words are no longer so, and go without being tapped. */
    @Test
    fun whatIsSavedAfterAllIsNoLongerSaid() {
        host()
        val today = rule.runOnUiThread { TodayViewModel(model, SavedStateHandle()) }
        rule.waitUntil(timeoutMillis = 10_000) { today.state.value.screen != null }
        bridge.failsATap.set(true)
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
