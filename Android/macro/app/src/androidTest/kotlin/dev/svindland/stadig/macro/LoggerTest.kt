package dev.svindland.stadig.macro

import android.os.SystemClock
import android.view.KeyEvent
import androidx.activity.ComponentActivity
import androidx.activity.enableEdgeToEdge
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.platform.ViewRootForTest
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertIsNotFocused
import androidx.compose.ui.test.assertIsNotSelected
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.click
import androidx.compose.ui.test.doubleClick
import androidx.compose.ui.test.hasAnyDescendant
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.isRoot
import androidx.compose.ui.test.junit4.StateRestorationTester
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performImeAction
import androidx.compose.ui.test.performKeyInput
import androidx.compose.ui.test.performScrollToIndex
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.pressKey
import androidx.compose.ui.test.swipe
import androidx.compose.ui.test.swipeDown
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.core.view.WindowInsetsCompat
import androidx.lifecycle.SavedStateHandle
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.design.HANDLE_ROW
import dev.svindland.stadig.design.HANDLE_WIDTH
import dev.svindland.stadig.design.forgetEnters
import dev.svindland.stadig.macro.logger.LoggerSheet
import dev.svindland.stadig.macro.shared.MacroAmountRequest
import dev.svindland.stadig.macro.shared.MacroAmountSave
import dev.svindland.stadig.macro.shared.MacroAmountScreen
import dev.svindland.stadig.macro.shared.MacroAmountViewModel
import dev.svindland.stadig.macro.shared.MacroAppBridge
import dev.svindland.stadig.macro.shared.MacroAppState
import dev.svindland.stadig.macro.shared.MacroFoodRow
import dev.svindland.stadig.macro.shared.MacroLogDay
import dev.svindland.stadig.macro.shared.MacroLogRequest
import dev.svindland.stadig.macro.shared.MacroLoggerAdd
import dev.svindland.stadig.macro.shared.MacroLoggerRequest
import dev.svindland.stadig.macro.shared.MacroLoggerScreen
import dev.svindland.stadig.macro.shared.MacroLoggerTime
import dev.svindland.stadig.macro.shared.MacroLoggerViewModel
import dev.svindland.stadig.macro.shared.MacroMealViewModel
import dev.svindland.stadig.macro.shared.MacroPickedTime
import dev.svindland.stadig.macro.shared.MacroQuickAddSave
import dev.svindland.stadig.macro.shared.MacroQuickAddViewModel
import dev.svindland.stadig.macro.shared.MacroReceipt
import dev.svindland.stadig.macro.shared.logDay
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale
import java.util.concurrent.ConcurrentLinkedQueue
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.math.roundToInt

/** The app's own bridge, whose logger a test can hold and fail, its times too, and an amount's save and a quick add's. */
private class HeldLogger(
    private val real: MacroAppBridge,
) : MacroAppBridge by real {
    val failsAnAdd = AtomicBoolean(false)
    val failsToAnswer = AtomicBoolean(false)
    val failsASave = AtomicBoolean(false)
    val failsATime = AtomicBoolean(false)
    val failsAnAmount = AtomicBoolean(false)

    /** With one, every amount waits for it. */
    @Volatile var amountHold: CompletableDeferred<Unit>? = null

    /** Whether the catalog hasn't got the food that's asked for. */
    @Volatile var hasNoFood = false
    val adds = ConcurrentLinkedQueue<MacroLoggerAdd>()

    /** The next adds each wait for one of these before they're made. */
    val addHolds = ConcurrentLinkedQueue<CompletableDeferred<Unit>>()

    /** With one, the next words are first answered with all but their best match, and in full once it's done. */
    @Volatile var lateBest: CompletableDeferred<Unit>? = null

    /** The last answer that left nothing to search for. */
    @Volatile var found: MacroLoggerScreen? = null

    override suspend fun logger(
        request: MacroLoggerRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroLoggerScreen> {
        if (failsToAnswer.get()) return BridgeResult.Failed(BridgeProblem.Storage)
        val late = lateBest.takeIf { request.text.isNotBlank() }
        if (late != null && !request.search) {
            return when (val whole = real.logger(request.copy(search = true), nowMillis, zoneId)) {
                is BridgeResult.Ok -> BridgeResult.Ok(whole.value.withoutItsBest())
                is BridgeResult.Failed -> whole
            }
        }
        late?.await()
        val answer = real.logger(request, nowMillis, zoneId)
        if (answer is BridgeResult.Ok && !answer.value.searching) found = answer.value
        return answer
    }

    private fun MacroLoggerScreen.withoutItsBest() =
        copy(
            searching = true,
            groups =
                groups
                    .map { group -> group.copy(rows = group.rows.filterNot { it.best }) }
                    .filter { it.rows.isNotEmpty() },
        )

    override suspend fun loggerAdd(
        add: MacroLoggerAdd,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt> {
        adds += add
        addHolds.poll()?.await()
        if (failsAnAdd.getAndSet(false)) return BridgeResult.Failed(BridgeProblem.Storage)
        return real.loggerAdd(add, nowMillis, zoneId)
    }

    override suspend fun amount(
        request: MacroAmountRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroAmountScreen> {
        amountHold?.await()
        if (failsAnAmount.getAndSet(false)) return BridgeResult.Failed(BridgeProblem.Storage)
        if (hasNoFood) return BridgeResult.Ok(MacroAmountScreen(amount = null, letGo = false))
        return real.amount(request, nowMillis, zoneId)
    }

    override suspend fun saveAmount(
        save: MacroAmountSave,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt> {
        if (failsASave.getAndSet(false)) return BridgeResult.Failed(BridgeProblem.Storage)
        return real.saveAmount(save, nowMillis, zoneId)
    }

    override suspend fun saveQuickAdd(
        save: MacroQuickAddSave,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReceipt> {
        if (failsASave.getAndSet(false)) return BridgeResult.Failed(BridgeProblem.Storage)
        return real.saveQuickAdd(save, nowMillis, zoneId)
    }

    override suspend fun loggerTime(
        time: MacroPickedTime,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroLoggerTime> {
        if (failsATime.getAndSet(false)) return BridgeResult.Failed(BridgeProblem.Storage)
        return real.loggerTime(time, nowMillis, zoneId)
    }
}

/**
 * The logger over the app's tabs, over the real Swift core and the catalog that ships: what it lists, what each tap in it logs and when,
 * and what stays in its field.
 */
class LoggerTest {
    private lateinit var bridge: HeldLogger

    /** Whether the logger can't be read from the app's start, which is before a test has the [bridge]. */
    private var failsFromTheStart = false

    @get:Rule(order = 0)
    val app =
        ModelRule { real ->
            HeldLogger(real).also {
                it.failsToAnswer.set(failsFromTheStart)
                bridge = it
            }
        }

    @get:Rule(order = 1)
    val phone = PhoneRule()

    @get:Rule(order = 2)
    val rule = createAndroidComposeRule<ComponentActivity>()

    private val screen by lazy { StateRestorationTester(rule) }

    /** A key takes the whole phone out of touch mode, and an Enter could pass for the first of two in the next test. */
    @After
    fun afterTheKeys() {
        InstrumentationRegistry.getInstrumentation().setInTouchMode(true)
        forgetEnters()
    }

    private fun show(vararg arguments: String) {
        app.seed("-seedSampleData", "-seedPlan", "-seedToday")
        val parsed = LaunchArguments.parse(arguments.toList(), debug = true)
        rule.runOnUiThread { rule.activity.enableEdgeToEdge() }
        screen.setContent { MacroTheme { RootScreen(app.model, parsed, clock = { app.now }) } }
    }

    /** The logger as a debug launch opens it, with [arguments] besides. */
    private fun open(vararg arguments: String) {
        show("-log", "search", *arguments)
        waitForTheLogger()
    }

    private fun waitForTheLogger() {
        waitFor("logger.search")
        waitUntil { rule.loggerStandsOnTheKeyboard() }
        waitForRows()
    }

    // MARK: What's there

    private fun nodes(tag: String): List<SemanticsNode> =
        rule.onAllNodes(hasTestTag(tag) and isPlaced).fetchSemanticsNodes()

    private fun waitUntil(
        what: String = "It's as it should be",
        condition: () -> Boolean,
    ) = rule.waitUntil(what, READY_MILLIS, condition)

    private fun waitFor(tag: String) = waitUntil("$tag is there") { nodes(tag).isNotEmpty() }

    private fun waitForNo(tag: String) = waitUntil("$tag has gone") { nodes(tag).isEmpty() }

    /** All there is to list for what's in the field is listed, and a tap on it counts. */
    private fun waitForRows() {
        waitUntil { bridge.found?.text == typed() }
        rule.letADoubleTapPass()
    }

    /** Swift says which time a chip is before it's picked. */
    private fun pickTime(tag: String) {
        press(tag)
        waitUntilPicked(tag)
    }

    private fun waitUntilPicked(tag: String) {
        bringIntoSight(tag)
        waitUntil { nodes(tag).single().config[SemanticsProperties.Selected] }
    }

    /** With the space before "PM" as any other: Android's is narrow, and the app's own is one that no line breaks at. */
    private fun SemanticsNode.said(): String =
        (
            config.getOrNull(SemanticsProperties.ContentDescription)?.joinToString()
                ?: config.getOrNull(SemanticsProperties.Text).orEmpty().joinToString { it.text }
        ).replace('\u202F', ' ').replace('\u00A0', ' ')

    private fun said(tag: String) = nodes(tag).single().said()

    private fun typed() =
        nodes("logger.search")
            .single()
            .config
            .getOrNull(SemanticsProperties.EditableText)
            ?.text

    private fun bounds(tag: String): Rect = nodes(tag).single().boundsInRoot

    /** The foods of a day as Swift has them now; null is today. */
    private fun day(day: String? = null): MacroLogDay =
        runBlocking { (app.model.logDay(MacroLogRequest(day, app.model.logVisit)) as BridgeResult.Ok).value }

    private fun foods(day: String? = null): List<MacroFoodRow> = day(day).items.flatMap { it.meal?.foods.orEmpty() }

    // MARK: What a person does

    /** Types [words], and waits until all there is for what's in the field is listed. */
    private fun type(words: String) {
        rule.onNodeWithTag("logger.search").performTextInput(words)
        waitForRows()
    }

    private fun press(tag: String) {
        rule.letADoubleTapPass()
        if (tag.startsWith("logger.")) bringIntoSight(tag)
        rule.onNodeWithTag(tag).performClick()
    }

    /** The second tap of a double tap, on whatever is there by then: [at] is in the logger's window. */
    private fun tapAtOnce(at: Offset) {
        rule.onNode(isRoot() and hasAnyDescendant(hasTestTag("logger"))).performTouchInput { click(at) }
        rule.waitForIdle()
    }

    /** What a tap at [at] is on: a row or its +, by its tag. */
    private fun under(at: Offset): String? =
        listOf(
            "logger.addFood",
            "logger.logMeal",
            "logger.logAgain",
            "logger.sameAsUsual",
            "logger.food",
            "logger.recent",
        ).firstOrNull { tag -> nodes(tag).any { at in it.boundsInWindow } }

    /** What's over and under the rows goes with them where they have little room, as on the emulator with the keyboard up. */
    private fun bringIntoSight(tag: String) {
        val there = nodes(tag).singleOrNull()
        if (there != null && there.boundsInRoot.height >= there.size.height) return
        rule.onNodeWithTag("logger.results").performScrollToNode(hasTestTag(tag) and isPlaced)
    }

    /** The day and the time it logs at, which are in sight. */
    private fun whenItLogs(): String {
        waitUntil {
            nodes("logger.when").singleOrNull()?.let { it.boundsInWindow.height.roundToInt() == it.size.height } ==
                true
        }
        return said("logger.when")
    }

    /** Taps the first hour that the Log tab of [TUESDAY] offers, and gives its time. */
    private fun pressAnHour(): Long {
        val hour = day(TUESDAY).items.firstNotNullOf { it.hours?.offered?.firstOrNull() }
        val tag = "log.add.${at(hour).hour}"
        rule.onNodeWithTag("log.list").performScrollToNode(hasTestTag(tag))
        press(tag)
        return hour
    }

    private fun at(millis: Long) = Instant.ofEpochMilli(millis).atZone(ZoneId.systemDefault())

    /** The phone's own, which the window in front has. */
    private fun back() {
        rule.waitForIdle()
        InstrumentationRegistry.getInstrumentation().sendKeyDownUpSync(KeyEvent.KEYCODE_BACK)
    }

    // MARK: Logging

    /** Searched for, logged by its +, said over the field with its Undo, in the meal so far, and taken back. */
    @Test
    fun aFoodIsFoundLoggedAndUndone() {
        open()
        rule.onNodeWithTag("logger.search").assertIsFocused()
        val before = foods()
        type("chicken")
        rule.letADoubleTapPass()
        rule.onAllNodesWithTag("logger.addFood").onFirst().performTouchInput { doubleClick() }
        waitFor("toast.undo")
        waitUntil { typed() == "" }
        rule.waitForIdle()
        assertEquals("a double tap is one", 1, bridge.adds.size)
        val logged = (foods() - before.toSet()).single()
        rule.onNodeWithTag("logger.search").assertIsFocused()
        assertTrue("${bounds("toast")} over the field", bounds("toast").bottom <= bounds("logger.search").top)
        waitUntil { said("logger.meal").contains(logged.fullName) }

        press("toast.undo")
        waitUntil { foods() == before }
        waitUntil { nodes("logger.meal").none { it.said().contains(logged.fullName) } }
    }

    /** Types "chicken", for which the best match isn't there until this is done. Without the keyboard the foot isn't one of the rows. */
    private fun typeWithTheBestLate(withKeyboard: Boolean): CompletableDeferred<Unit> {
        open()
        if (!withKeyboard) {
            back()
            waitUntil { !isKeyboardUp() }
        }
        val late = CompletableDeferred<Unit>()
        bridge.lateBest = late
        rule.onNodeWithTag("logger.search").performTextInput("chicken")
        waitUntil { nodes("logger.food").any { it.said().contains("chicken", ignoreCase = true) } }
        rule.waitForIdle()
        assertTrue("The best one isn't there yet", nodes("logger.food").none { it.said().contains("Return logs it") })
        return late
    }

    /** The person's own foods are listed at once, and the catalog's a beat later. A better match comes in under them, and is seen. */
    @Test
    fun aBetterMatchThatComesLaterIsInSight() {
        val late = typeWithTheBestLate(withKeyboard = false)
        late.complete(Unit)
        waitForRows()
        val best = nodes("logger.food").singleOrNull { it.said().contains("Return logs it") }
        assertEquals("All of it", best?.size?.height, best?.boundsInRoot?.height?.toInt())
    }

    /** What's read further up stays where it is as the rest comes in. */
    @Test
    fun aRowFurtherUpKeepsItsPlace() {
        val late = typeWithTheBestLate(withKeyboard = true)
        rule.onNodeWithTag("logger.results").performTouchInput { swipeDown() }
        waitUntilTheKeyboardIsDown()
        val read = nodes("logger.food").last()
        late.complete(Unit)
        waitForRows()
        val still = nodes("logger.food").single { it.said() == read.said() }
        assertEquals(read.boundsInRoot, still.boundsInRoot)
    }

    /** The next food is typed while the last one's Undo is there, and the one that Return logs is in sight over it. */
    @Test
    fun theBestMatchStandsOverTheUndo() {
        open()
        back()
        waitUntil { !isKeyboardUp() }
        type("banana")
        rule.onNodeWithTag("logger.search").performImeAction()
        waitFor("toast.undo")
        waitUntil { typed() == "" }
        type("egg")
        rule.waitForIdle()
        val best = nodes("logger.food").first { it.said().contains("Return logs it") }
        assertEquals("All of it", best.size.height, best.boundsInRoot.height.toInt())
        assertTrue("${best.boundsInRoot} over ${bounds("toast")}", best.boundsInRoot.bottom <= bounds("toast").top)
    }

    /** From the keyboard on the screen and from one on a desk, with the first of the two still on its way or in. */
    @OptIn(ExperimentalTestApi::class)
    @Test
    fun returnTwiceLogsOnce() {
        open()
        val before = foods()
        type("banana")
        val hold = CompletableDeferred<Unit>().also(bridge.addHolds::add)
        rule.onNodeWithTag("logger.search").performImeAction()
        rule.onNodeWithTag("logger.search").performImeAction()
        hold.complete(Unit)
        waitUntil { typed() == "" }
        rule.waitForIdle()
        assertEquals(1, bridge.adds.size)
        assertEquals(before.size + 1, foods().size)

        type("banana")
        rule.onNodeWithTag("logger.search").performKeyInput {
            pressKey(Key.Enter)
            pressKey(Key.Enter)
        }
        waitUntil { typed() == "" }
        rule.waitForIdle()
        assertEquals(before.size + 2, foods().size)
        rule.onNodeWithTag("logger.search").assertIsFocused()
    }

    /** What was typed while it went in stays. */
    @Test
    fun wordsTypedSinceArentCleared() {
        open()
        val before = foods()
        type("banana")
        val hold = CompletableDeferred<Unit>().also(bridge.addHolds::add)
        rule.onNodeWithTag("logger.search").performImeAction()
        rule.onNodeWithTag("logger.search").performTextInput(" bread")
        hold.complete(Unit)
        waitUntil { foods().size == before.size + 1 }
        rule.waitForIdle()
        assertEquals("banana bread", typed())
    }

    /** The words stay, it's said over the field, and Try again there logs them once. */
    @Test
    fun whatFailedLeavesItsWords() {
        open()
        val before = foods()
        type("banana")
        bridge.failsAnAdd.set(true)
        rule.onNodeWithTag("logger.search").performImeAction()
        waitFor("logger.problem")
        assertEquals("banana", typed())
        assertTrue(bounds("logger.problem").bottom <= bounds("logger.search").top)
        press("logger.problem.tryAgain")
        waitUntil { typed() == "" }
        waitForNo("logger.problem")
        assertEquals(before.size + 1, foods().size)
        assertEquals("Trying again is the same tap", 1, bridge.adds.distinctBy { it.action }.size)
    }

    /** The rows change by themselves as the last letter's answer comes, and hold a tap back for a moment. The arrow isn't one of them. */
    @Test
    fun theArrowLogsTheMomentTheWordsAreTyped() {
        open()
        val before = foods()
        rule.onNodeWithTag("logger.search").performTextInput("banan")
        // The arrow has come up by itself too, with the first letter.
        rule.letADoubleTapPass()
        rule.onNodeWithTag("logger.search").performTextInput("a")
        waitUntil { bridge.found?.text == "banana" }
        rule.onNodeWithTag("logger.send").performClick()
        waitUntil { foods().size == before.size + 1 }
        waitUntil { typed() == "" }
        assertEquals("banana", bridge.adds.single().text)
    }

    /** What's said comes in over the field, and other rows are under the finger that tapped a + by the time it taps again. */
    @Test
    fun aDoubleTapThatFailsLogsNothingElse() {
        open()
        type("chicken")
        back()
        waitUntilTheKeyboardIsDown()
        rule.letADoubleTapPass()
        bridge.failsAnAdd.set(true)
        val at = pluses().first()
        tapAtOnce(at)
        waitFor("logger.problem")
        rule.waitForIdle()
        assertNotNull("There's another row under the finger", under(at))
        tapAtOnce(at)
        assertEquals(1, bridge.adds.size)
        assertEquals("and it didn't open", 1, nodes("logger.search").size)
    }

    /** With something said already: the words are others, and can be on more lines. The phone has room for more than one food over them. */
    @Test
    @Upright(360, 800)
    fun aDoubleTapThatFailsAfterAnotherLogsNothingElse() {
        open()
        type("chicken")
        back()
        waitUntilTheKeyboardIsDown()
        rule.letADoubleTapPass()
        bridge.failsAnAdd.set(true)
        tapAtOnce(pluses().first())
        waitFor("logger.problem")
        val first = said("logger.problem")
        rule.letADoubleTapPass()
        bridge.failsAnAdd.set(true)
        val at = pluses().last()
        tapAtOnce(at)
        waitUntil { said("logger.problem") != first }
        rule.waitForIdle()
        assertNotNull("There's a row under the finger", under(at))
        tapAtOnce(at)
        assertEquals(2, bridge.adds.size)
        assertEquals("and it didn't open", 1, nodes("logger.search").size)
    }

    /** The same food twice, so in the same words. The list goes to what's said for each of them, away from under the finger. */
    @Test
    fun aDoubleTapThatFailsAsBeforeLogsNothingElse() {
        open()
        type("chicken")
        back()
        waitUntilTheKeyboardIsDown()
        failsFurtherUp()
        val first = said("logger.problem")
        val before = app.model.problem.value
        val at = failsFurtherUp()
        waitUntil { app.model.problem.value !== before }
        rule.waitForIdle()
        assertEquals("It says the same", first, said("logger.problem"))
        assertNotNull("There's another row under the finger", under(at))
        tapAtOnce(at)
        assertEquals(2, bridge.adds.size)
        assertEquals("and it didn't open", 1, nodes("logger.search").size)
    }

    /** Taps the same + up the list each time, whose food isn't logged, and gives where that was. */
    @IgnorableReturnValue
    private fun failsFurtherUp(): Offset {
        rule.onNodeWithTag("logger.results").performScrollToIndex(12)
        rule.letADoubleTapPass()
        bridge.failsAnAdd.set(true)
        val at = pluses().maxBy { it.y }
        tapAtOnce(at)
        waitFor("logger.problem")
        return at
    }

    /** Where the + of each food that's all in sight is. */
    private fun pluses(): List<Offset> =
        nodes("logger.addFood")
            .filter { it.boundsInRoot.height.roundToInt() == it.size.height }
            .map { it.boundsInWindow.center }

    /** What was said goes, and the rows come down to where its buttons were: there's room for the times under them, with no keyboard. */
    @Test
    fun aDoubleTapOnDismissLogsNothing() {
        open()
        type("chicken")
        bridge.failsAnAdd.set(true)
        rule.onNodeWithTag("logger.search").performImeAction()
        waitFor("logger.problem.dismiss")
        back()
        waitUntilTheKeyboardIsDown()
        rule.letADoubleTapPass()
        val at = nodes("logger.problem.dismiss").single().boundsInWindow.center
        tapAtOnce(at)
        waitForNo("logger.problem")
        rule.waitForIdle()
        assertNotNull("There's a row under the finger", under(at))
        tapAtOnce(at)
        assertEquals(1, bridge.adds.size)
        assertEquals("and it didn't open", 1, nodes("logger.search").size)
    }

    /** A time that couldn't be picked says so, and trying again picks it. It isn't the foods that couldn't be looked up. */
    @Test
    fun aTimeThatFailsIsPickedAgain() {
        open()
        bridge.failsATime.set(true)
        press("logger.ago.60")
        waitFor("logger.timeProblem")
        assertEquals("Couldn't set that time.", said("logger.timeProblem"))
        assertEquals(emptyList<SemanticsNode>(), nodes("logger.readProblem"))
        assertEquals("Today · Now", whenItLogs())
        press("logger.timeProblem.tryAgain")
        waitForNo("logger.timeProblem")
        waitUntil { whenItLogs() == "Today · 11:00 AM" }

        bridge.failsATime.set(true)
        press("logger.ago.30")
        waitFor("logger.timeProblem")
        press("logger.timeProblem.dismiss")
        waitForNo("logger.timeProblem")
        assertEquals("Today · 11:00 AM", whenItLogs())
    }

    /** Of a row far up the list, whose + is out of sight of what's said over the field. */
    @Test
    @TwiceTheText
    fun whatFailedIsSeenFromFurtherUp() {
        open()
        type("chicken")
        rule.onNodeWithTag("logger.results").performScrollToIndex(10)
        assertFalse("The foot is out of sight", nodes("logger.now").any { it.boundsInRoot.height > 0 })
        bridge.failsAnAdd.set(true)
        rule.letADoubleTapPass()
        val whole = nodes("logger.addFood").indexOfFirst { it.boundsInRoot.height.roundToInt() == it.size.height }
        rule.onAllNodesWithTag("logger.addFood")[whole].performClick()
        waitFor("logger.problem")
        rule.waitForIdle()
        rule.onNodeWithTag("logger.problem.dismiss").assertIsDisplayed()
        assertEquals("chicken", typed())
    }

    /** The time they pick once more fails as it did, with the words of the first out of sight: the food would log at the old time unseen. */
    @Test
    fun aTimeThatFailsAgainIsSeenAgain() {
        open()
        type("chicken")
        bridge.failsATime.set(true)
        press("logger.ago.30")
        waitFor("logger.timeProblem")
        rule.waitForIdle()
        val problem = { nodes("logger.timeProblem").any { it.boundsInRoot.height > 0 } }
        assertTrue("It's in sight", problem())
        // What's said, the best match, and then the times.
        rule.onNodeWithTag("logger.results").performScrollToIndex(2)
        assertFalse("It's out of sight", problem())
        bridge.failsATime.set(true)
        press("logger.ago.30")
        waitUntil { !bridge.failsATime.get() }
        waitUntil { problem() }
        rule.onNodeWithTag("logger.timeProblem.dismiss").assertIsDisplayed()
    }

    /** What it couldn't look up is said, and what was listed can still be logged. */
    @Test
    fun aFailedLookKeepsTheRows() {
        open()
        type("banana")
        bridge.failsToAnswer.set(true)
        rule.onNodeWithTag("logger.search").performTextInput("s")
        waitFor("logger.readProblem")
        rule.onNodeWithTag("logger.results").performScrollToNode(hasTestTag("logger.food"))
        bridge.failsToAnswer.set(false)
        press("logger.readProblem.tryAgain")
        waitForRows()
        waitForNo("logger.readProblem")
        assertEquals("bananas", typed())
    }

    /** The button goes with what it undid. Android gives the focus to the sheet's handle then, where Enter closes the sheet. */
    @OptIn(ExperimentalTestApi::class)
    @Test
    fun afterAnUndoByAKeyTheFieldHasTheFocus() {
        open()
        val before = foods()
        type("banana")
        rule.onNodeWithTag("logger.search").performKeyInput { pressKey(Key.Enter) }
        waitFor("toast.undo")
        waitUntil { typed() == "" }
        rule.letADoubleTapPass()
        useTheKeys()
        waitUntil {
            tab()
            nodes("toast.undo").singleOrNull()?.config?.getOrNull(SemanticsProperties.Focused) == true
        }
        rule.onNodeWithTag("toast.undo").performKeyInput { pressKey(Key.Enter) }
        waitUntil { foods() == before }
        // It fades first, with the focus on it still.
        waitForNo("toast.undo")
        rule.waitForIdle()
        rule.onNodeWithTag("logger.search").assertIsFocused()
        rule.letADoubleTapPass()
        rule.onNodeWithTag("logger.search").performTextInput("egg")
        assertEquals("egg", typed())
    }

    /** Past the arrow and back with a keyboard's Tab: the field has the keyboard on the screen then too, as it had when it was left. */
    @Test
    fun theFieldHasTheKeyboardAgainBackFromPastTheArrow() {
        open()
        type("banana")
        waitUntil { isKeyboardUp() }
        useTheKeys()
        tab()
        rule.onNodeWithTag("logger.clearSearch").assertIsFocused()
        waitUntil { !isKeyboardUp() }
        tab()
        rule.onNodeWithTag("logger.send").assertIsFocused()
        tab()
        rule.onNodeWithTag("logger.send").assertIsNotFocused()
        tab(back = true)
        rule.onNodeWithTag("logger.send").assertIsFocused()
        repeat(2) { tab(back = true) }
        rule.onNodeWithTag("logger.search").assertIsFocused()
        waitUntil { isKeyboardUp() }
    }

    private fun tab(back: Boolean = false) {
        val now = SystemClock.uptimeMillis()
        val meta = if (back) KeyEvent.META_SHIFT_ON or KeyEvent.META_SHIFT_LEFT_ON else 0
        for (action in listOf(KeyEvent.ACTION_DOWN, KeyEvent.ACTION_UP)) {
            val key = KeyEvent(now, now, action, KeyEvent.KEYCODE_TAB, 0, meta)
            InstrumentationRegistry.getInstrumentation().sendKeySync(key)
        }
        rule.waitForIdle()
    }

    /** From an hour with its Enter, and back by Done's: the hour goes once there's a meal at it, and the first thing on the page is for another day. */
    @Test
    fun aKeyboardIsBackOnTheHourOrOnTheMealThatsThereNow() {
        show("-tab", "log", "-daysAgo", "1")
        waitFor("log.left")
        val hour = "log.add.${at(day(TUESDAY).items.firstNotNullOf { it.hours?.offered?.firstOrNull() }).hour}"
        useTheKeys()

        // A window can hear a moment later that no finger is in use, and nothing but a field takes the focus until then.
        fun enter(tag: String) {
            val node = rule.onNodeWithTag(tag)
            waitUntil("$tag has the focus") {
                node.performSemanticsAction(SemanticsActions.RequestFocus)
                node.fetchSemanticsNode().config.getOrNull(SemanticsProperties.Focused) == true
            }
            rule.letADoubleTapPass()
            node.performKeyInput { pressKey(Key.Enter) }
        }

        fun openTheLogger() {
            rule.onNodeWithTag("log.list").performScrollToNode(hasTestTag(hour))
            enter(hour)
            waitFor("logger.search")
            waitForRows()
        }

        fun close() {
            enter("logger.done")
            waitForNo("logger.search")
            rule.waitForIdle()
        }
        openTheLogger()
        close()
        rule.onNodeWithTag(hour).assertIsFocused()
        openTheLogger()
        val before = foods(TUESDAY)
        type("banana")
        rule.onNodeWithTag("logger.search").performKeyInput { pressKey(Key.Enter) }
        waitUntil { foods(TUESDAY).size == before.size + 1 }
        close()
        assertEquals("The hour has gone", emptyList<SemanticsNode>(), nodes(hour))
        val logged = (foods(TUESDAY) - before.toSet()).single().id
        val meal =
            day(TUESDAY).items.firstNotNullOf { item ->
                item.meal?.takeIf {
                    logged in
                        it.foods.map(MacroFoodRow::id)
                }
            }
        val words = "${meal.title}, ${DateTimeFormatter.ofPattern("h:mm").format(at(meal.startMillis))}"
        rule.onNode(hasTestTag("log.meal") and hasText(words, substring = true)).assertIsFocused()
    }

    @Test
    fun nothingFoundIsSaid() {
        open()
        type("zzzz")
        waitFor("logger.noMatches")
        assertEquals("No matches, Try fewer words, or add just the calories.", said("logger.noMatches"))
        bringIntoSight("logger.packaged")
        // By where they stand: under the line there can be no room for what was found.
        val line = nodes("logger.packaged").single()
        assertTrue(nodes("logger.noMatches").single().positionInRoot.y >= line.positionInRoot.y + line.size.height)
        rule.onNodeWithTag("logger.search").performImeAction()
        rule.waitForIdle()
        assertEquals("zzzz", typed())
        press("logger.noMatchesQuickAdd")
        waitFor("quickAdd.kcal")
        press("quickAdd.cancel")
        waitForTheSearch()
        assertEquals("zzzz", typed())
        press("logger.clearSearch")
        waitUntil { typed() == "" }
        rule.onNodeWithTag("logger.search").assertIsFocused()
    }

    // MARK: The pages over the search

    /** Opens the amount of the best match for what's typed. */
    private fun openAmount() {
        rule.letADoubleTapPass()
        rule.onAllNodesWithTag("logger.food").onFirst().performClick()
        waitFor("amount.summary")
        assertEquals("One sheet, and not one over it", emptyList<SemanticsNode>(), nodes("logger.search"))
    }

    /** The search again, with the keyboard. */
    private fun waitForTheSearch() {
        waitFor("logger.search")
        waitForRows()
        waitUntil { isKeyboardUp() }
        rule.onNodeWithTag("logger.search").assertIsFocused()
    }

    /** A tap on a row opens its amount, for the time that's picked, and what's logged there is the end of the words it was found by. */
    @Test
    fun aRowOpensItsAmountAndTheSearchIsThereAfterIt() {
        open()
        pickTime("logger.ago.60")
        type("banana")
        openAmount()
        press("portion.close")
        waitForTheSearch()
        assertEquals("banana", typed())
        openAmount()
        back()
        waitForTheSearch()
        assertEquals("banana", typed())

        val before = foods()
        openAmount()
        press("amount.plus")
        press("portion.add")
        waitForTheSearch()
        waitUntil { typed() == "" }
        waitFor("toast.undo")
        val logged = (foods() - before.toSet()).single()
        assertEquals("An hour ago", app.now - 60 * 60_000L, logged.timeMillis)
        waitUntilPicked("logger.ago.60")
        rule.onNodeWithTag("logger.now").assertIsNotSelected()
    }

    /** Midnight takes the logger from yesterday to today, and an amount that's open over its search goes there too. */
    @Test
    fun anAmountOpenPastMidnightIsLoggedToday() {
        open("-tab", "log", "-daysAgo", "1")
        type("banana")
        openAmount()
        val before = foods(TUESDAY)
        midnightComes()
        assertItsLoggedToday(before)
    }

    /** By the app's clock. */
    private fun midnightComes() {
        app.now += 13 * 60 * 60_000L
        rule.runOnUiThread { app.model.refresh() }
        waitUntil { (app.model.state.value as? MacroAppState.Ready)?.status?.today == "2026-12-17" }
        rule.waitForIdle()
    }

    /** The amount that's open is, with the day it was opened on as it was [before]. */
    private fun assertItsLoggedToday(before: List<MacroFoodRow>) {
        press("portion.add")
        waitForTheSearch()
        assertEquals(before, foods(TUESDAY))
        assertEquals(1, foods("2026-12-17").size)
    }

    /** So does one with nothing on it yet as midnight comes: there's no day on it to be another until it's read. */
    @Test
    fun anAmountThatsReadPastMidnightIsLoggedToday() {
        open("-tab", "log", "-daysAgo", "1")
        type("banana")
        val before = foods(TUESDAY)
        val hold = CompletableDeferred<Unit>().also { bridge.amountHold = it }
        rule.letADoubleTapPass()
        rule.onAllNodesWithTag("logger.food").onFirst().performClick()
        waitFor("portion.close")
        midnightComes()
        assertEquals(emptyList<SemanticsNode>(), nodes("amount.summary"))
        hold.complete(Unit)
        waitFor("amount.summary")
        assertItsLoggedToday(before)
    }

    /** And one that couldn't be read before midnight, and could after it. */
    @Test
    fun anAmountTriedAgainPastMidnightIsLoggedToday() {
        open("-tab", "log", "-daysAgo", "1")
        type("banana")
        val before = foods(TUESDAY)
        bridge.failsAnAmount.set(true)
        rule.letADoubleTapPass()
        rule.onAllNodesWithTag("logger.food").onFirst().performClick()
        waitFor("amount.problem")
        midnightComes()
        press("amount.tryAgain")
        waitFor("amount.summary")
        assertItsLoggedToday(before)
    }

    /** Its page closes with nothing ever on it, and the person hasn't logged what they typed. */
    @Test
    fun aFoodTheCatalogHasntGotLeavesItsWords() {
        open()
        type("banana")
        bridge.hasNoFood = true
        val hold = CompletableDeferred<Unit>().also { bridge.amountHold = it }
        rule.letADoubleTapPass()
        rule.onAllNodesWithTag("logger.food").onFirst().performClick()
        waitFor("portion.close")
        hold.complete(Unit)
        waitForTheSearch()
        assertEquals("banana", typed())
    }

    /**
     * The system ended the app with an amount open, and it's open again: whoever was to hear that it's in is gone. Its words are the end of
     * it all the same, or the next Return would log it again.
     */
    @Test
    fun aFoodLoggedFromAnAmountThatWasOpenBeforeTakesItsWords() {
        app.seed("-seedSampleData", "-seedPlan", "-seedToday")
        val saved = SavedStateHandle()
        val logger = MacroLoggerViewModel(app.model, SavedStateHandle())
        rule.runOnUiThread {
            logger.open(words = "banana")
            MacroAmountViewModel(app.model, saved).openFood(BANANA, "Banana", "search", day = null, toMillis = null)
        }
        val amounts = MacroAmountViewModel(app.model, saved)
        val quickAdd = MacroQuickAddViewModel(app.model, SavedStateHandle())
        val meals = MacroMealViewModel(app.model, SavedStateHandle())
        rule.setContent { MacroTheme { LoggerSheet(logger, amounts, quickAdd, meals, app.model) } }
        waitFor("amount.summary")
        press("portion.add")
        waitForTheSearch()
        waitUntil { typed() == "" }
    }

    /**
     * What Add says has the time that's picked in it, and gets longer with each digit. At large text it went on to a second line, which moved
     * the keys over it up, and a quick second nought was Add's.
     */
    @Test
    @Upright(411, 891)
    @TwiceTheText
    fun aKeyStaysAsAddsWordsGetLong() = assertAKeyStays()

    @Test
    @Upright(360, 780)
    @TextAt(1.5f)
    fun aKeyStaysAsAddsWordsGetLongOnASmallerPhone() = assertAKeyStays()

    /** The nought does, from 1 to 1000 of them for a time that's picked, and so does Add under it. */
    private fun assertAKeyStays() {
        openAnAmountAtATime()
        val key = bounds("amount.key.0")
        val add = bounds("portion.add")
        val said = mutableListOf<Int>()
        for (typed in listOf("10", "100", "1000")) {
            rule.onNodeWithTag("amount.key.0").performTouchInput { click() }
            waitUntil { amount().startsWith("$typed ") }
            rule.waitForIdle()
            assertEquals("0 at $typed", key, bounds("amount.key.0"))
            assertEquals("Add at $typed", add, bounds("portion.add"))
            said +=
                rule
                    .onNodeWithTag("portion.add")
                    .fetchSemanticsNode()
                    .config[SemanticsProperties.Text]
                    .single()
                    .length
        }
        assertEquals("Its words get longer", said.sorted().distinct(), said)
    }

    /** What's on the page that's open, with its unit. */
    private fun amount(): String =
        nodes("amount.quantity")
            .single()
            .config
            .getOrNull(SemanticsProperties.StateDescription)
            .orEmpty()

    /** With 1 on it. */
    private fun openAnAmountAtATime() {
        open()
        pickTime("logger.ago.60")
        type("banana")
        openAmount()
        press("amount.key.1")
        waitUntil { amount().startsWith("1 ") }
        rule.waitForIdle()
    }

    /** On the smallest phone the words of a thousand of them are the longest there's any use for, and all of them are there to read. */
    @Test
    @TwiceTheText
    fun addsWordsAreWholeAtTwiceTheText() {
        openAnAmountAtATime()
        repeat(3) { rule.onNodeWithTag("amount.key.0").performTouchInput { click() } }
        waitUntil { amount().startsWith("1000 ") }
        rule.assertNothingIsCut(atLeast = 15, sheet = "logger")
    }

    /** On its page, and over the field once that has gone, where trying again logs it. */
    @Test
    fun anAmountThatFailedIsSaidInOnePlace() {
        open()
        type("banana")
        val before = foods()
        openAmount()
        bridge.failsASave.set(true)
        press("portion.add")
        waitFor("amount.problem")
        assertEquals(emptyList<SemanticsNode>(), nodes("logger.problem"))
        press("portion.close")
        waitForTheSearch()
        waitFor("logger.problem")
        assertEquals("banana", typed())
        press("logger.problem.tryAgain")
        waitForNo("logger.problem")
        assertEquals(before.size + 1, foods().size)
        // Left there, the next Return would log it again.
        waitUntil { typed() == "" }
    }

    /** What's said goes with the first tap, and with it what was under the finger. The second is on the page still, and not on its way back. */
    @Test
    fun aDoubleTapOnWhatAnAmountSaysStaysOnIt() {
        open()
        type("banana")
        openAmount()
        bridge.failsASave.set(true)
        press("portion.add")
        waitFor("amount.problem")
        rule.letADoubleTapPass()
        rule.mainClock.autoAdvance = false
        rule.onNodeWithTag("amount.dismiss").performClick()
        var frames = 0
        while (nodes("amount.problem").isNotEmpty()) {
            assertTrue("It takes too long to go", frames++ < 12)
            rule.mainClock.advanceTimeByFrame()
        }
        rule.onNodeWithTag("portion.close").performClick()
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
        assertEquals("On its page", 1, nodes("amount.summary").size)
        press("portion.close")
        waitForTheSearch()
    }

    /** As an amount does. */
    @Test
    fun aQuickAddThatFailedIsTheEndOfItsWordsOnceItsIn() {
        open()
        val before = foods()
        type("300 kcal")
        press("logger.quickAdd")
        waitFor("quickAdd.add")
        waitUntil { runCatching { rule.onNodeWithTag("quickAdd.add").assertIsEnabled() }.isSuccess }
        bridge.failsASave.set(true)
        press("quickAdd.add")
        waitFor("quickAdd.problem")
        press("quickAdd.cancel")
        waitForTheSearch()
        waitFor("logger.problem")
        assertEquals("300 kcal", typed())
        press("logger.problem.tryAgain")
        waitUntil { typed() == "" }
        assertEquals(before.size + 1, foods().size)
    }

    /** From its key over the rows, and with the calories in it when that's what is typed. */
    @OptIn(ExperimentalTestApi::class)
    @Test
    fun quickAddOpensWithTheCaloriesTyped() {
        open()
        press("logger.quickAdd")
        waitFor("quickAdd.kcal")
        rule.onNodeWithTag("quickAdd.kcal").assertIsFocused()
        press("quickAdd.cancel")
        waitForTheSearch()

        val before = foods()
        type("300 kcal")
        rule.letADoubleTapPass()
        rule.onNodeWithTag("logger.quickAddRow").performClick()
        waitFor("quickAdd.protein")
        rule.onNodeWithTag("quickAdd.protein").assertIsFocused()
        rule.onNodeWithTag("quickAdd.protein").performTextInput("20")
        rule.letADoubleTapPass()
        rule.onNodeWithTag("quickAdd.protein").performKeyInput { pressKey(Key.Enter) }
        waitForTheSearch()
        waitUntil { typed() == "" }
        val logged = (foods() - before.toSet()).single()
        assertEquals(300, logged.kcal)
    }

    /** A food further up the list was looked at: the next one there is a finger's width away. The drag there puts the keyboard away. */
    @Test
    fun theRowsAreWhereTheyWereLeft() {
        open()
        type("chicken")
        val lowest = lookFurtherUp().first()
        val at = overTheListsFoot(lowest)
        rule.onAllNodesWithTag("logger.food")[1].performClick()
        waitFor("amount.summary")
        press("portion.close")
        waitForTheSearch()
        waitUntil { isKeyboardUp() && keyboardHeight() > 0 }
        rule.waitForIdle()
        assertEquals("$lowest is as far up", at, overTheListsFoot(lowest), UNDER_HALF_A_ROW)

        // Another search is at its foot, on the best match, also when what it finds is the same.
        rule.onNodeWithTag("logger.search").performTextInput(" ")
        waitForRows()
        waitUntil { nodes("logger.food").any { it.said().contains("Return logs it") } }
    }

    /** So they are with something said over the field, which the list went to its foot for as it came. */
    @Test
    fun theRowsAreWhereTheyWereLeftUnderWhatsSaid() {
        open()
        type("chicken")
        bridge.failsAnAdd.set(true)
        rule.onAllNodesWithTag("logger.addFood").onFirst().performClick()
        waitFor("logger.problem")
        val lowest = lookFurtherUp().first()
        val at = overTheListsFoot(lowest)
        rule.onAllNodesWithTag("logger.food")[1].performClick()
        waitFor("amount.summary")
        press("portion.close")
        waitForTheSearch()
        waitUntil { isKeyboardUp() && keyboardHeight() > 0 }
        rule.waitForIdle()
        assertEquals("$lowest is as far up", at, overTheListsFoot(lowest), UNDER_HALF_A_ROW)
        rule.onNodeWithTag("logger.results").performScrollToIndex(0)
        waitFor("logger.problem")
    }

    /** How far the foot of a [row] is over the list's, whether or not all of it is in sight. */
    private fun overTheListsFoot(row: String): Float {
        val there = nodes("logger.food").firstOrNull { it.said() == row }
        assertNotNull("$row is there", there)
        return bounds("logger.results").bottom - (there!!.positionInRoot.y + there.size.height)
    }

    /** Up the list by a finger, which puts the keyboard away: what the rows there are. */
    private fun lookFurtherUp(): List<String> {
        rule.letADoubleTapPass()
        rule.onNodeWithTag("logger.results").performTouchInput {
            swipeDown(startY = 10f, endY = bottom - 10f, durationMillis = 600)
        }
        waitUntilTheKeyboardIsDown()
        rule.letADoubleTapPass()
        val rows = nodes("logger.food").map { it.said() }
        assertTrue("The best match is out of sight: $rows", rows.none { it.contains("Return logs it") })
        return wholeRows()
    }

    /** The foods all in sight, the lowest first. Of one more there can be a sliver in the room round the rows, which the keyboard takes. */
    private fun wholeRows() =
        nodes("logger.food")
            .filter { it.boundsInRoot.height.roundToInt() == it.size.height }
            .sortedByDescending { it.boundsInRoot.bottom }
            .map { it.said() }

    /** A tap on a row while the logger is going down after Done: the next one opens on its search. */
    @Test
    fun aRowTappedAsItGoesOpensNothingLater() {
        show("-tab", "log", "-daysAgo", "1")
        waitFor("log.left")
        rule.letADoubleTapPass()
        pressAnHour()
        waitFor("logger.search")
        waitForRows()
        type("banana")
        rule.letADoubleTapPass()
        rule.mainClock.autoAdvance = false
        rule.onNodeWithTag("logger.done").performClick()
        rule.mainClock.advanceTimeBy(32)
        rule.onAllNodesWithTag("logger.food").onFirst().performClick()
        rule.mainClock.advanceTimeBy(32)
        rule.mainClock.autoAdvance = true
        waitForNo("logger.search")
        pressAnHour()
        waitFor("logger.search")
        waitForRows()
        assertEquals(emptyList<SemanticsNode>(), nodes("amount.summary"))
        assertEquals("", typed())
    }

    /** One line, past the last thing found, and none before anything has been searched for. */
    @Test
    fun aSearchSaysWhatItHasntGot() {
        open()
        assertEquals(emptyList<SemanticsNode>(), nodes("logger.packaged"))
        type("chicken")
        rule.onNodeWithTag("logger.results").performScrollToNode(hasTestTag("logger.packaged"))
        val line = bounds("logger.packaged")
        assertTrue(nodes("logger.food").all { it.boundsInRoot.top >= line.bottom })
        press("logger.clearSearch")
        type("300 kcal")
        assertEquals(emptyList<SemanticsNode>(), nodes("logger.packaged"))
    }

    // MARK: When

    /** Picked in the row over the field, on the clock, and dropped as it closes. */
    @Test
    fun aTimePickedIsWhereItLogs() {
        open()
        assertEquals("Today · Now", whenItLogs())
        press("logger.ago.60")
        waitUntil { whenItLogs().endsWith("11:00 AM") }
        waitUntilPicked("logger.ago.60")

        press("logger.pickTime")
        waitFor("timePicker.clock")
        assertEquals("Its bar's word goes back", "Cancel", said("timePicker.cancel"))
        press("timePicker.cancel")
        waitFor("logger.search")
        rule.onNodeWithTag("logger.search").assertIsFocused()
        press("logger.pickTime")
        waitFor("timePicker.clock")
        back()
        waitFor("logger.search")
        press("logger.pickTime")
        waitFor("timePicker.clock")
        // A tap as the page comes in is held back.
        rule.letADoubleTapPass()
        // Its first hour is the one it logs at now.
        rule.onAllNodes(hasContentDescription("8 o'clock")).onFirst().performClick()
        press("timePicker.done")
        waitFor("logger.search")
        waitUntil { whenItLogs().endsWith("8:00 AM") }
        bringIntoSight("logger.pickTime")
        rule.onNodeWithTag("logger.pickTime").assertIsSelected()

        val before = foods()
        type("banana")
        rule.onNodeWithTag("logger.search").performImeAction()
        waitUntil { foods().size == before.size + 1 }
        waitUntil { typed() == "" }
        assertTrue("It stays for the next", whenItLogs().endsWith("8:00 AM"))
        press("logger.done")
        waitForNo("logger.search")
    }

    /** From an hour of the day that's on the Log tab, which is in sight again with the food in it. */
    @Test
    fun anHoursPlusLogsAtThatHour() {
        show("-tab", "log", "-daysAgo", "1")
        waitFor("log.left")
        rule.letADoubleTapPass()
        val before = foods(TUESDAY)
        val hour = pressAnHour()
        waitForTheLogger()
        val time = DateTimeFormatter.ofPattern("h:mm a", Locale.US).format(at(hour))
        assertEquals("Yesterday · $time", whenItLogs())
        type("banana")
        rule.onNodeWithTag("logger.search").performImeAction()
        waitUntil { foods(TUESDAY).size == before.size + 1 }
        assertEquals(hour, (foods(TUESDAY) - before.toSet()).single().timeMillis)
        // The page has it too by then: a tap as the rows change is held back.
        waitUntil { typed() == "" }
        waitForRows()
        press("logger.done")
        waitForNo("logger.search")
        // Its own card there, once the page has read the day again. The day has another banana.
        val card = hasTestTag("log.meal") and SemanticsMatcher("at $time") { ", $time, " in it.said() }
        waitUntil { runCatching { rule.onNodeWithTag("log.list").performScrollToNode(card) }.isSuccess }
        rule.onNode(card).assertIsDisplayed()
    }

    /** "Add to Breakfast", from its card's menu: after the last of it, where Swift says another food joins it. */
    @Test
    fun aMealIsAddedTo() {
        show("-tab", "log", "-daysAgo", "1")
        waitFor("log.left")
        rule.letADoubleTapPass()
        val before = foods(TUESDAY)
        val joins = day(TUESDAY).items.first { it.meal != null }.timeMillis
        rule.onNodeWithTag("log.list").performScrollToNode(hasTestTag("log.mealMenu"))
        rule.onAllNodesWithTag("log.mealMenu").onFirst().performClick()
        waitFor("log.addToMeal")
        assertTrue(said("log.addToMeal"), said("log.addToMeal").startsWith("Add to "))
        press("log.addToMeal")
        waitFor("logger.meal")
        assertTrue(whenItLogs(), whenItLogs().startsWith("Yesterday · "))
        waitForRows()
        type("banana")
        rule.onNodeWithTag("logger.search").performImeAction()
        waitUntil { foods(TUESDAY).size == before.size + 1 }
        val banana = foods(TUESDAY).single { food -> before.none { it.id == food.id } }
        assertEquals(joins, banana.timeMillis)
    }

    // MARK: What it keeps

    /** The activity made again, as for a turned phone: the words and the time are there. */
    @Test
    fun aScreenMadeAgainKeepsTheWordsAndTheTime() {
        open()
        press("logger.ago.30")
        type("banana")
        screen.emulateSavedInstanceStateRestore()
        waitFor("logger.search")
        waitForRows()
        assertEquals("banana", typed())
        waitUntilPicked("logger.ago.30")
    }

    // MARK: How it's read and laid out

    /** A Pixel 9 on its side. */
    @Test
    @OnItsSide(731, 411)
    fun onItsSideTheFieldAndTheBestMatchAreInSight() = theFieldAndTheBestMatchAreInSight()

    /** The least of phones on its side. */
    @Test
    @OnItsSide(640, 320)
    fun onASmallPhonesSideTheFieldAndTheBestMatchAreInSight() = theFieldAndTheBestMatchAreInSight()

    /**
     * The keyboard leaves less between the handle and itself than the field and a row are high. The field is whole and the row as far as
     * there's room, clear of it and of each other, and the field has kept the keyboard while it was given another place. The rest is a scroll
     * away.
     */
    private fun theFieldAndTheBestMatchAreInSight() {
        open()
        assertEquals("Search foods", prompt())
        type("chicken")
        rule.waitForIdle()
        val field = nodes("logger.search").single()
        assertIsWhole(field, atLeast = HANDLE_ROW)
        val best = nodes("logger.food").firstOrNull { it.said().contains("Return logs it") }
        assertNotNull("The best match is there", best)
        assertIsInSight(best!!)
        assertFalse(best.boundsInWindow.overlaps(field.boundsInWindow))
        val words = mutableListOf<TextLayoutResult>()
        rule.onNodeWithTag("logger.search").performSemanticsAction(SemanticsActions.GetTextLayoutResult) {
            val _ = it(words)
        }
        assertEquals("chicken", typed())
        assertTrue("All that's typed", words.single().size.width < field.size.width)
        rule.onNodeWithTag("logger.search").assertIsFocused()
        assertTrue(isKeyboardUp())
        aFingerBringsTheRestOf { nodes("logger.food").first { it.said().contains("Return logs it") } }

        pickTime("logger.ago.60")
    }

    /**
     * What's beside the handle is as high as a finger needs, however little the keyboard leaves under it. With a bar at the phone's foot that
     * was less than their own height, and they were cut to it.
     */
    @Test
    @OnItsSide(640, 320)
    fun onItsSideDoneAndTheFieldAreWhole() {
        open()
        for (words in listOf("", "chicken")) {
            if (words.isNotEmpty()) type(words)
            rule.waitForIdle()
            for (tag in listOf("logger.done", "logger.search")) assertIsWhole(nodes(tag).single(), atLeast = HANDLE_ROW)
            // What the field has over that, the row under it hasn't.
            assertEquals(with(rule.density) { HANDLE_ROW.roundToPx() }, nodes("logger.search").single().size.height)
        }
    }

    /** The rows are others with every answer, and hold a finger's tap back for a moment. The field is the same one, and takes it. */
    @Test
    @OnItsSide(640, 320)
    fun onItsSideAQuickTapOnTheFieldCounts() = aQuickTapOnTheFieldCounts()

    @Test
    fun aQuickTapOnTheFieldCounts() {
        open()
        rule.onNodeWithTag("logger.search").performTextInput("chicken")
        waitUntil { nodes("logger.food").any { it.said().contains("Chicken") } }
        rule.onNodeWithTag("logger.search").performTouchInput { click(centerLeft.copy(x = 20.dp.toPx())) }
        rule.waitForIdle()
        val field = nodes("logger.search").single()
        assertEquals("Before the first letter", TextRange(0), field.config[SemanticsProperties.TextSelectionRange])
    }

    /** A finger takes the sheet by the handle, and by its row beside the field. */
    @Test
    @OnItsSide(640, 320)
    fun onItsSideTheHandleStillClosesIt() = aDragDownClosesIt { it.width / 2f }

    @Test
    @OnItsSide(640, 320)
    fun onItsSideSoDoesTheRowBesideTheField() = aDragDownClosesIt { it.width / 3f }

    private fun aDragDownClosesIt(across: (sheet: Rect) -> Float) {
        open()
        rule.letADoubleTapPass()
        val sheet = nodes("logger").single().boundsInWindow
        val from = Offset(sheet.left + across(sheet), sheet.top - with(rule.density) { 24.dp.toPx() })
        val root = rule.onNode(isRoot() and hasAnyDescendant(hasTestTag("logger")))
        root.performTouchInput { swipe(from, from.copy(y = visibleSize.height - 1f), durationMillis = 200) }
        waitForNo("logger.search")
    }

    /**
     * There's a row's room and no more: with words typed it's the match's, and the last food's Undo waits. It has its whole time once the
     * field is empty.
     */
    @Test
    @OnItsSide(640, 320)
    fun onItsSideTheUndoWaitsWhileWordsAreTyped() {
        open()
        type("banana")
        rule.onNodeWithTag("logger.search").performImeAction()
        waitFor("toast.undo")
        waitUntil { typed() == "" }
        rule.mainClock.advanceTimeBy(8_000)
        type("egg")
        waitForNo("toast")
        assertIsInSight(nodes("logger.food").first { it.said().contains("Return logs it") })
        rule.mainClock.advanceTimeBy(11_000)

        press("logger.clearSearch")
        waitFor("toast.undo")
        rule.mainClock.advanceTimeBy(8_000)
        assertEquals("Its time was still to come", 1, nodes("toast.undo").size)
        rule.mainClock.advanceTimeBy(3_000)
        assertEquals("and has gone", 0, nodes("toast.undo").size)
    }

    /** Upright too. With a bar at the phone's foot the keyboard takes 48 dp more, the foot goes in among the rows, and there's room for both. */
    @Test
    @Upright(320, 640)
    fun onASmallPhoneTheUndoWaitsForRoom() = theUndoWaitsForRoom(overABar = false)

    /** With a bar there's less, and without one there's as much as there is with a bar on a phone 640 dp high. */
    @Test
    @Upright(320, 580)
    fun soItDoesOnALowerOne() = theUndoWaitsForRoom(overABar = true)

    /**
     * Where there's no room for both with the keyboard all the way up. It isn't lost, and its time doesn't run out: it's there once the
     * keyboard has gone, and with nothing typed, and brings the food back. That's on this phone if it has a bar, or if it hasn't: [overABar].
     * Otherwise there's room, and both are in sight.
     */
    private fun theUndoWaitsForRoom(overABar: Boolean) {
        open()
        val before = foods()
        type("banana")
        rule.onNodeWithTag("logger.search").performImeAction()
        waitFor("toast.undo")
        waitUntil { typed() == "" }
        type("egg")
        if (rule.hasABarUnderTheLogger() != overABar) {
            assertTheBestMatchIsInSight()
            press("toast.undo")
            waitUntil { foods() == before }
            return
        }
        waitForNo("toast")
        rule.mainClock.advanceTimeBy(11_000)
        assertEquals("There's no room for it yet", 0, nodes("toast").size)
        back()
        waitUntilTheKeyboardIsDown()
        waitFor("toast.undo")
        assertEquals("egg", typed())

        rule.letADoubleTapPass()
        rule.onNodeWithTag("logger.search").performClick()
        waitForNo("toast")
        press("logger.clearSearch")
        waitFor("toast.undo")
        press("toast.undo")
        waitUntil { foods() == before }
    }

    /** So does the next page's, where the logger's sheet has gone with words in its field. */
    @Test
    @OnItsSide(640, 320)
    fun onItsSideTheUndoIsOnThePageOnceItCloses() {
        open()
        val before = foods()
        type("banana")
        rule.onNodeWithTag("logger.search").performImeAction()
        waitFor("toast.undo")
        waitUntil { typed() == "" }
        type("egg")
        waitForNo("toast")
        press("logger.done")
        waitForNo("logger.search")
        waitFor("toast.undo")
        press("toast.undo")
        waitUntil { foods() == before }
    }

    /** A screen reader is told what was logged where the message has to wait for words that were typed since, and once. */
    @Test
    @OnItsSide(640, 320)
    fun onItsSideWhatWasLoggedIsSaidThoughTheUndoWaits() {
        open()
        val before = foods()
        type("banana")
        val hold = CompletableDeferred<Unit>().also(bridge.addHolds::add)
        rule.onNodeWithTag("logger.search").performImeAction()
        rule.onNodeWithTag("logger.search").performTextInput(" bread")
        hold.complete(Unit)
        waitUntil { foods().size == before.size + 1 }
        waitFor("toast.said")
        rule.onNodeWithTag("toast.said").assert(isALiveRegion())
        assertTrue(said("toast.said"), said("toast.said").contains("Banana"))
        assertEquals("It waits", 0, nodes("toast").size)

        press("logger.clearSearch")
        waitFor("toast.undo")
        assertEquals("The message says it itself now", 0, nodes("toast.said").size)
        type("egg")
        waitForNo("toast")
        assertEquals("It has been said", 0, nodes("toast.said").size)
    }

    private fun isALiveRegion() = SemanticsMatcher.expectValue(SemanticsProperties.LiveRegion, LiveRegionMode.Polite)

    /** The keyboard is out of the way, with the sheet as low as it goes. */
    private fun waitUntilTheKeyboardIsDown() {
        waitUntil { !isKeyboardUp() }
        waitUntil { nodes("logger.search").single().boundsInWindow.bottom > windowHeight() * 3 / 4 }
        rule.waitForIdle()
    }

    /**
     * Nothing it scrolls or stands in cuts it, and the keyboard doesn't cover it. What was given too little room for all of itself is no higher
     * than that by its own word, so that one is asked for the height it has to be [atLeast].
     */
    private fun assertIsWhole(
        node: SemanticsNode,
        atLeast: Dp = 0.dp,
    ) {
        val seen = node.boundsInWindow
        assertEquals("The height of ${node.said()} at $seen", node.size.height, seen.height.roundToInt())
        val high = with(rule.density) { node.size.height.toDp() }
        assertTrue("${node.said()} is $high high, and not $atLeast", high >= atLeast)
        assertTrue("${node.said()} at $seen is over the keyboard at ${keyboardTop()}", seen.bottom <= keyboardTop())
    }

    /**
     * Whole where there's room for a row and its [EDGES] under the handle, as there always is without a bar at the phone's foot. With one a small
     * phone on its side has less, [LEAST_ROOM] at the least, and all of that is the row's but for its edges. It would be no more without the bar
     * at the phone's top: the keyboard is higher by as much then.
     */
    private fun assertIsInSight(node: SemanticsNode) {
        val seen = node.boundsInWindow
        val room = keyboardTop() - nodes("logger").single().boundsInWindow.top
        with(rule.density) {
            val row = maxOf(node.size.height.toFloat(), ROW.toPx())
            if (!rule.hasABarUnderTheLogger() || room >= row + EDGES.toPx()) return assertIsWhole(node)
            val least = minOf(node.size.height.toFloat(), maxOf(room, LEAST_ROOM.toPx())) - EDGES.toPx()
            assertTrue("${node.said()} is in sight at $seen, of ${node.size}, with $room for it", seen.height >= least)
        }
        assertTrue("${node.said()} at $seen is over the keyboard at ${keyboardTop()}", seen.bottom <= keyboardTop())
    }

    /** The end that there's no room for is a scroll away, and no further than it's high. A scroll of the rows sends the keyboard away as well. */
    private fun aFingerBringsTheRestOf(find: () -> SemanticsNode) {
        val node = find()
        val seen = node.boundsInWindow
        val missing = node.size.height - seen.height
        if (missing < 0.5f) return
        val isItsTop = seen.top > node.positionInWindow.y + 0.5f
        val way = if (isItsTop) 1f else -1f
        // What has just come up doesn't take a touch yet.
        rule.letADoubleTapPass()
        rule.onNode(isRoot() and hasAnyDescendant(hasTestTag("logger"))).performTouchInput {
            down(seen.center)
            moveBy(Offset(0f, way * viewConfiguration.touchSlop))
            moveBy(Offset(0f, way * missing))
            // It stands still before it's lifted, or the rows would run on.
            moveBy(Offset.Zero, delayMillis = 200)
            up()
        }
        waitUntil {
            val now = find()
            val top = now.positionInWindow.y
            if (isItsTop) now.boundsInWindow.top <= top + 1 else now.boundsInWindow.bottom >= top + now.size.height - 1
        }
    }

    /** Where the keyboard starts, by what Android tells the sheet's window of it. */
    private fun keyboardTop(): Int {
        val keyboard = keyboardHeight()
        assertTrue("A real keyboard is over a quarter of ${windowHeight()}: $keyboard", keyboard > windowHeight() / 4)
        return windowHeight() - keyboard
    }

    private fun keyboardHeight(): Int = rule.atTheFootOf(window(), WindowInsetsCompat.Type.ime())

    private fun window() = (nodes("logger").single().root as ViewRootForTest).view.rootView

    private fun windowHeight() = window().height

    /** Yesterday's logger opens with the keyboard up, and says that it's yesterday's. Quick add is a tap away there. */
    @Test
    fun theDayTheTimeAndQuickAddAreInSightWithTheKeyboardUp() = theDayTheTimeAndQuickAddAreInSight()

    @Test
    @TwiceTheText
    fun soTheyAreAtTwiceTheFont() = theDayTheTimeAndQuickAddAreInSight()

    private fun theDayTheTimeAndQuickAddAreInSight() {
        open("-tab", "log", "-daysAgo", "1")
        assertEquals("The day is over the rows", "Search foods", prompt())
        val day = nodes("logger.when").single().boundsInWindow
        assertFalse("The day at $day is clear of the handle at ${handle()}", day.overlaps(handle()))
        for (words in listOf("", "chicken")) {
            if (words.isNotEmpty()) type(words)
            assertTrue(whenItLogs(), whenItLogs().startsWith("Yesterday · "))
            val key = nodes("logger.quickAdd").single()
            assertIsWhole(key)
            assertEquals("Quick add calories", key.said())
            val apart =
                listOf(
                    key,
                    nodes("logger.when").single(),
                    nodes("logger.done").single(),
                    nodes("logger.search").single(),
                )
            for ((at, one) in apart.withIndex()) {
                for (other in apart.drop(at + 1)) {
                    assertFalse("${one.said()} and ${other.said()}", one.boundsInWindow.overlaps(other.boundsInWindow))
                }
            }
        }
        rule.letADoubleTapPass()
        rule.onNodeWithTag("logger.quickAdd").performClick()
        waitFor("quickAdd.kcal")
    }

    /** Half of a small phone on its side. They're beside the handle, however little the keyboard leaves under it. */
    @Test
    @Upright(320, 320)
    fun inHalfOfAPhoneOnItsSideQuickAddIsWhole() {
        open()
        assertIsWhole(nodes("logger.quickAdd").single(), atLeast = HANDLE_ROW)
    }

    /** The sheet's own, in the middle of the row over what it holds. */
    private fun handle(): Rect {
        val sheet = nodes("logger").single().boundsInWindow
        return with(rule.density) {
            val left = sheet.center.x - HANDLE_WIDTH.toPx() / 2
            Rect(left, sheet.top - HANDLE_ROW.toPx(), left + HANDLE_WIDTH.toPx(), sheet.top)
        }
    }

    /**
     * As low as a phone on its side, and too narrow for the field to go beside the handle. Under a high bar at the phone's top there's less than a
     * finger's room between the handle and the keyboard: the field has all of that, and its words are whole.
     */
    @Test
    @InASplitScreen
    fun inASplitScreenTheFieldIsAcrossTheSheet() {
        open()
        val field = nodes("logger.search").single()
        val sheet = nodes("logger").single().boundsInWindow
        val room = with(rule.density) { (keyboardTop() - sheet.top - 1f).toDp() }
        assertIsWhole(field, atLeast = maxOf(LEAST_FIELD, minOf(HANDLE_ROW, room)))
        assertTrue("${field.boundsInWindow} in $sheet", field.boundsInWindow.width > sheet.width / 2)
        assertFalse("and clear of the handle", field.boundsInWindow.overlaps(handle()))
        type("chicken")
        val words = mutableListOf<TextLayoutResult>()
        rule.onNodeWithTag("logger.search").performSemanticsAction(SemanticsActions.GetTextLayoutResult) {
            val _ = it(words)
        }
        assertFalse("What's typed is whole", words.single().didOverflowHeight)
    }

    /** What Return logs, whole, next to the field: with the last food's Undo waiting to be used too, where there's no room for both. */
    @Test
    fun theBestMatchIsInSightWithTheKeyboardUp() = theBestMatchIsInSight()

    @Test
    @TwiceTheText
    @Upright(360, 800)
    fun soItIsAtTwiceTheFont() = theBestMatchIsInSight()

    @Test
    @TwiceTheText
    @Upright(360, 640)
    fun soItIsAtTwiceTheFontOnALowPhone() = theBestMatchIsInSight()

    @Test
    @TwiceTheText
    @Upright(320, 712)
    fun soItIsAtTwiceTheFontOnANarrowPhone() = theBestMatchIsInSight()

    /**
     * With a bar at its foot, 320 by 640 dp is too small for it: the day, the time and Quick add keep their room. More than its lower half is
     * in sight, next to the field, and a finger brings the start of its name.
     */
    @Test
    @TwiceTheText
    @Upright(320, 640)
    fun atTwiceTheFontOnTheSmallestPhoneItsNameIsAScrollAway() {
        open()
        if (!rule.hasABarUnderTheLogger()) return theBestMatchesAreInSight()
        type("chicken")

        fun best() = nodes("logger.food").first { it.said().contains("Return logs it") }
        val low = best()
        val seen = low.boundsInWindow
        assertEquals("Its foot is in sight", low.positionInWindow.y + low.size.height, seen.bottom, 1f)
        assertTrue("$seen of ${low.size}", seen.height > low.size.height / 2)
        assertTrue("over the field", seen.bottom <= nodes("logger.search").single().boundsInWindow.top)
        rule.onNodeWithTag("logger.results").performTouchInput { swipe(center, bottomCenter) }
        // Its name begins in sight then.
        waitUntil { best().run { boundsInWindow.top <= positionInWindow.y + 1 } }
    }

    private fun theBestMatchIsInSight() {
        open()
        theBestMatchesAreInSight()
    }

    private fun theBestMatchesAreInSight() {
        type("chicken")
        assertTheBestMatchIsInSight()
        rule.onNodeWithTag("logger.search").performImeAction()
        waitUntil { typed() == "" }
        waitFor("toast.undo")
        type("egg")
        assertTheBestMatchIsInSight()
        // The foot is right after it.
        bringIntoSight("logger.now")
        rule.onNodeWithTag("logger.now").assertIsDisplayed()
        press("logger.clearSearch")
        waitFor("toast.undo")
    }

    /**
     * With just room enough over the rows for what's left of the day: it takes some of theirs, and the last food's Undo has to wait.
     */
    @Test
    @Upright(360, 780)
    fun theBestMatchIsInSightUnderWhatsLeftOfTheDay() {
        open()
        theNextOneIsInSight()
        assertWhatsLeftIsOverTheRows()
    }

    /** That's where there's just room without a bar at the phone's foot. With one what's left of the day goes in among the rows here. */
    @Test
    @Upright(360, 750)
    fun soItIsOnALowerPhone() {
        open()
        theNextOneIsInSight()
        if (!rule.hasABarUnderTheLogger()) assertWhatsLeftIsOverTheRows()
    }

    /** The best match for the food after one that's just been logged. */
    private fun theNextOneIsInSight() {
        type("banana")
        rule.onNodeWithTag("logger.search").performImeAction()
        waitUntil { typed() == "" }
        waitFor("toast.undo")
        type("chicken")
        assertTheBestMatchIsInSight()
    }

    private fun assertWhatsLeftIsOverTheRows() {
        val list = nodes("logger.results").single().boundsInWindow
        assertTrue(
            "What's left of the day is over the rows",
            nodes("today.typingHeader").single().boundsInWindow.bottom <= list.top,
        )
    }

    /** What's said takes some of the rows' room too, and the rest of what's round them gives way. */
    @Test
    fun theBestMatchIsInSightUnderWhatsSaid() {
        open()
        type("chicken")
        bridge.failsAnAdd.set(true)
        rule.onNodeWithTag("logger.search").performImeAction()
        waitFor("logger.problem")
        assertIsWhole(nodes("logger.problem").single())
        assertTheBestMatchIsInSight()
    }

    /** There's a row's room at most: the words and both the buttons are in it. */
    @Test
    @OnItsSide(640, 320)
    fun onItsSideWhatsSaidIsInSight() {
        open()
        type("chicken")
        bridge.failsAnAdd.set(true)
        rule.onNodeWithTag("logger.search").performImeAction()
        waitFor("logger.problem")
        rule.waitForIdle()
        val said = listOf("logger.problem", "logger.problem.tryAgain", "logger.problem.dismiss")
        for (tag in said) assertIsInSight(nodes(tag).single())
        for (tag in said) aFingerBringsTheRestOf { nodes(tag).single() }
    }

    /** Before there's any list to have it among its rows. */
    @Test
    @OnItsSide(640, 320)
    fun onItsSideAFirstLookThatFailsIsSaid() = aFirstLookThatFailsIsSaid()

    @Test
    @TwiceTheText
    fun aFirstLookThatFailsIsSaidAtTwiceTheFont() = aFirstLookThatFailsIsSaid()

    private fun aFirstLookThatFailsIsSaid() {
        failsFromTheStart = true
        show("-log", "search")
        waitFor("logger.search")
        waitUntil { isKeyboardUp() && keyboardHeight() > 0 }
        waitFor("logger.readProblem")
        rule.waitForIdle()
        assertEquals("Couldn't look up your foods.", said("logger.readProblem"))
        assertIsWhole(nodes("logger.readProblem").single())
        assertIsInSight(nodes("logger.readProblem.tryAgain").single())
        aFingerBringsTheRestOf { nodes("logger.readProblem.tryAgain").single() }
        bridge.failsToAnswer.set(false)
        rule.letADoubleTapPass()
        rule.onNodeWithTag("logger.readProblem.tryAgain").performClick()
        waitForRows()
        waitForNo("logger.readProblem")
    }

    private fun assertTheBestMatchIsInSight() {
        rule.waitForIdle()
        val best = nodes("logger.food").firstOrNull { it.said().contains("Return logs it") }
        assertNotNull("The best match is there", best)
        assertIsWhole(best!!)
        val field = nodes("logger.search").single()
        assertTrue(
            "${best.boundsInWindow} over ${field.boundsInWindow}",
            best.boundsInWindow.bottom <= field.boundsInWindow.top,
        )
        val message = nodes("toast").singleOrNull() ?: return
        assertFalse("under ${message.boundsInWindow}", best.boundsInWindow.overlaps(message.boundsInWindow))
    }

    /** Where the field has the day's place, it says the day itself, and only for another than today. */
    @Test
    @OnItsSide(640, 320)
    fun onItsSideTheFieldSaysWhichDayItAddsTo() {
        open("-tab", "log", "-daysAgo", "1")
        assertEquals("Add to yesterday", prompt())
    }

    /** As TalkBack says it, beside the words typed. */
    private fun prompt() =
        nodes("logger.search")
            .single()
            .config
            .getOrNull(SemanticsProperties.ContentDescription)
            ?.joinToString()

    /** A finger that goes through the list has the rest of it to see. The list goes by itself for new words, and that isn't one. */
    @Test
    fun aDragOfTheListPutsTheKeyboardAway() {
        open()
        type("chicken")
        assertTrue("It scrolled by itself", isKeyboardUp())
        rule.onNodeWithTag("logger.results").performTouchInput { swipeDown() }
        waitUntilTheKeyboardIsDown()
        assertEquals("chicken", typed())
        rule.onNodeWithTag("logger.search").assertIsFocused()
        rule.onNodeWithTag("logger.search").performClick()
        waitUntil { isKeyboardUp() }
    }

    /** With the last food's Undo up there's room for the best match alone on a small phone. The next one is a drag away. */
    @Test
    fun aDragOfTheListBringsTheNextFoodOverTheUndo() {
        open()
        val before = foods().size
        type("banana")
        rule.onNodeWithTag("logger.search").performImeAction()
        waitFor("toast.undo")
        waitUntil { typed() == "" }
        type("chicken")
        rule.onNodeWithTag("logger.results").performTouchInput { swipeDown() }
        waitUntilTheKeyboardIsDown()
        rule.letADoubleTapPass()
        val undo = bounds("toast").top
        val clear =
            nodes("logger.addFood").indexOfFirst {
                it.boundsInRoot.height.roundToInt() == it.size.height && it.boundsInRoot.bottom <= undo
            }
        assertTrue("There's another", clear >= 0)
        rule.onAllNodes(hasTestTag("logger.addFood") and isPlaced)[clear].performClick()
        waitUntil { foods().size == before + 2 }
    }

    /** They stay in sight on a small phone as the keyboard comes up. */
    @Test
    fun theTimesAreOverTheFieldWithTheKeyboardUp() {
        open()
        rule.waitForIdle()
        rule.onNodeWithTag("logger.now").assertIsDisplayed()
        assertTrue(bounds("logger.now").bottom <= bounds("logger.search").top)
        val now = nodes("logger.now").single()
        assertEquals("All of it", now.size.height, now.boundsInRoot.height.toInt())
    }

    /** One stop for a row, which says all of it, and one for its +. */
    @Test
    fun whatAScreenReaderHears() {
        open()
        type("greek yogurt")
        val best = nodes("logger.food").first().said()
        assertTrue(
            best,
            best.contains("yogurt", ignoreCase = true) && best.contains(" kcal") && best.contains("Return logs it"),
        )
        for (add in nodes("logger.addFood")) {
            assertTrue(
                add.said(),
                add.said().startsWith("Add ") && add.said().contains(" of "),
            )
        }
        assertEquals("Clear", said("logger.clearSearch"))
        assertFalse("The best one has the key, and no +", nodes("logger.addFood").size == nodes("logger.food").size)
    }

    @Test
    @TwiceTheText
    fun nothingIsCutAtTwiceTheFont() {
        open("-daysAgo", "1", "-tab", "log")
        rule.assertNothingIsCut(atLeast = 8, sheet = "logger")
        type("chicken")
        rule.assertNothingIsCut(atLeast = 6, sheet = "logger")
        press("logger.pickTime")
        waitFor("timePicker.clock")
        rule.onNodeWithTag("timePicker.done").assertExists()
    }

    private companion object {
        const val TUESDAY = "2026-12-15"

        /** Between the handle and the keyboard, at 640x320 with a bar and the newest Android's higher one at its top. */
        val LEAST_ROOM = 34.dp

        /** The least that's high, with words of a line in it: a finger needs that. */
        val ROW = 48.dp

        /** Between the handle and the keyboard in a part of a small phone, under a bar at its top that's higher than most. */
        val LEAST_FIELD = 32.dp

        /**
         * In pixels, of how far up the list a row is before the keyboard has gone and after it's back: another of the list's pieces is in among the
         * rows then, whose edge isn't the same.
         */
        const val UNDER_HALF_A_ROW = 30f

        /** Over a row and under it, with little room for it. */
        val EDGES = 4.dp

        /** "Bananas, raw", in the catalog that ships. */
        const val BANANA = "usda:173944"
    }

    // MARK: For the try only

    private fun theHour(): String {
        show("-tab", "log", "-daysAgo", "1")
        waitFor("log.left")
        val hour = "log.add.${at(day(TUESDAY).items.firstNotNullOf { it.hours?.offered?.firstOrNull() }).hour}"
        rule.onNodeWithTag("log.list").performScrollToNode(hasTestTag(hour))
        rule.waitForIdle()
        return hour
    }

    private fun has(tag: String) =
        nodes(tag).singleOrNull()?.config?.getOrNull(SemanticsProperties.Focused) == true

    /** What has the focus of the window in front, by its tag or its words. */
    private fun holder(): String =
        rule
            .onAllNodes(SemanticsMatcher("has the focus") { it.config.getOrNull(SemanticsProperties.Focused) == true })
            .fetchSemanticsNodes()
            .joinToString { it.config.getOrNull(SemanticsProperties.TestTag) ?: it.said() }

    /** FOR THE TRY ONLY, always red: when the page's window hears that no finger is in use, and whether the hour takes the focus then. */
    @Test
    fun forTheTryWhatTheWindowHears() {
        val hour = theHour()
        val phone = InstrumentationRegistry.getInstrumentation()

        fun asks(): String {
            rule.onNodeWithTag(hour).performSemanticsAction(SemanticsActions.RequestFocus)
            rule.waitForIdle()
            var window = ""
            rule.runOnUiThread {
                val page = rule.activity.window.decorView
                window = "touch ${page.isInTouchMode} front ${page.hasWindowFocus()}"
            }
            return "$window hour ${has(hour)} on '${holder()}'"
        }
        val said = mutableListOf("AT FIRST ${asks()}")
        phone.setInTouchMode(false)
        for (wait in listOf(0L, 500L, 2_500L)) {
            SystemClock.sleep(wait)
            said += "TOLD +$wait ${asks()}"
        }
        phone.setInTouchMode(true)
        SystemClock.sleep(500)
        said += "FINGER ${asks()}"
        tab()
        said += "TAB 1 on '${holder()}' then ${asks()}"
        tab()
        said += "TAB 2 on '${holder()}'"
        phone.setInTouchMode(true)
        SystemClock.sleep(500)
        said += "FINGER ${asks()}"
        useTheKeys()
        said += "USED ${asks()}"
        throw AssertionError("READ ${said.joinToString(" | ")}")
    }

    /** FOR THE TRY ONLY: the same way with a keyboard's own keys and nothing else, as a person's first ones after a finger. */
    @Test
    fun forTheTryByAPersonsKeys() {
        val hour = theHour()
        val phone = InstrumentationRegistry.getInstrumentation()
        val way = mutableListOf<String>()

        fun goTo(tag: String) {
            var tabs = 0
            while (!has(tag)) {
                if (tabs++ == 90) throw AssertionError("READ no way to $tag: ${way.takeLast(30)}")
                tab()
                way += holder()
            }
            rule.letADoubleTapPass()
        }

        fun close() {
            goTo("logger.done")
            phone.sendKeyDownUpSync(KeyEvent.KEYCODE_ENTER)
            waitForNo("logger.search")
            rule.waitForIdle()
        }
        goTo(hour)
        phone.sendKeyDownUpSync(KeyEvent.KEYCODE_ENTER)
        waitFor("logger.search")
        waitForRows()
        close()
        if (runCatching { waitUntil { has(hour) } }.isFailure) {
            throw AssertionError("READ not back on $hour but on '${holder()}', after $way")
        }
    }
}
