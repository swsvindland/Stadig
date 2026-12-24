package dev.svindland.stadig.macro

import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.StateRestorationTester
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.performClick
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.macro.catalog.CatalogFile
import dev.svindland.stadig.macro.shared.MacroAppBridge
import dev.svindland.stadig.macro.shared.MacroAppModel
import dev.svindland.stadig.macro.shared.MacroAppStatus
import dev.svindland.stadig.macro.shared.MacroDebugSeed
import dev.svindland.stadig.macro.shared.MacroFoodRow
import dev.svindland.stadig.macro.shared.MacroFoodsRequest
import dev.svindland.stadig.macro.shared.MacroLogRequest
import dev.svindland.stadig.macro.shared.MacroReceipt
import dev.svindland.stadig.macro.shared.RealMacroAppBridge
import dev.svindland.stadig.macro.shared.deleteFoods
import dev.svindland.stadig.macro.shared.logDay
import dev.svindland.stadig.macro.shared.undo
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.DeviceZone
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import java.io.File
import java.util.UUID
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger

/** The real Swift bridge, except for the next read or the next delete that is told to fail. */
private class FailsOnce(
    private val real: MacroAppBridge,
) : MacroAppBridge by real {
    val failsAStatus = AtomicBoolean(false)
    val statuses = AtomicInteger()
    val failsADelete = AtomicBoolean(false)
    val deletes = CopyOnWriteArrayList<MacroFoodsRequest>()

    override suspend fun status(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroAppStatus> {
        statuses.incrementAndGet()
        if (failsAStatus.getAndSet(false)) return BridgeResult.Failed(BridgeProblem.Storage)
        return real.status(nowMillis, zoneId)
    }

    override suspend fun deleteFoods(
        request: MacroFoodsRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt> {
        deletes += request
        if (failsADelete.getAndSet(false)) return BridgeResult.Failed(BridgeProblem.Storage)
        return real.deleteFoods(request, nowMillis, zoneId)
    }
}

/**
 * What the root says of a write, whichever page asked: that it failed, with Try again, and what it did, with Undo. The model holds
 * both, so a screen made again (a rotation) says them again.
 */
class RootMessagesTest {
    @get:Rule
    val rule = createComposeRule()

    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val folder = File(context.noBackupFilesDir, "root-test-${UUID.randomUUID()}")
    private val catalog = CatalogFile(folder, "test") { context.assets.open("usda.db") }
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private val bridge = FailsOnce(RealMacroAppBridge("", catalogPath = catalog::path, inMemory = true))
    private val model = MacroAppModel(bridge, { NOW }, DeviceZone.zone, { DeviceZone.check().join() }, scope)
    private val screen by lazy { StateRestorationTester(rule) }
    private lateinit var food: MacroFoodRow

    @Before
    fun theRootOverADayWithFood() {
        runBlocking { model.debugSeed(SAMPLE) }
        food = foods().first()
        screen.setContent { MacroTheme { RootScreen(model, LaunchArguments.NONE) } }
        rule.waitUntil(timeoutMillis = READY_MILLIS) { count("today.calories") == 1 }
    }

    @After
    fun letGo() {
        model.close()
        scope.cancel()
        folder.deleteRecursively()
    }

    private fun count(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().size

    private fun foods(): List<MacroFoodRow> =
        runBlocking {
            val day = model.logDay(MacroLogRequest(day = null, visit = model.logVisit)) as BridgeResult.Ok
            day.value.items.flatMap { it.meal?.foods.orEmpty() }
        }

    /** As a row's Delete does, from a page that doesn't wait for the answer. */
    private fun delete(food: MacroFoodRow = this.food) {
        val request = MacroFoodsRequest(UUID.randomUUID().toString(), listOf(food.id))
        rule.runOnUiThread { scope.launch { model.deleteFoods(request, food.fullName) } }
    }

    private fun waitFor(
        words: String,
        shown: Boolean = true,
    ) = rule.waitUntil(timeoutMillis = READY_MILLIS) {
        rule.onAllNodesWithText(words).fetchSemanticsNodes().isNotEmpty() == shown
    }

    /** The button with [words] in what the root says under [tag]. */
    private fun button(
        tag: String,
        words: String,
    ): SemanticsNodeInteraction = rule.onNode(hasText(words) and hasAnyAncestor(hasTestTag(tag)))

    @Test
    fun aFailureIsSaidByAScreenMadeAgainAndTriedAgainAsItWas() {
        bridge.failsADelete.set(true)
        delete()
        val words = "Couldn't delete ${food.fullName}"
        waitFor(words)
        // Longer than any snackbar stands.
        rule.mainClock.advanceTimeBy(30_000)
        rule.onNode(hasText(words)).assertIsDisplayed()

        screen.emulateSavedInstanceStateRestore()
        waitFor(words)
        button("root.problem", "Try again").performClick()
        waitFor(words, shown = false)
        waitFor("Deleted ${food.fullName}")
        assertEquals(2, bridge.deletes.size)
        assertEquals(bridge.deletes[0], bridge.deletes[1])
        assertEquals(emptyList<MacroFoodRow>(), foods().filter { it.id == food.id })
    }

    @Test
    fun anUndoIsStillThereOnAScreenMadeAgain() {
        delete()
        val words = "Deleted ${food.fullName}"
        waitFor(words)
        screen.emulateSavedInstanceStateRestore()
        waitFor(words)
        button("root.news", "Undo").performClick()
        waitFor(words, shown = false)
        rule.waitUntil(timeoutMillis = READY_MILLIS) { foods().any { it.id == food.id } }
    }

    /** Said for as long as a snackbar stands, and then it's over for good: a screen made again later doesn't bring it back. */
    @Test
    fun whatHasBeenSaidIsntSaidAgain() {
        delete()
        val words = "Deleted ${food.fullName}"
        waitFor(words)
        rule.mainClock.advanceTimeBy(30_000)
        waitFor(words, shown = false)
        screen.emulateSavedInstanceStateRestore()
        rule.waitForIdle()
        rule.onAllNodesWithText(words).assertCountEquals(0)
    }

    @Test
    fun whatIsDismissedIsLetGo() {
        bridge.failsADelete.set(true)
        delete()
        val words = "Couldn't delete ${food.fullName}"
        waitFor(words)
        rule.onNodeWithContentDescription("Dismiss").performClick()
        waitFor(words, shown = false)
        screen.emulateSavedInstanceStateRestore()
        rule.waitForIdle()
        rule.onAllNodesWithText(words).assertCountEquals(0)
        assertEquals(1, bridge.deletes.size)
    }

    /**
     * The first Undo is tapped as something newer is done. Swift refuses it, which is said until it's dismissed, with nothing to try
     * again; and the newer one's Undo is there beside it, and works.
     */
    @Test
    fun anUndoThatCameTooLateIsSaidAndLeavesTheNewerOne() {
        val other = foods().first { it.fullName != food.fullName }
        delete()
        waitFor("Deleted ${food.fullName}")
        val overtaken =
            checkNotNull(
                model.news.value
                    ?.receipt
                    ?.undo,
            )
        delete(other)
        waitFor("Deleted ${other.fullName}")
        rule.runOnUiThread { scope.launch { model.undo(overtaken) } }
        val words = "Couldn't undo that"
        waitFor(words)
        rule.onAllNodes(hasText("Try again") and hasAnyAncestor(hasTestTag("root.problem"))).assertCountEquals(0)

        button("root.news", "Undo").performClick()
        waitFor("Deleted ${other.fullName}", shown = false)
        rule.waitUntil(timeoutMillis = READY_MILLIS) { foods().any { it.id == other.id } }
    }

    /** The words go with the press, whatever it does: that it read again shows in the calls, and in the words when that fails too. */
    @Test
    fun aFailedReadIsSaidUntilOneWorks() {
        val words = "Couldn't read your data."
        bridge.failsAStatus.set(true)
        rule.runOnUiThread { model.refresh() }
        waitFor(words)
        val first = model.problem.value
        val read = bridge.statuses.get()

        bridge.failsAStatus.set(true)
        button("root.problem", "Try again").performClick()
        rule.waitUntil(timeoutMillis = READY_MILLIS) { model.problem.value.let { it != null && it !== first } }
        assertEquals(read + 1, bridge.statuses.get())
        waitFor(words)

        button("root.problem", "Try again").performClick()
        rule.waitUntil(timeoutMillis = READY_MILLIS) { model.problem.value == null }
        assertEquals(read + 2, bridge.statuses.get())
        waitFor(words, shown = false)
    }

    private companion object {
        /** 16 December 2026, 17:00 UTC: a Wednesday in every zone an emulator is likely to be in. */
        const val NOW = 1_797_440_400_000L

        /** The first call loads the Swift libraries: a slow emulator takes a while. */
        const val READY_MILLIS = 60_000L

        /** `-seedSampleData -seedPlan -seedToday`. */
        val SAMPLE =
            MacroDebugSeed(
                sample = true,
                plan = true,
                today = true,
                ownTargets = false,
                imperial = false,
                processed = false,
                emptyYesterday = false,
                noMeals = false,
                upcoming = false,
                longHistoryYears = null,
            )
    }
}
