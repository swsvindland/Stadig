package dev.svindland.stadig.macro

import android.content.res.Configuration
import android.os.Build
import android.os.LocaleList
import android.view.WindowInsets
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.ViewRootForTest
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assert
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
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.lifecycle.SavedStateHandle
import androidx.test.filters.SdkSuppress
import dev.svindland.stadig.macro.log.LogPage
import dev.svindland.stadig.macro.shared.MacroAgain
import dev.svindland.stadig.macro.shared.MacroAgainRequest
import dev.svindland.stadig.macro.shared.MacroAmount
import dev.svindland.stadig.macro.shared.MacroAmountRequest
import dev.svindland.stadig.macro.shared.MacroAmountSave
import dev.svindland.stadig.macro.shared.MacroAmountScreen
import dev.svindland.stadig.macro.shared.MacroAmountViewModel
import dev.svindland.stadig.macro.shared.MacroAppBridge
import dev.svindland.stadig.macro.shared.MacroFoodRow
import dev.svindland.stadig.macro.shared.MacroLogRequest
import dev.svindland.stadig.macro.shared.MacroLogViewModel
import dev.svindland.stadig.macro.shared.MacroQuickAdd
import dev.svindland.stadig.macro.shared.MacroQuickAddSave
import dev.svindland.stadig.macro.shared.MacroQuickAddScreen
import dev.svindland.stadig.macro.shared.MacroReceipt
import dev.svindland.stadig.macro.shared.amount
import dev.svindland.stadig.macro.shared.logAgain
import dev.svindland.stadig.macro.shared.logDay
import dev.svindland.stadig.macro.shared.undo
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import java.time.ZoneId
import java.util.Locale
import java.util.UUID
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicReference

/** The real bridge, with a save, a key or a number of a quick add that fails when a test asks for one. */
private class Amounts(
    private val real: MacroAppBridge,
) : MacroAppBridge by real {
    val failsASave = AtomicBoolean(false)
    val failsAKey = AtomicBoolean(false)
    val failsANumber = AtomicBoolean(false)
    val saves = CopyOnWriteArrayList<MacroAmountSave>()
    val adds = CopyOnWriteArrayList<MacroQuickAddSave>()

    /** What quick add had each time it was read. */
    val read = CopyOnWriteArrayList<MacroQuickAdd>()

    /** With one, the next quick add is out until it's done, and fails then. */
    val failsAnAddLate = AtomicReference<CompletableDeferred<Unit>?>(null)

    override suspend fun amount(
        request: MacroAmountRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroAmountScreen> {
        if (request.key != null && failsAKey.getAndSet(false)) return BridgeResult.Failed(BridgeProblem.Storage)
        return real.amount(request, nowMillis, zoneId)
    }

    override suspend fun quickAdd(
        typed: MacroQuickAdd,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroQuickAddScreen> {
        if (failsANumber.getAndSet(false)) return BridgeResult.Failed(BridgeProblem.Storage)
        read += typed
        return real.quickAdd(typed, nowMillis, zoneId)
    }

    override suspend fun saveQuickAdd(
        save: MacroQuickAddSave,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt> {
        adds += save
        val late = failsAnAddLate.getAndSet(null) ?: return real.saveQuickAdd(save, nowMillis, zoneId)
        late.await()
        return BridgeResult.Failed(BridgeProblem.Storage)
    }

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

    /** The phone's language once it has been changed with the app open. */
    private var phonesOwn by mutableStateOf<Locale?>(null)

    private fun show(
        locale: Locale = Locale.US,
        content: @Composable () -> Unit,
    ) = rule.setContent {
        val base = LocalConfiguration.current
        val now = phonesOwn ?: locale
        val phones = remember(base, now) { Configuration(base).apply { setLocales(LocaleList(now)) } }
        CompositionLocalProvider(LocalConfiguration provides phones) { MacroTheme { content() } }
    }

    private fun exists(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    /** One that runs out says [what] it was for, since a run elsewhere tells no more of a failure than its words. */
    private fun waitUntil(
        what: String = "It's as it should be",
        condition: () -> Boolean,
    ) = rule.waitUntil(what, READY_MILLIS, condition)

    private fun waitFor(tag: String) = waitUntil("$tag is there") { exists(tag) }

    private fun waitUntilGone(tag: String) = waitUntil("$tag is gone") { !exists(tag) }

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

    private fun waitForAmount(words: String) = waitUntil("The amount is $words") { spoken("amount.quantity") == words }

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

    /** The thumb stands at the end of the ruler, and a step from there is one from the amount all the same. */
    @Test
    fun aReaderStepsFromAnAmountPastTheRuler() {
        open()
        val food = inGrams()
        val step = checkNotNull(amount(food).ruler).step.toInt()
        tap(food)
        type("9", "0", "0", "0")
        waitForAmount("9000 g")
        for ((by, words) in listOf(-1 to "${9000 - step} g", 1 to "9000 g", 1 to "${9000 + step} g")) {
            val ruler = rule.onNodeWithTag("amount.ruler")
            val info = ruler.fetchSemanticsNode().config[SemanticsProperties.ProgressBarRangeInfo]
            val place = info.current + by * (info.range.endInclusive - info.range.start) / (info.steps + 1)
            assertTrue("There's a step to go to", place in info.range)
            ruler.performSemanticsAction(SemanticsActions.SetProgress) { check(it(place)) }
            waitForAmount(words)
        }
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

    /** The sheet can't show a key that couldn't be read, so it isn't saved either: not by the button, nor by Return. */
    @OptIn(ExperimentalTestApi::class)
    @Test
    fun aKeyThatCouldntBeReadHoldsSaveBack() {
        open()
        val food = inGrams()
        tap(food)
        bridge.failsAKey.set(true)
        type("5")
        waitFor("amount.problem")
        rule.onNodeWithTag("entryEditor.save").assertIsNotEnabled()
        rule.letADoubleTapPass()
        rule.onNodeWithTag("amount.quantity").performKeyInput { pressKey(Key.Enter) }
        rule.waitForIdle()
        assertEquals(0, bridge.saves.size)
        rule.onNodeWithTag("amount.dismiss").performScrollTo().performClick()
        waitUntilGone("amount.problem")
        rule.onNodeWithTag("entryEditor.save").assertIsEnabled()
        rule.letADoubleTapPass()
        type("6", "0")
        waitForAmount("60 g")
        press("entryEditor.save")
        waitUntilGone("amount.panel")
        assertEquals("60 g", food(food.id).caption)
    }

    /**
     * Something else moves the food while its sheet is open. What was typed is gone, which the sheet says, and it goes on from the food as
     * it is. The first key ends the words, and the ones behind it come as fast as the second tap of a double one.
     */
    @Test
    fun aFoodThatChangesBehindItSaysSoAndTheNextKeysAllCount() {
        open()
        val food = inGrams()
        tap(food)
        val before = checkNotNull(spoken("amount.quantity"))
        type("9")
        waitForAmount("9 g")
        changeBehindIt(food)
        type("5")
        waitFor("amount.changed")
        assertEquals(before, spoken("amount.quantity"))
        rule.letADoubleTapPass()
        atOnce({ type("1") }, hasCome = { !exists("amount.changed") }) { type("5", "0") }
        waitForAmount("150 g")
        assertFalse(exists("amount.changed"))
        press("entryEditor.save")
        waitUntilGone("amount.panel")
        assertEquals("150 g", food(food.id).caption)
        assertFalse(exists("root.problem"))
    }

    /** Does the [first], and [then] the next as soon as what the first does [hasCome], well within the time of a double tap. */
    private fun atOnce(
        first: () -> Unit,
        hasCome: () -> Boolean,
        then: () -> Unit,
    ) {
        rule.mainClock.autoAdvance = false
        first()
        var frames = 0
        while (!hasCome()) {
            assertTrue("It takes too long to tell", frames++ < 12)
            // For Swift's answer, which has no frames.
            Thread.sleep(100)
            rule.mainClock.advanceTimeByFrame()
        }
        then()
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
    }

    /** Moves it a minute on, from another sheet, which nobody tells this one of. */
    private fun changeBehindIt(food: MacroFoodRow) {
        val now = amount(food)
        val another = MacroAmountRequest(food.id, food = null, meal = null, now.state, key = null)
        val later = checkNotNull(now.timeMillis) + 60_000
        val save = MacroAmountSave(UUID.randomUUID().toString(), another, null, later, day = null, source = null)
        val answer = runBlocking { bridge.saveAmount(save, app.now, ZoneId.systemDefault().id) }
        assertTrue("$answer", answer is BridgeResult.Ok)
    }

    private fun bounds(tag: String) = rule.onNodeWithTag(tag).fetchSemanticsNode().boundsInRoot

    /** What's said goes with the first tap, and what was under it moves up to where the second one lands. */
    @Test
    fun aDoubleTapOnDismissSetsNothing() {
        open()
        tap(inGrams())
        type("9")
        bridge.failsASave.set(true)
        press("entryEditor.save")
        waitFor("amount.problem")
        rule.letADoubleTapPass()
        rule.onNodeWithTag("amount.dismiss").performScrollTo()
        val was = bounds("amount.dismiss")
        atOnce({ press("amount.dismiss") }, hasCome = { !exists("amount.problem") }) {
            val under =
                listOf("amount.plus", "amount.ruler").map { it to bounds(it) }.first { (_, it) ->
                    it.overlaps(was)
                }
            val at = under.second.intersect(was).center - under.second.topLeft
            rule.onNodeWithTag(under.first).performTouchInput { click(at) }
            // Where what's left doesn't fill the room, the sheet gets shorter and this comes down there.
            press("entryEditor.cancel")
        }
        rule.waitForIdle()
        assertTrue("The sheet stays", exists("amount.panel"))
        assertEquals("9 g", spoken("amount.quantity"))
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

    /** The keys stand beside the amount there: over it they left it no room, and Save none in the window. */
    @Test
    @OnItsSide
    fun onItsSideItsAllReachable() {
        open()
        val food = inGrams()
        tap(food)
        val keys = (0..9).map { "amount.key.$it" } + "amount.key.point" + "amount.key.delete"
        for (tag in keys + "amount.quantity" + "entryEditor.save") assertWhole(tag, atLeast = 40.dp)
        type("1", "5", "0")
        waitForAmount("150 g")
        assertWhole("amount.quantity", atLeast = 40.dp)
        for (tag in listOf("amount.ruler", "amount.summary", "entryEditor.delete", "entryEditor.eaten")) {
            rule.onNodeWithTag(tag).performScrollTo()
            assertWhole(tag, atLeast = 30.dp)
        }
        press("entryEditor.save")
        waitUntilGone("amount.panel")
        assertEquals("150 g", food(food.id).caption)
    }

    /** The keys are right under the amount there, and the two are in sight together. Under all of it they left it nothing. */
    @Test
    @InASplitScreen
    fun inASplitScreenItsAllReachable() {
        open()
        val food = inGrams()
        tap(food)

        fun reach(
            tag: String,
            atLeast: Dp = 40.dp,
        ) = rule.onNodeWithTag(tag).performScrollTo().also { assertWhole(tag, atLeast) }
        for (key in listOf("1", "5", "0")) reach("amount.key.$key").performClick()
        waitForAmount("150 g")
        rule.waitForIdle()
        for (tag in listOf("amount.quantity", "amount.key.9")) assertWhole(tag, atLeast = 40.dp)
        val first = rule.onNodeWithTag("amount.key.1").fetchSemanticsNode()
        val bar =
            (first.root as ViewRootForTest)
                .view.rootWindowInsets
                .getInsets(
                    WindowInsets.Type.navigationBars(),
                ).bottom
        with(first.layoutInfo.density) {
            // Three buttons at the phone's foot take 24 dp more than a line does, and the top of the first row is under the amount then.
            val shown = first.boundsInRoot.height.toDp()
            if (bar.toDp() <=
                24.dp
            ) {
                assertWhole("amount.key.1", atLeast = 40.dp)
            } else {
                assertTrue("1 for $shown", shown >= 32.dp)
            }
        }
        // And a finger finds it as it is.
        rule.onNodeWithTag("amount.key.1").performClick()
        waitForAmount("1501 g")
        reach("amount.key.delete").performClick()
        waitForAmount("150 g")
        for (tag in listOf("entryEditor.delete", "entryEditor.eaten")) reach(tag, atLeast = 30.dp)
        reach("entryEditor.save").performClick()
        waitUntilGone("amount.panel")
        assertEquals("150 g", food(food.id).caption)
    }

    /** A key that brought the amount back into sight would move with it, and a quick second nought would be an 8. */
    @Test
    @InAShortSplitScreen
    fun aKeyStaysUnderTheFingerInAShortSplitScreen() {
        open()
        openByItsAction(inGrams())
        assertAKeyStays()
    }

    /** So would one that an amount pushed down by going on to another line, as it can with a long unit and large text. */
    @Test
    @InASplitScreen
    @TwiceTheText
    fun aKeyStaysUnderTheFingerAsTheAmountGetsLong() {
        open()
        val food = foods().maxBy { amount(it).units.size }
        val units = amount(food).units
        assertTrue("Only $units", units.size > 2)
        for (at in units.indices) {
            openByItsAction(food)
            rule.onAllNodesWithTag("portion.unit")[at].performSemanticsAction(SemanticsActions.OnClick)
            rule.waitForIdle()
            rule.letADoubleTapPass()
            assertAKeyStays()
            press("entryEditor.cancel")
            waitUntilGone("amount.panel")
            rule.letADoubleTapPass()
        }
    }

    /** In a window this low the composer is over the row. */
    private fun openByItsAction(food: MacroFoodRow) {
        rule.onNode(hasScrollToNodeAction() and hasTestTag("log.list")).performScrollToNode(row(food))
        rule.onAllNodes(row(food))[0].performSemanticsAction(SemanticsActions.OnClick)
        waitFor("amount.summary")
        rule.letADoubleTapPass()
    }

    /** The nought does, from 1 to 1000 in the unit that's chosen. */
    private fun assertAKeyStays() {
        type("1")
        val key = rule.onNodeWithTag("amount.key.0")
        key.performScrollTo()
        rule.waitForIdle()
        val before = key.fetchSemanticsNode().boundsInRoot
        val amount = rule.onNodeWithTag("amount.quantity").fetchSemanticsNode().boundsInRoot
        for (typed in listOf("10", "100", "1000")) {
            key.performTouchInput { click() }
            waitUntil { spoken("amount.quantity").orEmpty().startsWith("$typed ") }
            rule.waitForIdle()
            assertEquals("0 at ${spoken("amount.quantity")}", before, key.fetchSemanticsNode().boundsInRoot)
            rule.onNodeWithTag("amount.quantity").assertIsDisplayed()
        }
        assertTrue("Under the amount at $amount, and not behind it: $before", before.top >= amount.bottom)
    }

    /** All of it is in sight, and it's as tall as it should be. */
    private fun assertWhole(
        tag: String,
        atLeast: Dp,
    ) {
        val node = rule.onNodeWithTag(tag).fetchSemanticsNode()
        val shown = node.boundsInRoot.height
        assertEquals("$tag is all in sight", node.size.height.toFloat(), shown, 1f)
        with(node.layoutInfo.density) { assertTrue("$tag is ${shown.toDp()} tall", shown.toDp() >= atLeast) }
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

    /** As the amount's: where a tap on Add does nothing, neither does Return. */
    @OptIn(ExperimentalTestApi::class)
    @Test
    fun aKeyboardsReturnAddsTheQuickAdd() {
        open("-tab", "log", "-daysAgo", "2", "-log", "quickAdd", shows = "quickAdd.kcal")
        val before = foods().size
        val field = rule.onNodeWithTag("quickAdd.kcal")
        field.assertIsFocused().performKeyInput { pressKey(Key.Enter) }
        rule.waitForIdle()
        assertEquals("With nothing typed", 0, bridge.adds.size)
        rule.letADoubleTapPass()
        field.performTextInput("310")
        waitUntil { runCatching { rule.onNodeWithTag("quickAdd.add").assertIsEnabled() }.isSuccess }
        field.performKeyInput { pressKey(Key.Enter) }
        waitUntilGone("quickAdd.sheet")
        assertEquals(before + 1, foods().size)
        assertEquals(1, bridge.adds.size)
    }

    /** Quick add with 300 kcal typed and its Add out, which fails once what's given back is done. */
    private fun anAddThatFailsLate(): CompletableDeferred<Unit> {
        open("-tab", "log", "-log", "quickAdd", shows = "quickAdd.kcal")
        rule.onNodeWithTag("quickAdd.kcal").performTextInput("300")
        waitUntil { runCatching { rule.onNodeWithTag("quickAdd.add").assertIsEnabled() }.isSuccess }
        val late = CompletableDeferred<Unit>()
        bridge.failsAnAddLate.set(late)
        press("quickAdd.add")
        waitUntil { runCatching { rule.onNodeWithTag("quickAdd.kcal").assertIsNotEnabled() }.isSuccess }
        return late
    }

    /** Nothing typed is taken while the Add is out, so nobody can type then. Once it has failed what's there can be typed on. */
    @Test
    fun anAddThatFailsLeavesWhatsTypedToGoOnWith() {
        val late = anAddThatFailsLate()
        rule.onNodeWithTag("quickAdd.name").assertIsNotEnabled()
        late.complete(Unit)
        waitFor("quickAdd.problem")
        val field = rule.onNodeWithTag("quickAdd.kcal")
        waitUntil { runCatching { field.assertIsEnabled() }.isSuccess }
        field.performTextInput("5")
        val more = hasTestTag("quickAdd.add") and hasText("Add 3,005 kcal")
        waitUntil { rule.onAllNodes(more).fetchSemanticsNodes().isNotEmpty() }
        rule.onNode(more).assertIsEnabled()
    }

    /** The phone's decimal mark changed while the Add was out: what's typed is read by it once that has failed. */
    @Test
    fun anotherMarkMeanwhileIsReadOnceTheAddHasFailed() {
        val late = anAddThatFailsLate()
        rule.runOnUiThread { phonesOwn = Locale.GERMANY }
        rule.waitForIdle()
        assertEquals(".", bridge.read.last().mark)
        late.complete(Unit)
        waitUntil { bridge.read.last().mark == "," }
        rule.onNodeWithTag("quickAdd.problem").assertExists()
    }

    /** The button says "Add 4 kcal" until 42 has been read. */
    @OptIn(ExperimentalTestApi::class)
    @Test
    fun aNumberThatCouldntBeReadHoldsAddBack() {
        open("-tab", "log", "-log", "quickAdd", shows = "quickAdd.kcal")
        val field = rule.onNodeWithTag("quickAdd.kcal")
        field.performTextInput("4")
        val add = rule.onNodeWithTag("quickAdd.add")
        waitUntil { runCatching { add.assertIsEnabled() }.isSuccess }
        bridge.failsANumber.set(true)
        field.performTextInput("2")
        waitFor("quickAdd.problem")
        add.assertIsNotEnabled()
        rule.letADoubleTapPass()
        field.performKeyInput { pressKey(Key.Enter) }
        rule.waitForIdle()
        assertEquals("By Return no more than by a tap", 0, bridge.adds.size)
        rule.letADoubleTapPass()
        rule.onNodeWithTag("quickAdd.dismiss").performScrollTo().performClick()
        waitUntil { runCatching { add.assertIsEnabled() }.isSuccess }
        add.assert(hasText("Add 42 kcal"))
    }

    @Test
    @TwiceTheText
    fun quickAddFitsAtTwiceTheText() {
        open("-log", "quickAdd", shows = "quickAdd.kcal")
        rule.assertNothingIsCut(atLeast = 10, sheet = "quickAdd.sheet")
        rule.onNodeWithTag("quickAdd.add").assertIsDisplayed()
    }

    /** The keyboard has more than half of it. Add scrolls with the fields there: at the foot it left them nothing, and was cut itself. */
    @Test
    @OnItsSide
    fun quickAddOnItsSideItsAllReachable() {
        open("-tab", "log", "-daysAgo", "2", "-log", "quickAdd", shows = "quickAdd.kcal")
        // Its sheet stands on the keyboard.
        waitUntil { bounds("quickAdd.sheet").bottom < with(rule.density) { 250.dp.toPx() } }
        waitUntil { runCatching { assertWhole("quickAdd.kcal", atLeast = 20.dp) }.isSuccess }
        rule.onNodeWithTag("quickAdd.kcal").performTextInput("300")
        rule.onNodeWithTag("quickAdd.next").performScrollTo()
        assertHasTheRoomThereIs("quickAdd.next")
        press("quickAdd.next")
        rule.onNodeWithTag("quickAdd.protein").assertIsFocused()
        waitUntil { runCatching { assertWhole("quickAdd.protein", atLeast = 20.dp) }.isSuccess }
        waitUntil { runCatching { rule.onNodeWithTag("quickAdd.add").assertIsEnabled() }.isSuccess }
        rule.onNodeWithTag("quickAdd.add").performScrollTo()
        assertHasTheRoomThereIs("quickAdd.add")
        press("quickAdd.add")
        waitUntilGone("quickAdd.sheet")
        assertTrue(foods().any { it.kcal == 300 })
    }

    /** A bar at the phone's foot leaves the sheet 48 dp under its handle, and a button is 52 high: it's in sight as far as a finger needs. */
    private fun assertHasTheRoomThereIs(tag: String) {
        val node = rule.onNodeWithTag(tag).fetchSemanticsNode()
        if (bounds("quickAdd.sheet").height >= node.size.height) return assertWhole(tag, atLeast = 48.dp)
        val shown = with(node.layoutInfo.density) { node.boundsInRoot.height.toDp() }
        assertTrue("$tag is in sight for $shown", shown >= 48.dp)
    }

    private companion object {
        const val MONDAY = "2026-12-14"
    }
}
