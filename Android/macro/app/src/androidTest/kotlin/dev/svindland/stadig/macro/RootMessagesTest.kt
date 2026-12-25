package dev.svindland.stadig.macro

import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.StateRestorationTester
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import dev.svindland.stadig.macro.shared.MacroAgain
import dev.svindland.stadig.macro.shared.MacroAgainRequest
import dev.svindland.stadig.macro.shared.MacroAppBridge
import dev.svindland.stadig.macro.shared.MacroAppStatus
import dev.svindland.stadig.macro.shared.MacroFoodRow
import dev.svindland.stadig.macro.shared.MacroFoodsRequest
import dev.svindland.stadig.macro.shared.MacroLogRequest
import dev.svindland.stadig.macro.shared.MacroReceipt
import dev.svindland.stadig.macro.shared.MacroReceipts
import dev.svindland.stadig.macro.shared.deleteFoods
import dev.svindland.stadig.macro.shared.logAgain
import dev.svindland.stadig.macro.shared.logDay
import dev.svindland.stadig.macro.shared.undo
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import java.util.UUID
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger
import java.util.concurrent.atomic.AtomicReference

/** The real Swift bridge, except for the next read or the next delete that is told to fail. */
private class FailsOnce(
    private val real: MacroAppBridge,
) : MacroAppBridge by real {
    val failsAStatus = AtomicBoolean(false)
    val statuses = AtomicInteger()
    val failsADelete = AtomicBoolean(false)
    val deletes = CopyOnWriteArrayList<MacroFoodsRequest>()

    /** What the next delete is said to have been, in place of what it was. */
    val nextKind = AtomicReference<String>()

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
        val answer = real.deleteFoods(request, nowMillis, zoneId)
        val kind = nextKind.getAndSet(null) ?: return answer
        return if (answer is BridgeResult.Ok) BridgeResult.Ok(answer.value.copy(kind = kind)) else answer
    }
}

/**
 * What the root says of a write, whichever page asked: that it failed, with Try again, and what it did, with Undo. The model holds
 * both, so a screen made again (a rotation) says them again.
 */
class RootMessagesTest {
    private lateinit var bridge: FailsOnce

    @get:Rule(order = 0)
    val app = ModelRule { real -> FailsOnce(real).also { bridge = it } }

    @get:Rule(order = 1)
    val rule = createComposeRule()

    private val model get() = app.model
    private val screen by lazy { StateRestorationTester(rule) }
    private lateinit var food: MacroFoodRow

    @Before
    fun theRootOverADayWithFood() {
        app.seed("-seedSampleData", "-seedPlan", "-seedToday")
        food = foods().first()
        screen.setContent { MacroTheme { RootScreen(model, LaunchArguments.NONE) } }
        rule.waitUntil(timeoutMillis = READY_MILLIS) { count("today.calories") == 1 }
    }

    private fun count(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().size

    private fun meals(): List<List<MacroFoodRow>> =
        runBlocking {
            val day = model.logDay(MacroLogRequest(day = null, visit = model.logVisit)) as BridgeResult.Ok
            day.value.items.mapNotNull { it.meal?.foods }
        }

    private fun foods(): List<MacroFoodRow> = meals().flatten()

    /** As a row's Delete does, from a page that doesn't wait for the answer. */
    private fun delete(food: MacroFoodRow = this.food) {
        val request = MacroFoodsRequest(UUID.randomUUID().toString(), listOf(food.id))
        rule.runOnUiThread { app.scope.launch { model.deleteFoods(request, food.fullName) } }
    }

    private fun waitFor(
        words: String,
        shown: Boolean = true,
    ) = rule.waitUntil(timeoutMillis = READY_MILLIS) {
        rule.onAllNodesWithText(words).fetchSemanticsNodes().isNotEmpty() == shown
    }

    /** A button of what the root says. A tap as it comes isn't for it, since it can have been for what was there before. */
    private fun press(tag: String) {
        rule.letADoubleTapPass()
        rule.onNodeWithTag(tag).performClick()
    }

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
        press("root.tryAgain")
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
        press("toast.undo")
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

    /** What Swift can do and this app has no words for yet. Kept, it would be there to be said for as long as the app is open. */
    @Test
    fun whatThereAreNoWordsForIsLetGo() {
        val kinds = CopyOnWriteArrayList<String?>()
        // In place, as each is set: one that came and went between two of its turns would be missed.
        app.scope.launch(Dispatchers.Unconfined) { model.news.collect { kinds += it?.receipt?.kind } }
        bridge.nextKind.set("somethingNewer")
        delete()
        rule.waitUntil(timeoutMillis = 10_000) { kinds.size == 3 }
        assertEquals(listOf(null, "somethingNewer", null), kinds)
        assertEquals(0, count("toast"))
    }

    @Test
    fun whatIsDismissedIsLetGo() {
        bridge.failsADelete.set(true)
        delete()
        val words = "Couldn't delete ${food.fullName}"
        waitFor(words)
        press("root.dismiss")
        waitFor(words, shown = false)
        screen.emulateSavedInstanceStateRestore()
        rule.waitForIdle()
        rule.onAllNodesWithText(words).assertCountEquals(0)
        assertEquals(1, bridge.deletes.size)
    }

    /**
     * The Undo of a meal logged again is tapped as one of its foods is deleted. Swift refuses it, or it would take back the delete too,
     * which is said until it's dismissed, with nothing to try again; and the newer one's Undo is there beside it, and works.
     */
    @Test
    fun anUndoThatCameTooLateIsSaidAndLeavesTheNewerOne() {
        val before = foods().map { it.id }
        val meal = meals().first { it.size > 1 }
        val again =
            MacroAgainRequest(
                action = UUID.randomUUID().toString(),
                day = null,
                visit = model.logVisit,
                kind = MacroAgain.MEAL,
                ids = meal.map { it.id },
                toMillis = null,
            )
        rule.runOnUiThread { app.scope.launch { model.logAgain(again, name = null) } }
        rule.waitUntil(timeoutMillis = READY_MILLIS) {
            model.news.value
                ?.receipt
                ?.kind == MacroReceipts.LOGGED_AGAIN
        }
        val other = foods().first { it.id !in before }
        val overtaken =
            checkNotNull(
                model.news.value
                    ?.receipt
                    ?.undo,
            )
        delete(other)
        waitFor("Deleted ${other.fullName}")
        rule.runOnUiThread { app.scope.launch { model.undo(overtaken) } }
        val words = "Couldn't undo that"
        waitFor(words)
        rule.onAllNodesWithTag("root.tryAgain").assertCountEquals(0)

        press("toast.undo")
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
        press("root.tryAgain")
        rule.waitUntil(timeoutMillis = READY_MILLIS) { model.problem.value.let { it != null && it !== first } }
        assertEquals(read + 1, bridge.statuses.get())
        waitFor(words)

        press("root.tryAgain")
        rule.waitUntil(timeoutMillis = READY_MILLIS) { model.problem.value == null }
        assertEquals(read + 2, bridge.statuses.get())
        waitFor(words, shown = false)
    }
}
