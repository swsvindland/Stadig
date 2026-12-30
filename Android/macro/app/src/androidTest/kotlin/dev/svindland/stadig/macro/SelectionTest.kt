package dev.svindland.stadig.macro

import android.view.KeyEvent
import androidx.activity.ComponentActivity
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsNotSelected
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.click
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.StateRestorationTester
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.longClick
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performCustomAccessibilityActionWithLabel
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipeLeft
import androidx.compose.ui.unit.Density
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.macro.shared.MacroAppBridge
import dev.svindland.stadig.macro.shared.MacroFoodRow
import dev.svindland.stadig.macro.shared.MacroLogDay
import dev.svindland.stadig.macro.shared.MacroLogRequest
import dev.svindland.stadig.macro.shared.MacroPlaceRequest
import dev.svindland.stadig.macro.shared.MacroReceipt
import dev.svindland.stadig.macro.shared.logDay
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import java.util.concurrent.atomic.AtomicInteger

/** The app's own bridge, which counts what's sent to be placed, and whose days a test can hold. */
private class HeldDays(
    private val real: MacroAppBridge,
) : MacroAppBridge by real {
    val placements = AtomicInteger()

    /** With one, every day waits for it. */
    @Volatile var hold: CompletableDeferred<Unit>? = null

    override suspend fun logDay(
        request: MacroLogRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroLogDay> {
        hold?.await()
        return real.logDay(request, nowMillis, zoneId)
    }

    override suspend fun placeFoods(
        request: MacroPlaceRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt> {
        placements.incrementAndGet()
        return real.placeFoods(request, nowMillis, zoneId)
    }
}

/** Foods picked out on the Log tab and taken elsewhere, over the real Swift core, on Wednesday 16 December 2026. */
class SelectionTest {
    private lateinit var bridge: HeldDays

    @get:Rule(order = 0)
    val app = ModelRule { real -> HeldDays(real).also { bridge = it } }

    @get:Rule(order = 1)
    val phone = PhoneRule()

    @get:Rule(order = 2)
    val rule = createAndroidComposeRule<ComponentActivity>()

    private val screen by lazy { StateRestorationTester(rule) }

    /** The app on the Tuesday of its log, with the page's text at [fontScale]. */
    private fun open(fontScale: Float = 1f) {
        app.seed("-seedSampleData", "-seedPlan")
        val parsed = LaunchArguments.parse(listOf("-tab", "log", "-daysAgo", "1"), debug = true)
        screen.setContent {
            CompositionLocalProvider(LocalDensity provides Density(LocalDensity.current.density, fontScale)) {
                MacroTheme { RootScreen(app.model, parsed, clock = { app.now }) }
            }
        }
        // Not a food, which there can be none of before a scroll: at twice the text the day's line and the first card's head are high.
        waitFor("log.left")
        rule.letADoubleTapPass()
    }

    private fun nodes(tag: String): List<SemanticsNode> = rule.onAllNodesWithTag(tag).fetchSemanticsNodes()

    private fun waitUntil(
        what: String = "It's as it should be",
        condition: () -> Boolean,
    ) = rule.waitUntil(what, READY_MILLIS, condition)

    private fun waitFor(tag: String) = waitUntil("$tag is there") { nodes(tag).isNotEmpty() }

    private fun waitForNo(tag: String) = waitUntil("$tag has gone") { nodes(tag).isEmpty() }

    private fun waitForWords(words: String) =
        waitUntil("\"$words\" is there") {
            rule.onAllNodes(hasText(words, substring = true)).fetchSemanticsNodes().isNotEmpty()
        }

    private fun spoken(tag: String): String =
        nodes(tag)
            .single()
            .config
            .getOrNull(SemanticsProperties.ContentDescription)
            .orEmpty()
            .joinToString()

    private fun day(day: String): MacroLogDay =
        runBlocking { (app.model.logDay(MacroLogRequest(day, app.model.logVisit)) as BridgeResult.Ok).value }

    private fun foods(day: String): List<MacroFoodRow> = day(day).items.flatMap { it.meal?.foods.orEmpty() }

    /** Clear of the bar or the composer: at twice the text a card's first food can be under it with the card's top in sight. */
    private fun row(food: MacroFoodRow): SemanticsNodeInteraction {
        val said = hasTestTag("log.entry") and hasText("${food.fullName}, ${food.caption}", substring = true)
        val list = rule.onNodeWithTag("log.list")
        list.performScrollToNode(said)
        val row = rule.onAllNodes(said).onFirst()
        val foot = (nodes("selection.bar") + nodes("tab.composer")).minOf { it.boundsInRoot.top }
        val under = row.fetchSemanticsNode().let { it.positionInRoot.y + it.size.height } - foot
        if (under > 0) list.performSemanticsAction(SemanticsActions.ScrollBy) { val _ = it(0f, under) }
        return row
    }

    private fun press(tag: String) {
        rule.letADoubleTapPass()
        rule.onAllNodesWithTag(tag).onFirst().performClick()
    }

    /** Picks out the first [count] foods of the day, the first with a hold and the others with a tap. */
    private fun pick(count: Int): List<MacroFoodRow> {
        val foods = foods(TUESDAY).take(count)
        for ((index, food) in foods.withIndex()) {
            rule.letADoubleTapPass()
            row(food).performTouchInput { if (index == 0) longClick() else click() }
            waitUntil("${index + 1} picked out") {
                nodes("selection.clear").isNotEmpty() &&
                    spoken("selection.clear") == "${index + 1} selected. Clear"
            }
        }
        return foods
    }

    /** The finger's way up opens no amount. The bar takes the composer's place until the last food is let go of. */
    @Test
    fun aHoldPicksAFoodOut() {
        open()
        val food = pick(1).single()
        rule.waitForIdle()
        assertEquals(emptyList<SemanticsNode>(), nodes("amount.panel"))
        assertEquals(emptyList<SemanticsNode>(), nodes("tab.composer"))
        rule.onNodeWithTag("selection.bar").assertIsDisplayed()
        row(food).assertIsSelected()
        rule.letADoubleTapPass()
        row(food).performClick()
        waitForNo("selection.bar")
        waitFor("tab.composer")
        assertEquals(emptyList<SemanticsNode>(), nodes("amount.panel"))
    }

    @Upright(411, 823)
    @Test
    fun foodsAreMovedToTomorrowAndUndoBringsThemBack() {
        open()
        val before = foods(TUESDAY)
        val ahead = foods(THURSDAY)
        val picked = pick(2)
        press("selection.to.tomorrow")
        waitForWords("Moved 2 foods to tomorrow")
        waitForNo("selection.bar")
        assertEquals(before.map { it.id } - picked.map { it.id }.toSet(), foods(TUESDAY).map { it.id })
        assertEquals(ahead.size + 2, foods(THURSDAY).size)
        press("toast.undo")
        waitUntil { foods(TUESDAY) == before }
        assertEquals(ahead, foods(THURSDAY))
    }

    /** Each + of the page takes them there. What's copied is still picked out, for the next place. */
    @Test
    fun aCopyGoesWhereThePageSaysAndTheFoodsStayPickedOut() {
        open()
        val before = foods(TUESDAY)
        val picked = pick(1).single()
        press("selection.intent")
        waitUntil { spoken("selection.intent").startsWith("Copy") }
        val here = hasContentDescription("Copy here, ", substring = true)
        rule.onNodeWithTag("log.list").performScrollToNode(here)
        rule.letADoubleTapPass()
        rule.onAllNodes(here).onFirst().performClick()
        waitForWords("Copied 1 food to yesterday")
        waitUntil { foods(TUESDAY).size == before.size + 1 }
        assertEquals(2, foods(TUESDAY).count { it.fullName == picked.fullName && it.caption == picked.caption })
        assertEquals("1 selected. Clear", spoken("selection.clear"))
    }

    /** Copied, the foods stay picked out and the bar stays under the finger, where the second tap would be another copy. */
    @Upright(411, 823)
    @Test
    fun aDoubleTapOnTheBarMakesOneCopy() {
        open()
        val ahead = foods(THURSDAY).size
        pick(1)
        press("selection.intent")
        waitUntil { spoken("selection.intent").startsWith("Copy") }
        tapTwice { rule.onNodeWithTag("selection.to.tomorrow") }
        assertEquals(1, bridge.placements.get())
        // Meant, it's another.
        press("selection.to.tomorrow")
        waitUntil { foods(THURSDAY).size == ahead + 2 }
        assertEquals(2, bridge.placements.get())
    }

    /** So does the +, until the day has been read with the copy on it. */
    @Test
    fun aDoubleTapOnThePageMakesOneCopy() {
        open()
        val before = foods(TUESDAY).size
        pick(1)
        press("selection.intent")
        waitUntil { spoken("selection.intent").startsWith("Copy") }
        val here = hasContentDescription("Copy here, ", substring = true)
        rule.onNodeWithTag("log.list").performScrollToNode(here)
        val hold = CompletableDeferred<Unit>().also { bridge.hold = it }
        tapTwice { rule.onAllNodes(here).onFirst() }
        assertEquals(1, bridge.placements.get())
        rule.letADoubleTapPass()
        rule.onAllNodes(here).onFirst().performClick()
        waitUntil { bridge.placements.get() == 2 }
        hold.complete(Unit)
        waitUntil { foods(TUESDAY).size == before + 2 }
    }

    /**
     * The second tap is down and up as soon as the first is answered, and before anything is drawn again. The page's clock stands still for that
     * long, so it's within a double tap's time.
     */
    private fun tapTwice(what: () -> SemanticsNodeInteraction) {
        rule.letADoubleTapPass()
        rule.mainClock.autoAdvance = false
        what().performClick()
        repeat(2) { rule.mainClock.advanceTimeByFrame() }
        waitUntil { app.model.news.value != null }
        rule.runOnUiThread { }
        what().performTouchInput {
            down(center)
            up()
        }
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
    }

    /** What's under the menu holds back the second tap of the one that sent it away. */
    @Test
    fun aDoubleTapInTheBarsMenuPressesNothingBehindIt() {
        open()
        pick(1)
        press("selection.targets")
        waitFor("selection.to.tomorrow")
        rule.letADoubleTapPass()
        rule.mainClock.autoAdvance = false
        rule.onNodeWithTag("selection.to.tomorrow").performClick()
        var frames = 0
        while (nodes("selection.to.tomorrow").isNotEmpty()) {
            assertTrue("The menu stays", frames++ < 100)
            rule.mainClock.advanceTimeByFrame()
        }
        rule.onNodeWithTag("tab.plan").performClick()
        rule.mainClock.advanceTimeBy(80)
        rule.onNodeWithTag("tab.plan").assertIsNotSelected()
        rule.letADoubleTapPass()
        rule.mainClock.autoAdvance = true
        press("tab.plan")
        rule.waitForIdle()
        rule.onNodeWithTag("tab.plan").assertIsSelected()
    }

    /** From its amount, with what was set there saved before it's picked out. */
    @Test
    fun aFoodIsTakenFromItsAmount() {
        open()
        val food = foods(TUESDAY).first()
        row(food).performClick()
        waitFor("entryEditor.copy")
        press("portion.quick")
        rule.onNodeWithTag("entryEditor.copy").performScrollTo()
        press("entryEditor.copy")
        waitForNo("amount.panel")
        waitFor("selection.bar")
        val now = foods(TUESDAY).first { it.id == food.id }
        assertNotEquals(food.caption, now.caption)
        row(now).assertIsSelected()
        assertTrue(spoken("selection.intent").startsWith("Copy"))
        assertEquals("1 selected. Clear", spoken("selection.clear"))
    }

    @Upright(411, 823)
    @Test
    fun foodsAreCopiedToSeveralDays() {
        open()
        val ahead = listOf(THURSDAY, FRIDAY).map { foods(it).size }
        val picked = pick(2)
        press("selection.intent")
        press("selection.dates")
        waitFor("toDates.day")
        val turn = nodes("toDates.nextMonth").single().positionInWindow
        press("toDates.nextMonth")
        waitForWords("January 2027")
        rule.waitForIdle()
        assertEquals(
            "A week more, and still under the finger",
            turn,
            nodes("toDates.nextMonth").single().positionInWindow,
        )
        press("toDates.previousMonth")
        waitForWords("December 2026")
        for (day in listOf("December 17", "December 18")) {
            rule.letADoubleTapPass()
            rule.onNode(hasTestTag("toDates.day") and hasContentDescription(day, substring = true)).performClick()
        }
        rule.onNode(hasTestTag("toDates.done") and hasText("2 days")).assertIsDisplayed()
        // Made again meanwhile, the days are still picked.
        screen.emulateSavedInstanceStateRestore()
        waitFor("toDates.done")
        rule.onNode(hasTestTag("toDates.done") and hasText("2 days")).assertIsDisplayed()
        press("toDates.done")
        waitForWords("Copied 2 foods to 2 days")
        waitForNo("toDates")
        assertEquals(ahead.map { it + picked.size }, listOf(THURSDAY, FRIDAY).map { foods(it).size })
    }

    /** A meal's head picks out what isn't yet of it, and then lets go of it all. */
    @Test
    fun aMealIsPickedOutByItsHead() {
        open()
        val meal = checkNotNull(day(TUESDAY).items.firstNotNullOf { it.meal })
        pick(1)
        press("log.meal")
        waitUntil { spoken("selection.clear") == "${meal.foods.size} selected. Clear" }
        rule.onAllNodesWithTag("log.meal").onFirst().assertIsSelected()
        press("log.meal")
        waitForNo("selection.bar")
    }

    @Test
    fun theFoodsPickedOutAreDeletedTogether() {
        open()
        val before = foods(TUESDAY)
        pick(2)
        press("selection.delete")
        waitForNo("selection.bar")
        waitUntil { foods(TUESDAY) == before.drop(2) }
        press("toast.undo")
        waitUntil { foods(TUESDAY) == before }
    }

    /** A row isn't swiped away while foods are being picked. Back lets go of them, and stays on the page. */
    @Test
    fun backLetsGoOfThem() {
        open()
        val before = foods(TUESDAY)
        val food = pick(1).single()
        row(food).performTouchInput { swipeLeft() }
        rule.waitForIdle()
        assertEquals(before, foods(TUESDAY))
        row(food).assertIsSelected()
        InstrumentationRegistry.getInstrumentation().sendKeyDownUpSync(KeyEvent.KEYCODE_BACK)
        waitForNo("selection.bar")
        waitFor("log.entry")
    }

    /** Who doesn't know of the hold finds it among the row's actions. */
    @OptIn(ExperimentalTestApi::class)
    @Test
    fun aReaderPicksAFoodOutWithoutAHold() {
        open()
        val food = foods(TUESDAY).first()
        row(food).performCustomAccessibilityActionWithLabel("Select")
        waitFor("selection.bar")
        row(food).assertIsSelected()
        val other = foods(TUESDAY)[1]
        row(other).assertIsNotSelected()
        row(food).performCustomAccessibilityActionWithLabel("Deselect")
        waitForNo("selection.bar")
    }

    @Test
    fun thePicksAreThereAfterTheActivityIsMadeAgain() {
        open()
        pick(2)
        screen.emulateSavedInstanceStateRestore()
        waitFor("selection.bar")
        assertEquals("2 selected. Clear", spoken("selection.clear"))
    }

    /** The places fold into a menu, where each says what it is in full. */
    @Test
    fun nothingIsCutAtTwiceTheFont() {
        open(fontScale = 2f)
        pick(1)
        rule.waitForIdle()
        rule.assertNothingIsCut(atLeast = 5)
        assertEquals(emptyList<SemanticsNode>(), nodes("selection.to.tomorrow"))
        press("selection.targets")
        waitFor("selection.to.tomorrow")
        press("selection.to.tomorrow")
        waitForWords("Moved 1 food to tomorrow")
    }

    /** The month at twice the text: a sheet goes by the phone's own size. */
    @TwiceTheText
    @Test
    fun noDayIsCutAtTwiceTheText() {
        open(fontScale = 2f)
        pick(1)
        press("selection.targets")
        press("selection.dates")
        waitFor("toDates.day")
        rule.assertNothingIsCut(atLeast = 31, sheet = "toDates")
        assertTrue(nodes("toDates.day").size == 31)
    }

    private companion object {
        const val TUESDAY = "2026-12-15"
        const val THURSDAY = "2026-12-17"
        const val FRIDAY = "2026-12-18"
    }
}
