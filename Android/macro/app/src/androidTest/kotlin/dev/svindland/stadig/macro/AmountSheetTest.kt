package dev.svindland.stadig.macro

import android.content.res.Configuration
import android.os.Build
import android.os.LocaleList
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertIsNotSelected
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.assertTextContains
import androidx.compose.ui.test.click
import androidx.compose.ui.test.hasScrollToNodeAction
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performKeyInput
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.pressKey
import androidx.compose.ui.test.swipe
import androidx.compose.ui.unit.dp
import androidx.lifecycle.SavedStateHandle
import androidx.test.filters.SdkSuppress
import dev.svindland.stadig.macro.log.LogPage
import dev.svindland.stadig.macro.shared.MacroAgain
import dev.svindland.stadig.macro.shared.MacroAgainRequest
import dev.svindland.stadig.macro.shared.MacroAmount
import dev.svindland.stadig.macro.shared.MacroAmountRequest
import dev.svindland.stadig.macro.shared.MacroAmountSave
import dev.svindland.stadig.macro.shared.MacroAmountViewModel
import dev.svindland.stadig.macro.shared.MacroAppBridge
import dev.svindland.stadig.macro.shared.MacroFoodRow
import dev.svindland.stadig.macro.shared.MacroLogRequest
import dev.svindland.stadig.macro.shared.MacroLogViewModel
import dev.svindland.stadig.macro.shared.MacroReceipt
import dev.svindland.stadig.macro.shared.amount
import dev.svindland.stadig.macro.shared.logAgain
import dev.svindland.stadig.macro.shared.logDay
import dev.svindland.stadig.macro.shared.undo
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import java.util.Locale
import java.util.UUID
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.atomic.AtomicBoolean

/** The real bridge, with a save that fails when a test asks for one. */
private class Amounts(
    private val real: MacroAppBridge,
) : MacroAppBridge by real {
    val failsASave = AtomicBoolean(false)
    val saves = CopyOnWriteArrayList<MacroAmountSave>()

    override suspend fun saveAmount(
        save: MacroAmountSave,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt> {
        saves += save
        if (failsASave.getAndSet(false)) return BridgeResult.Failed(BridgeProblem.Storage)
        return real.saveAmount(save, nowMillis, zoneId)
    }
}

/** A food's amount from its row on Log, and quick add, over the real Swift core with the sample person's log. */
class AmountSheetTest {
    private lateinit var bridge: Amounts

    @get:Rule(order = 0)
    val app = ModelRule { real -> Amounts(real).also { bridge = it } }

    @get:Rule(order = 1)
    val phone = PhoneRule()

    @get:Rule(order = 2)
    val rule = createComposeRule()

    /** The app on Log, on a Monday that has gone, or as a debug launch with these [arguments] opens it. */
    private fun open(
        vararg arguments: String = arrayOf("-tab", "log", "-daysAgo", "2"),
        locale: Locale = Locale.US,
        shows: String = "log.left",
    ) {
        app.seed("-seedSampleData", "-seedPlan")
        val parsed = LaunchArguments.parse(arguments.toList(), debug = true)
        show(locale) { RootScreen(app.model, parsed, clock = { app.now }) }
        waitFor(shows)
        rule.letADoubleTapPass()
    }

    private fun show(
        locale: Locale = Locale.US,
        content: @Composable () -> Unit,
    ) = rule.setContent {
        val base = LocalConfiguration.current
        val phones = remember(base) { Configuration(base).apply { setLocales(LocaleList(locale)) } }
        CompositionLocalProvider(LocalConfiguration provides phones) { MacroTheme { content() } }
    }

    private fun exists(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    private fun waitUntil(condition: () -> Boolean) = rule.waitUntil(timeoutMillis = READY_MILLIS, condition)

    private fun waitFor(tag: String) = waitUntil { exists(tag) }

    private fun waitUntilGone(tag: String) = waitUntil { !exists(tag) }

    private fun foods(day: String? = MONDAY): List<MacroFoodRow> =
        runBlocking { (app.model.logDay(MacroLogRequest(day, app.model.logVisit)) as BridgeResult.Ok).value }
            .items
            .flatMap { it.meal?.foods.orEmpty() }

    private fun amount(food: MacroFoodRow): MacroAmount =
        runBlocking {
            app.model.amount(
                MacroAmountRequest(food.id, food = null, meal = null, state = null, key = null),
            ) as BridgeResult.Ok
        }.value.amount!!

    /** A food of Monday's that's counted in grams. */
    private fun inGrams() = foods().first { amount(it).unit == "g" }

    private fun food(id: String) = foods().first { it.id == id }

    private fun row(food: MacroFoodRow) =
        hasTestTag("log.entry") and hasText("${food.fullName}, ${food.caption}", substring = true)

    /** Opens the amount of [food] from its row, scrolled to where neither the composer nor what was said last is over it. */
    private fun tap(food: MacroFoodRow) {
        val list = rule.onNode(hasScrollToNodeAction() and hasTestTag("log.list"))
        list.performScrollToNode(row(food))
        val at =
            rule
                .onAllNodes(row(food))[0]
                .fetchSemanticsNode()
                .boundsInRoot.center.y
        val middle =
            list
                .fetchSemanticsNode()
                .boundsInRoot.center.y
        list.performSemanticsAction(SemanticsActions.ScrollBy) { assertTrue(it(0f, at - middle)) }
        rule.waitForIdle()
        rule.onAllNodes(row(food))[0].performClick()
        waitFor("amount.summary")
        rule.letADoubleTapPass()
    }

    private fun press(tag: String) = rule.onNodeWithTag(tag).performClick()

    private fun type(vararg keys: String) = keys.forEach { press("amount.key.$it") }

    private fun spoken(tag: String): String? =
        rule
            .onNodeWithTag(tag)
            .fetchSemanticsNode()
            .config
            .getOrNull(SemanticsProperties.StateDescription)

    private fun waitForAmount(words: String) = waitUntil { spoken("amount.quantity") == words }

    // MARK: Setting it

    /** The first key replaces what's there. Swift has it in the log as the sheet goes, and the row says so. */
    @Test
    fun oneFiveNoughtAndSaveIsOnItsRow() {
        open()
        val food = inGrams()
        tap(food)
        type("1", "5", "0")
        press("entryEditor.save")
        waitUntilGone("amount.panel")
        assertEquals(
            "150",
            bridge.saves
                .single()
                .request.state
                ?.text,
        )
        assertEquals("150 g", food(food.id).caption)
        waitUntil { rule.onAllNodes(row(food(food.id))).fetchSemanticsNodes().isNotEmpty() }
        assertFalse("An amount saved says nothing", exists("toast"))
    }

    /** What's drawn is smaller than a fingertip: a touch just over a chip is still the chip's, and no other row is near enough to take it. */
    @Test
    fun aChipIsAFingertipTall() {
        open()
        tap(inGrams())
        for (tag in listOf("portion.quick", "portion.unit")) {
            val chip = rule.onAllNodesWithTag(tag)[1]
            chip.performScrollTo().assertIsNotSelected()
            chip.performTouchInput { click(Offset(centerX, -5.dp.toPx())) }
            waitUntil { runCatching { rule.onAllNodesWithTag(tag)[1].assertIsSelected() }.isSuccess }
            rule.letADoubleTapPass()
        }
        val rows =
            listOf("portion.quick", "portion.unit")
                .flatMap { rule.onAllNodesWithTag(it).fetchSemanticsNodes() }
                .map { (it.positionInRoot.y + it.size.height / 2f) / it.layoutInfo.density.density }
                .distinct()
                .sorted()
        assertTrue("$rows", rows.size >= 2 && rows.zipWithNext().all { (over, under) -> under - over >= 48f })
    }

    @Test
    fun nobodyHalvesAGram() {
        open()
        tap(inGrams())
        for (glyph in listOf("½", "¼", "¾", "⅓")) rule.onNodeWithTag("amount.key.$glyph").assertIsNotEnabled()
        rule.onNodeWithTag("amount.key.5").assertIsEnabled()
        type("0")
        waitUntil { spoken("amount.quantity") == "0 g" }
        rule.onNodeWithTag("entryEditor.save").assertIsNotEnabled()
    }

    /** A Norwegian phone's mark on the key and in the numeral, and a point in what's saved. */
    @Test
    @SdkSuppress(minSdkVersion = Build.VERSION_CODES.TIRAMISU)
    @PhoneIn("nb-NO")
    fun aCommaIsShownInNorwegian() {
        open(locale = Locale.forLanguageTag("nb-NO"))
        tap(inGrams())
        rule.onNodeWithTag("amount.key.point").assertTextContains(",")
        type("0", "point", "5")
        waitForAmount("0,5 g")
        press("entryEditor.save")
        waitUntilGone("amount.panel")
        assertEquals(
            "0.5",
            bridge.saves
                .single()
                .request.state
                ?.text,
        )
    }

    /** What a screen reader does with a ruler: a step on from where it is. */
    @Test
    fun aScreenReaderMovesTheRuler() {
        open()
        tap(inGrams())
        val info =
            rule
                .onNodeWithTag("amount.ruler")
                .fetchSemanticsNode()
                .config[SemanticsProperties.ProgressBarRangeInfo]
        val step = (info.range.endInclusive - info.range.start) / (info.steps + 1)
        val before = spoken("amount.ruler")
        val further = info.current + step
        rule.onNodeWithTag("amount.ruler").performSemanticsAction(SemanticsActions.SetProgress) { check(it(further)) }
        waitUntil { spoken("amount.ruler") != before }
        val now =
            rule
                .onNodeWithTag("amount.ruler")
                .fetchSemanticsNode()
                .config[SemanticsProperties.ProgressBarRangeInfo]
                .current
        assertEquals(step, now - info.current, step)
        assertEquals(spoken("amount.ruler"), spoken("amount.quantity"))
    }

    /** Across is the ruler's. Down is the sheet's, to scroll, and must not leave another amount behind. */
    @Test
    fun aDragDownTheRulerSetsNothing() {
        open()
        tap(inGrams())
        val before = spoken("amount.quantity")
        rule.onNodeWithTag("amount.ruler").performTouchInput {
            swipe(center, Offset(center.x + 4, center.y - 300), durationMillis = 200)
        }
        rule.waitForIdle()
        assertEquals(before, spoken("amount.quantity"))
        rule.onNodeWithTag("amount.ruler").performScrollTo().performTouchInput {
            swipe(Offset(width * 0.2f, centerY), Offset(width * 0.8f, centerY), durationMillis = 300)
        }
        waitUntil { spoken("amount.quantity") != before }
    }

    /** Digits, delete and Return, from the start: nothing has to be pressed first. */
    @OptIn(ExperimentalTestApi::class)
    @Test
    fun aKeyboardTypesTheAmount() {
        open()
        val food = inGrams()
        tap(food)
        rule.onNodeWithTag("amount.quantity").assertIsFocused().performKeyInput {
            for (key in listOf(Key.Eight, Key.Five, Key.Backspace, Key.Zero)) pressKey(key)
        }
        waitForAmount("80 g")
        rule.onNodeWithTag("amount.quantity").performKeyInput { pressKey(Key.Enter) }
        waitUntilGone("amount.panel")
        assertEquals("80 g", food(food.id).caption)
    }

    // MARK: What closes it, and what doesn't

    @Test
    fun aDoubleTapOnARowOpensItOnce() {
        open()
        val food = inGrams()
        rule.onNodeWithTag("log.list").performScrollToNode(row(food))
        rule.onAllNodes(row(food))[0].performTouchInput {
            click()
            advanceEventTime(60)
            click()
        }
        waitFor("amount.summary")
        rule.letADoubleTapPass()
        press("entryEditor.cancel")
        waitUntilGone("amount.panel")
        rule.letADoubleTapPass()
        assertFalse(exists("amount.panel"))
        assertEquals(0, bridge.saves.size)
    }

    @Test
    fun aSaveThatFailsIsSaidInTheSheet() {
        open()
        val food = inGrams()
        tap(food)
        type("9")
        bridge.failsASave.set(true)
        press("entryEditor.save")
        waitFor("amount.problem")
        rule.onNodeWithTag("amount.problem").assertTextContains("Couldn't save ${food.fullName}")
        assertFalse("The root is behind it", exists("root.problem"))
        rule.letADoubleTapPass()
        rule.onNodeWithTag("amount.tryAgain").performScrollTo().performClick()
        waitUntilGone("amount.panel")
        assertEquals("9 g", food(food.id).caption)
        assertEquals(
            2,
            bridge.saves
                .map { it.action }
                .distinct()
                .size,
        )
        assertFalse(exists("root.problem"))
    }

    /** It's taken back behind the sheet, and there's nothing left to set. */
    @Test
    fun anUndoneFoodClosesItsSheet() {
        open()
        val before = foods(day = null).map { it.id }
        val again =
            MacroAgainRequest(
                UUID.randomUUID().toString(),
                null,
                app.model.logVisit,
                MacroAgain.FOOD,
                listOf(inGrams().id),
                null,
            )
        val receipt = runBlocking { app.model.logAgain(again, null) as BridgeResult.Ok }.value
        press("log.backToToday")
        val new = foods(day = null).first { it.id !in before }
        waitUntil { rule.onAllNodes(row(new)).fetchSemanticsNodes().isNotEmpty() }
        rule.letADoubleTapPass()
        tap(new)
        rule.runOnUiThread { app.scope.launch { app.model.undo(checkNotNull(receipt.undo)) } }
        waitUntilGone("amount.panel")
        assertFalse(exists("root.problem"))
    }

    /** An amount saved has nothing to say, so what's on screen of the log before it stays, with its Undo. */
    @Test
    fun aSilentSaveLeavesTheUndoOfTheLogBefore() {
        open()
        val food = inGrams()
        val again =
            MacroAgainRequest(
                UUID.randomUUID().toString(),
                MONDAY,
                app.model.logVisit,
                MacroAgain.FOOD,
                listOf(food.id),
                null,
            )
        rule.runOnUiThread { app.scope.launch { app.model.logAgain(again, null) } }
        waitFor("toast.undo")
        rule.letADoubleTapPass()
        tap(food)
        type("7")
        press("entryEditor.save")
        waitUntilGone("amount.panel")
        waitFor("toast.undo")
        assertNotNull(app.model.news.value)
    }

    @Test
    fun deleteTakesItOutOfTheLog() {
        open()
        val food = inGrams()
        tap(food)
        rule.onNodeWithTag("entryEditor.delete").performScrollTo().performClick()
        waitUntilGone("amount.panel")
        assertTrue(foods().none { it.id == food.id })
        waitFor("toast.undo")
    }

    /** When it was eaten, as the phone writes it, opens the calendar; without a pick nothing changes. */
    @Test
    fun eatenOpensTheCalendar() {
        open()
        tap(inGrams())
        rule.onNodeWithTag("entryEditor.eaten").performScrollTo().performClick()
        waitFor("entryEditor.eaten.calendar")
    }

    /** The day would go back to today under an open sheet, after ten minutes away. */
    @Test
    fun anOpenAmountKeepsTheDay() {
        app.seed("-seedSampleData", "-seedPlan")
        val log = MacroLogViewModel(app.model, SavedStateHandle())
        val amount = MacroAmountViewModel(app.model, SavedStateHandle())
        rule.runOnUiThread { log.show(MONDAY) }
        show { LogPage(log, amount, onAdd = {}) }
        waitFor("log.entry")
        rule.letADoubleTapPass()
        assertFalse(log.midway)
        tap(foods().first())
        assertTrue(log.midway)
        press("entryEditor.cancel")
        waitUntilGone("amount.panel")
        assertFalse(log.midway)
    }

    // MARK: Room

    /** The keys and Save stay as what's over them scrolls, and a key brings the amount back into sight. */
    @Test
    @TwiceTheText
    fun atTwiceTheTextItsAllReachable() {
        open()
        tap(inGrams())
        rule.assertNothingIsCut(atLeast = 25, sheet = "amount.panel")
        rule.onNodeWithTag("entryEditor.eaten").performScrollTo()
        for (key in listOf("1", "0", "⅓")) rule.onNodeWithTag("amount.key.$key").assertIsDisplayed()
        rule.onNodeWithTag("entryEditor.save").assertIsDisplayed()
        type("4")
        waitForAmount("4 g")
        rule.waitForIdle()
        rule.onNodeWithTag("amount.quantity").assertIsDisplayed()
    }

    // MARK: Quick add

    /** As a debug launch opens it (docs/macro.md has iOS's). */
    @Test
    fun aQuickAddIsInTheLog() {
        open("-tab", "log", "-daysAgo", "2", "-log", "quickAdd", shows = "quickAdd.kcal")
        rule.onNodeWithTag("quickAdd.add").assertIsNotEnabled()
        rule.onNodeWithTag("quickAdd.kcal").assertIsFocused().performTextInput("300")
        waitUntil {
            rule
                .onAllNodes(
                    hasTestTag("quickAdd.add") and hasText("Add 300 kcal"),
                ).fetchSemanticsNodes()
                .isNotEmpty()
        }
        press("quickAdd.next")
        rule.onNodeWithTag("quickAdd.protein").assertIsFocused().performTextInput("20,5")
        rule
            .onNodeWithTag("quickAdd.name")
            .performScrollTo()
            .performClick()
            .performTextInput("Airport lunch")
        assertTrue(
            rule
                .onAllNodes(
                    hasText("Quick adds count toward Mon, Dec 14", substring = true),
                ).fetchSemanticsNodes()
                .isNotEmpty(),
        )
        waitUntil { !exists("quickAdd.next") }
        press("quickAdd.add")
        waitUntilGone("quickAdd.sheet")
        assertEquals(listOf(300), foods().filter { it.fullName == "Airport lunch" }.map { it.kcal })
    }

    @Test
    @TwiceTheText
    fun quickAddFitsAtTwiceTheText() {
        open("-log", "quickAdd", shows = "quickAdd.kcal")
        rule.assertNothingIsCut(atLeast = 10, sheet = "quickAdd.sheet")
        rule.onNodeWithTag("quickAdd.add").assertIsDisplayed()
    }

    private companion object {
        const val MONDAY = "2026-12-14"
    }
}
