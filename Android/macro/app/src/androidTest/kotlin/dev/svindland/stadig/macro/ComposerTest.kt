package dev.svindland.stadig.macro

import android.os.SystemClock
import android.view.KeyEvent
import android.view.WindowManager.LayoutParams
import androidx.activity.ComponentActivity
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertHasClickAction
import androidx.compose.ui.test.assertHasNoClickAction
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertIsNotDisplayed
import androidx.compose.ui.test.assertIsNotFocused
import androidx.compose.ui.test.click
import androidx.compose.ui.test.doubleClick
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.isFocused
import androidx.compose.ui.test.junit4.StateRestorationTester
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performImeAction
import androidx.compose.ui.test.performKeyInput
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.performTextClearance
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.pressKey
import androidx.compose.ui.test.swipe
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.design.forgetEnters
import dev.svindland.stadig.macro.composer.ComposerFoot
import dev.svindland.stadig.macro.shared.MacroAppBridge
import dev.svindland.stadig.macro.shared.MacroComposerLog
import dev.svindland.stadig.macro.shared.MacroComposerLogged
import dev.svindland.stadig.macro.shared.MacroComposerPart
import dev.svindland.stadig.macro.shared.MacroComposerRequest
import dev.svindland.stadig.macro.shared.MacroComposerScreen
import dev.svindland.stadig.macro.shared.MacroFoodRow
import dev.svindland.stadig.macro.shared.MacroLogRequest
import dev.svindland.stadig.macro.shared.logDay
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import java.util.concurrent.ConcurrentLinkedQueue
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger

/** The app's own bridge, whose composer a test can hold and fail. */
private class HeldComposer(
    private val real: MacroAppBridge,
) : MacroAppBridge by real {
    val failsALog = AtomicBoolean(false)

    /** Whether each ask about what's typed fails. */
    val failsToAnswer = AtomicBoolean(false)
    val sent = ConcurrentLinkedQueue<MacroComposerLog>()

    /** The next logs each wait for one of these before they're made. */
    val logHolds = ConcurrentLinkedQueue<CompletableDeferred<Unit>>()

    /** The next searches each wait for one of these. */
    val searchHolds = ConcurrentLinkedQueue<CompletableDeferred<Unit>>()

    /** The words of the last answer that left nothing to search for, and how many logs have been answered. */
    @Volatile var found: String? = null
    val logged = AtomicInteger(0)

    override suspend fun composer(
        request: MacroComposerRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroComposerScreen> {
        if (request.search) searchHolds.poll()?.await()
        if (failsToAnswer.get()) return BridgeResult.Failed(BridgeProblem.Storage)
        val answer = real.composer(request, nowMillis, zoneId)
        if (answer is BridgeResult.Ok && !answer.value.searching) found = answer.value.text
        return answer
    }

    override suspend fun composerLog(
        request: MacroComposerLog,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroComposerLogged> {
        sent += request
        logHolds.poll()?.await()
        if (failsALog.getAndSet(false)) return BridgeResult.Failed(BridgeProblem.Storage)
        return real.composerLog(request, nowMillis, zoneId).also { val _ = logged.incrementAndGet() }
    }
}

/**
 * The composer on the app's tabs, over the real Swift core and the catalog that ships: what's typed and what it could be, what each tap
 * logs, and where it all stands with the emulator's own keyboard up.
 */
class ComposerTest {
    private lateinit var bridge: HeldComposer

    @get:Rule(order = 0)
    val app = ModelRule { real -> HeldComposer(real).also { bridge = it } }

    @get:Rule(order = 1)
    val rule = createAndroidComposeRule<ComponentActivity>()

    private val screen by lazy { StateRestorationTester(rule) }

    /** How high the app's window is; null is as high as the phone's. */
    private var windowHeight by mutableStateOf<Dp?>(null)

    @Before
    fun asTheAppsManifestSays() =
        rule.runOnUiThread {
            rule.activity.enableEdgeToEdge()
            @Suppress("DEPRECATION")
            rule.activity.window.setSoftInputMode(LayoutParams.SOFT_INPUT_ADJUST_RESIZE)
        }

    /** A key takes the whole phone out of touch mode, and an Enter could pass for the first of two in the next test. */
    @After
    fun afterTheKeys() {
        InstrumentationRegistry.getInstrumentation().setInTouchMode(true)
        forgetEnters()
    }

    private fun open(
        vararg arguments: String,
        fontScale: Float = 1f,
        waitFor: String = "today.calories",
    ) {
        app.seed("-seedSampleData", "-seedPlan", "-seedToday")
        val parsed = LaunchArguments.parse(arguments.toList(), debug = true)
        screen.setContent {
            CompositionLocalProvider(LocalDensity provides Density(LocalDensity.current.density, fontScale)) {
                Box(Modifier.fillMaxSize(), Alignment.BottomCenter) {
                    Box(windowHeight?.let { Modifier.height(it) } ?: Modifier.fillMaxHeight()) {
                        MacroTheme { RootScreen(app.model, parsed, clock = { app.now }) }
                    }
                }
            }
        }
        waitFor(waitFor)
        rule.letADoubleTapPass()
    }

    private fun openLog(
        daysAgo: Int = 0,
        fontScale: Float = 1f,
    ) {
        val day = if (daysAgo == 0) emptyArray() else arrayOf("-daysAgo", "$daysAgo")
        open("-tab", "log", *day, fontScale = fontScale, waitFor = "log.left")
    }

    // MARK: What's there

    private fun nodes(tag: String): List<SemanticsNode> = rule.onAllNodesWithTag(tag).fetchSemanticsNodes()

    private fun waitUntil(condition: () -> Boolean) = rule.waitUntil(timeoutMillis = READY_MILLIS, condition)

    private fun waitFor(tag: String) = waitUntil { nodes(tag).isNotEmpty() }

    private fun waitForNo(tag: String) = waitUntil { nodes(tag).isEmpty() }

    private fun SemanticsNode.said(): String =
        config.getOrNull(SemanticsProperties.ContentDescription)?.joinToString()
            ?: config.getOrNull(SemanticsProperties.Text).orEmpty().joinToString { it.text }

    private fun said(tag: String) = nodes(tag).single().said()

    private fun typed(field: String = "today.composer") =
        nodes(field)
            .single()
            .config
            .getOrNull(SemanticsProperties.EditableText)
            ?.text

    private fun waitForWords(words: String) =
        waitUntil { rule.onAllNodes(hasText(words, substring = true)).fetchSemanticsNodes().isNotEmpty() }

    private fun bounds(tag: String): Rect = nodes(tag).single().boundsInRoot

    /** The foods of a day as Swift has them now; null is today. */
    private fun foods(day: String? = null): List<MacroFoodRow> =
        runBlocking {
            val answer = app.model.logDay(MacroLogRequest(day, app.model.logVisit)) as BridgeResult.Ok
            answer.value.items.flatMap { it.meal?.foods.orEmpty() }
        }

    // MARK: What a person does

    /** Puts the caret in the field, and waits until what's left of the day is in place of the page. */
    private fun startTyping(field: String = "today.composer") {
        rule.onNodeWithTag(field).performClick()
        waitFor("today.typingHeader")
        rule.letADoubleTapPass()
    }

    /** Types [words], and waits until all of the field's have been searched for and the best match says [best]. */
    private fun type(
        words: String,
        best: String,
        tag: String = "today",
    ) {
        rule.onNodeWithTag("$tag.composer").performTextInput(words)
        waitUntil {
            bridge.found == typed("$tag.composer") &&
                nodes("$tag.match.0").singleOrNull()?.said()?.startsWith(best) == true
        }
        rule.letADoubleTapPass()
    }

    /** Moves the page on, from its middle: its foot is under the composer. */
    private fun swipeUpOn(tag: String) {
        rule.onNodeWithTag(tag).performTouchInput { swipe(center, topCenter) }
        rule.waitForIdle()
    }

    private fun press(tag: String) {
        rule.letADoubleTapPass()
        rule.onNodeWithTag(tag).performClick()
    }

    private fun back() = rule.runOnUiThread { rule.activity.onBackPressedDispatcher.onBackPressed() }

    private fun keyboardHeight(): Int {
        var pixels = 0
        rule.runOnUiThread {
            val insets = rule.activity.window.decorView.rootWindowInsets
            pixels =
                WindowInsetsCompat
                    .toWindowInsetsCompat(insets)
                    .getInsets(WindowInsetsCompat.Type.ime())
                    .bottom
        }
        return pixels
    }

    // MARK: Logging

    /** Typed, logged with Return, said over the field with its Undo, and taken back. The keyboard stays for the next food. */
    @Test
    fun whatsTypedIsLoggedAndCanBeUndone() {
        open()
        val before = foods()
        rule.onNodeWithTag("today.screen").assertIsDisplayed()
        startTyping()
        rule.onNodeWithTag("today.screen").assertIsNotDisplayed()
        assertFalse("Nothing typed takes nothing off", said("today.typingHeader").contains("after it"))
        type("2 eggs", best = "Egg")
        waitUntil { said("today.typingHeader").contains("after it") }
        rule.onNodeWithTag("today.composer").performImeAction()
        waitFor("toast.undo")
        waitUntil { typed() == "" }
        rule.onNodeWithTag("today.composer").assertIsFocused()
        val logged = foods() - before.toSet()
        assertEquals(1, logged.size)
        assertTrue(
            "${bounds("toast")} over ${bounds("today.composer")}",
            bounds("toast").bottom <= bounds("today.composer").top,
        )
        press("toast.undo")
        waitUntil { foods() == before }
    }

    /** With the foods before it, which the chips say, and the number of them on the key. */
    @Test
    fun severalAreLoggedAtOnce() {
        open()
        val before = foods()
        startTyping()
        type("2 eggs, 300 kcal, banana", best = "Banana")
        waitUntil { said("today.match.0").contains("Return logs it with the 2 typed before it") }
        assertTrue(said("composer.chips"), said("composer.chips").endsWith("300 kcal"))
        press("today.send")
        waitUntil { foods().size == before.size + 3 }
        waitUntil { typed() == "" }
    }

    /** The match that's tapped, and not the best one. The words go with it. */
    @Test
    fun aMatchIsLoggedByATap() {
        open()
        val before = foods()
        startTyping()
        type("chicken", best = "Chicken")
        val second = said("today.match.1").substringBefore(",")
        rule.onNodeWithTag("today.match.1").assertHasClickAction().performTouchInput { doubleClick() }
        waitUntil { typed() == "" }
        waitUntil { foods().size > before.size }
        rule.waitForIdle()
        assertEquals("a double tap is one", 1, bridge.sent.size)
        val logged = (foods() - before.toSet()).single()
        assertTrue("${logged.fullName} for $second", logged.fullName.startsWith(second))
    }

    @Test
    fun aTileIsLoggedByOneTap() {
        open()
        val before = foods()
        startTyping()
        waitFor("today.usual.0")
        val tile = said("today.usual.0")
        rule.onNodeWithTag("today.usual.0").performTouchInput { doubleClick() }
        waitUntil { foods().size > before.size }
        rule.waitForIdle()
        assertEquals("a double tap is one", 1, bridge.sent.size)
        val logged = (foods() - before.toSet()).single()
        assertTrue("${logged.name} by $tile", tile.startsWith("Log ${logged.name}"))
    }

    /**
     * The tile stays, and so its second tap is held back from when the answer is drawn. It can also be let go of before that, or come
     * down after it.
     */
    @Test
    fun aTilesSecondTapLogsNothingWheneverItComes() {
        open()
        startTyping()
        waitFor("today.usual.0")
        val hold = CompletableDeferred<Unit>().also(bridge.logHolds::add)
        rule.mainClock.autoAdvance = false
        rule.onNodeWithTag("today.usual.0").performClick()
        waitUntil { bridge.sent.size == 1 }
        rule.onNodeWithTag("today.usual.0").performTouchInput { down(center) }
        hold.complete(Unit)
        waitUntil { app.model.news.value != null }
        rule.runOnUiThread {}
        rule.onNodeWithTag("today.usual.0").performTouchInput { up() }
        rule.runOnUiThread {}
        assertEquals("let go of before it's drawn", 1, bridge.sent.size)

        repeat(2) { rule.mainClock.advanceTimeByFrame() }
        rule.onNodeWithTag("today.usual.0").performClick()
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
        assertEquals("right after it's drawn", 1, bridge.sent.size)
        press("today.usual.0")
        waitUntil { bridge.sent.size == 2 }
    }

    /** The way out comes up where the button that logs was. */
    @Test
    fun aSecondTapOnSendKeepsTheKeyboard() {
        open()
        startTyping()
        type("banana", best = "Banana")
        val at = bounds("today.send").center
        rule.mainClock.autoAdvance = false
        rule.onNodeWithTag("today.send").performClick()
        advanceUntil { nodes("today.closeKeyboard").isNotEmpty() }
        assertTrue("it's in its place", bounds("today.closeKeyboard").contains(at))
        rule.onNodeWithTag("today.closeKeyboard").performClick()
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
        rule.onNodeWithTag("today.composer").assertIsFocused()
        press("today.closeKeyboard")
        rule.onNodeWithTag("today.composer").assertIsNotFocused()
    }

    /** The tiles were there before it failed to look, and come back in the button's place. */
    @Test
    fun aSecondTapOnTryAgainLogsNoTile() {
        open()
        startTyping()
        waitFor("today.usual.3")
        val tiles = (0..3).map { bounds("today.usual.$it") }
        bridge.failsToAnswer.set(true)
        rule.onNodeWithTag("today.composer").performTextInput("x")
        waitFor("composer.retry")
        rule.onNodeWithTag("today.composer").performTextClearance()
        rule.waitForIdle()
        val button = bounds("composer.retry")
        val at = tiles.map(button::intersect).first { it.width > 0 && it.height > 0 }
        rule.letADoubleTapPass()
        bridge.failsToAnswer.set(false)
        rule.mainClock.autoAdvance = false
        rule.onNodeWithTag("composer.retry").performClick()
        advanceUntil { nodes("today.usual.3").isNotEmpty() }
        assertEquals(tiles, (0..3).map { bounds("today.usual.$it") })
        rule.onRoot().performTouchInput { click(at.center) }
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
        assertEquals(0, bridge.sent.size)
    }

    /** Frame by frame, with the clock stopped. */
    private fun advanceUntil(condition: () -> Boolean) =
        waitUntil {
            rule.mainClock.advanceTimeByFrame()
            condition()
        }

    /** From the keyboard on the screen and from one on a desk. The second isn't the way out either. */
    @OptIn(ExperimentalTestApi::class)
    @Test
    fun returnTwiceLogsOnce() {
        open()
        val before = foods()
        startTyping()
        type("banana", best = "Banana")
        val hold = CompletableDeferred<Unit>().also(bridge.logHolds::add)
        rule.onNodeWithTag("today.composer").performImeAction()
        rule.onNodeWithTag("today.composer").performImeAction()
        // The second finds the field empty when the first was quick.
        rule.mainClock.autoAdvance = false
        hold.complete(Unit)
        waitUntil { bridge.logged.get() == 1 }
        repeat(4) { rule.mainClock.advanceTimeByFrame() }
        assertEquals("", typed())
        rule.onNodeWithTag("today.composer").performImeAction()
        rule.mainClock.autoAdvance = true
        rule.onNodeWithTag("today.composer").assertIsFocused()
        assertEquals(before.size + 1, foods().size)

        type("banana", best = "Banana")
        rule.onNodeWithTag("today.composer").performKeyInput {
            pressKey(Key.Enter)
            pressKey(Key.Enter)
        }
        waitUntil { typed() == "" }
        assertEquals(before.size + 2, foods().size)
        rule.onNodeWithTag("today.composer").assertIsFocused()

        // Later, and with nothing typed, it's the way out.
        rule.letADoubleTapPass()
        rule.onNodeWithTag("today.composer").performImeAction()
        rule.onNodeWithTag("today.composer").assertIsNotFocused()
    }

    /** A finger on its way down as a search's answer moves the rows would log what has come there. */
    @Test
    fun aTapAsTheMatchesChangeLogsNothing() {
        open()
        startTyping()
        val hold = CompletableDeferred<Unit>().also(bridge.searchHolds::add)
        // Theirs has none of them, so there's nothing over the field until the catalog has answered.
        rule.onNodeWithTag("today.composer").performTextInput("lentils")
        waitUntil { bridge.searchHolds.isEmpty() }
        assertEquals(emptyList<SemanticsNode>(), nodes("today.match.0"))
        rule.mainClock.autoAdvance = false
        hold.complete(Unit)
        waitUntil {
            rule.mainClock.advanceTimeByFrame()
            nodes("today.match.0").isNotEmpty()
        }
        rule.onNodeWithTag("today.match.0").performClick()
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
        assertEquals(0, bridge.sent.size)
        press("today.match.0")
        waitUntil { bridge.sent.size == 1 }
    }

    /** Out of sight the app lets go of what search holds, and the field is still up when it's back: the next key finds it all again. */
    @Test
    fun searchAnswersAfterItsMemoryWasLetGo() {
        open()
        startTyping()
        type("banana", best = "Banana")
        app.model.releaseMemory()
        rule.onNodeWithTag("today.composer").performTextInput(", lentils")
        waitUntil { nodes("today.match.0").singleOrNull()?.said()?.startsWith("Lentils") == true }
        assertTrue(said("composer.chips"), said("composer.chips").startsWith("Also logging, Banana"))
    }

    /** The words stay, and it's said with Try again, which logs them and has them go. */
    @Test
    fun aLogThatFailsKeepsTheWords() {
        open()
        val before = foods()
        startTyping()
        type("banana", best = "Banana")
        bridge.failsALog.set(true)
        rule.onNodeWithTag("today.composer").performImeAction()
        waitFor("root.tryAgain")
        assertEquals("banana", typed())
        assertEquals(before, foods())
        press("root.tryAgain")
        waitUntil { typed() == "" }
        assertEquals(before.size + 1, foods().size)
        assertEquals(
            "Trying again is the same tap",
            1,
            bridge.sent
                .map { it.action }
                .toSet()
                .size,
        )
        waitForNo("root.problem")
    }

    /** What's typed while the log goes in is still there, and none of what's in it. */
    @Test
    fun typedOnMeanwhileLosesNothing() {
        open()
        val before = foods()
        startTyping()
        type("banana", best = "Banana")
        val hold = CompletableDeferred<Unit>().also(bridge.logHolds::add)
        rule.onNodeWithTag("today.composer").performImeAction()
        rule.onNodeWithTag("today.composer").performTextInput(", 2 egg")
        hold.complete(Unit)
        waitUntil { typed() == "2 egg" }
        rule.onNodeWithTag("today.composer").performTextInput("s")
        waitUntil { nodes("today.match.0").singleOrNull()?.said()?.startsWith("Egg") == true }
        rule.letADoubleTapPass()
        rule.onNodeWithTag("today.composer").performImeAction()
        waitUntil { typed() == "" }
        assertEquals(before.size + 2, foods().size)
    }

    /** With the keyboard up and with it gone, and the words stay. */
    @Test
    fun wordsThatCouldntBeLookedUpAreSaidOverTheField() {
        open()
        startTyping()
        type("banana", best = "Banana")
        bridge.failsToAnswer.set(true)
        rule.onNodeWithTag("today.composer").performTextInput("s")
        waitFor("composer.retry")
        back()
        waitUntil { keyboardHeight() == 0 }
        rule.onNodeWithTag("today.screen").assertIsDisplayed()
        rule.onNodeWithTag("composer.retry").assertIsDisplayed()
        assertTrue(bounds("composer.retry").bottom <= bounds("today.composer").top)
        assertEquals("bananas", typed())
        bridge.failsToAnswer.set(false)
        press("composer.retry")
        waitFor("today.match.0")
        assertEquals(emptyList<SemanticsNode>(), nodes("composer.retry"))
    }

    /** There's no logger to open with them yet, so nothing looks or sounds as if it did. */
    @Test
    fun wordsNothingIsFoundForStay() {
        open()
        startTyping()
        type("flurbx", best = "flurbx")
        rule.onNodeWithTag("today.match.0").assertHasNoClickAction()
        assertFalse(said("today.match.0"), said("today.match.0").contains("Return"))
        rule.onNodeWithTag("today.composer").performImeAction()
        rule.waitForIdle()
        assertEquals("flurbx", typed())
        assertEquals(emptyList<SemanticsNode>(), nodes("toast"))
    }

    // MARK: Where it logs, and what it keeps

    @Test
    fun theLogTabsFieldLogsToItsDay() {
        openLog(daysAgo = 1)
        waitUntil { logsTo() == "Add food to Tuesday" }
        val before = foods(TUESDAY)
        startTyping("tab.composer")
        assertEquals("tiles are for today", emptyList<SemanticsNode>(), nodes("tab.usual.0"))
        type("banana", best = "Banana", tag = "tab")
        rule.onNodeWithTag("tab.composer").performImeAction()
        waitUntil { typed("tab.composer") == "" }
        assertEquals(before.size + 1, foods(TUESDAY).size)
        press("tab.closeKeyboard")
        rule.onNodeWithTag("log.list").assertIsDisplayed()
    }

    /** Each keeps its own words, through the other tab and through the screen being made again. */
    @Test
    fun eachTabKeepsWhatWasTypedOnIt() {
        open()
        startTyping()
        type("banana", best = "Banana")
        back()
        waitUntil { nodes("tab.log").isNotEmpty() }
        press("tab.log")
        waitFor("log.left")
        rule.letADoubleTapPass()
        assertEquals("", typed("tab.composer"))
        startTyping("tab.composer")
        type("eggs", best = "Egg", tag = "tab")
        back()
        screen.emulateSavedInstanceStateRestore()
        waitFor("tab.composer")
        assertEquals("eggs", typed("tab.composer"))
        waitUntil { nodes("tab.today").isNotEmpty() }
        press("tab.today")
        waitFor("today.composer")
        assertEquals("banana", typed())
    }

    // MARK: The page and the keyboard

    /** The keyboard's own key for it, or a swipe on it: the app only hears that it's gone. */
    @Test
    fun theKeyboardsOwnWayOutClosesItToo() {
        open()
        startTyping()
        waitUntil { keyboardHeight() > 0 }
        rule.runOnUiThread {
            val window = rule.activity.window
            WindowCompat.getInsetsController(window, window.decorView).hide(WindowInsetsCompat.Type.ime())
        }
        waitUntil { keyboardHeight() == 0 }
        rule.waitForIdle()
        rule.onNodeWithTag("today.composer").assertIsNotFocused()
        rule.onNodeWithTag("today.screen").assertIsDisplayed()
    }

    /** Android gives the focus to the first thing there is as it's given up with a key, and that would be the field again. */
    @Test
    fun aKeyClosesItToo() {
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        open()
        startTyping()
        waitUntil { keyboardHeight() > 0 }
        instrumentation.setInTouchMode(false)
        rule.onNodeWithTag("today.composer").assertIsFocused()
        instrumentation.sendKeyDownUpSync(KeyEvent.KEYCODE_ENTER)
        waitUntil { keyboardHeight() == 0 }
        rule.waitForIdle()
        rule.onNodeWithTag("today.composer").assertIsNotFocused()
        rule.onNodeWithTag("today.screen").assertIsDisplayed()
        // The next key goes on from the page.
        instrumentation.sendKeyDownUpSync(KeyEvent.KEYCODE_TAB)
        waitUntil {
            rule.onAllNodes(isFocused() and hasAnyAncestor(hasTestTag("today.screen"))).fetchSemanticsNodes().size == 1
        }
    }

    private fun key(
        code: Int,
        meta: Int = 0,
    ) {
        val now = SystemClock.uptimeMillis()
        for (action in listOf(KeyEvent.ACTION_DOWN, KeyEvent.ACTION_UP)) {
            InstrumentationRegistry.getInstrumentation().sendKeySync(KeyEvent(now, now, action, code, 0, meta))
        }
        rule.waitForIdle()
    }

    private fun tab() = key(KeyEvent.KEYCODE_TAB)

    private fun tabBack() = key(KeyEvent.KEYCODE_TAB, KeyEvent.META_SHIFT_ON or KeyEvent.META_SHIFT_LEFT_ON)

    private fun enter() {
        rule.letADoubleTapPass()
        key(KeyEvent.KEYCODE_ENTER)
    }

    private fun waitForTheFocusOn(tag: String) =
        waitUntil { rule.onAllNodes(isFocused() and hasTestTag(tag)).fetchSemanticsNodes().size == 1 }

    private fun startTypingWithKeys() {
        startTyping()
        waitUntil { keyboardHeight() > 0 }
        InstrumentationRegistry.getInstrumentation().setInTouchMode(false)
    }

    /** The keyboard on the screen goes as the focus leaves the field, and the tiles are what it has gone to. */
    @Test
    fun aKeyGoesFromTheFieldToTheTilesAndBack() {
        open()
        startTypingWithKeys()
        waitFor("today.usual.3")
        tabBack()
        waitForTheFocusOn("today.usual.3")
        waitUntil { keyboardHeight() == 0 }
        rule.waitForIdle()
        waitForTheFocusOn("today.usual.3")
        rule.onNodeWithTag("today.typingHeader").assertIsDisplayed()
        rule.onNodeWithTag("today.screen").assertIsNotDisplayed()
        enter()
        waitUntil { bridge.logged.get() == 1 }
        waitForTheFocusOn("today.usual.3")
        tab()
        waitForTheFocusOn("today.composer")
        tab()
        waitForTheFocusOn("today.closeKeyboard")
        waitUntil { keyboardHeight() == 0 }
        rule.onNodeWithTag("today.typingHeader").assertIsDisplayed()
        // That was the last of it.
        tab()
        waitForNo("today.typingHeader")
        rule.onNodeWithTag("today.screen").assertIsDisplayed()
    }

    /** What has the focus goes with the words it was for, and the next food is typed. */
    @Test
    fun aMatchAndSendLoggedWithAKeyLeaveTheFieldReady() {
        open()
        startTypingWithKeys()
        type("banana", best = "Banana")
        tabBack()
        waitForTheFocusOn("today.match.0")
        enter()
        waitUntil { typed() == "" }
        waitForTheFocusOn("today.composer")
        type("2 egg", best = "Egg")
        tab()
        waitForTheFocusOn("today.send")
        enter()
        waitUntil { typed() == "" && bridge.logged.get() == 2 }
        waitForTheFocusOn("today.composer")
        bridge.failsToAnswer.set(true)
        rule.onNodeWithTag("today.composer").performTextInput("lentils")
        waitFor("composer.retry")
        tabBack()
        waitForTheFocusOn("composer.retry")
        bridge.failsToAnswer.set(false)
        enter()
        waitFor("today.match.0")
        waitForTheFocusOn("today.composer")
    }

    @Test
    fun whatAKeyComesToOnTodayIsClearOfTheComposer() {
        open(fontScale = 2f)
        everyStopIsClear("today.screen", "today.composer")
    }

    @Test
    fun andOnTheLog() {
        openLog(daysAgo = 1)
        everyStopIsClear("log.list", "tab.composer")
    }

    @Test
    fun andOnThePlan() {
        open("-tab", "plan", waitFor = "plan.screen")
        everyStopIsClear("plan.screen", "tab.composer")
    }

    /** It stands over the composer, and goes by itself. */
    @Test
    fun norIsItUnderTheUndoMessage() {
        open()
        startTyping()
        press("today.usual.0")
        waitFor("toast.undo")
        back()
        waitForNo("today.typingHeader")
        InstrumentationRegistry.getInstrumentation().setInTouchMode(false)
        var press = 0
        while (scrolled("today.screen") == 0f && press < MOST_STOPS) {
            press += 1
            tab()
        }
        val at =
            rule
                .onNode(
                    isFocused() and hasAnyAncestor(hasTestTag("today.screen")),
                ).fetchSemanticsNode()
                .boundsInRoot
        assertTrue("$at over ${bounds("toast")}", at.height > 0 && at.bottom <= bounds("toast").top)
    }

    /** Tab by Tab through the [page]: each thing that gets the focus is brought in sight, and not under the field. */
    private fun everyStopIsClear(
        page: String,
        composer: String,
    ) {
        InstrumentationRegistry.getInstrumentation().setInTouchMode(false)
        val stops = isFocused() and hasAnyAncestor(hasTestTag(page))
        var stopped = 0
        var press = 0
        while (press < MOST_STOPS) {
            press += 1
            tab()
            val at = rule.onAllNodes(stops).fetchSemanticsNodes().singleOrNull()
            if (at == null && stopped > 0) break
            if (at == null) continue
            stopped += 1
            val foot = bounds(composer).top
            assertTrue(
                "$stopped: ${at.boundsInRoot} over $foot",
                at.boundsInRoot.height > 0 && at.boundsInRoot.bottom <= foot,
            )
        }
        assertTrue("It ends", press < MOST_STOPS)
        assertTrue("$stopped stops, and the page has to scroll for one of them", scrolled(page) > 0)
    }

    /** As on a phone on its side: its bar would leave less than the field's height under the status bar. */
    @Test
    fun aFailureWaitsWhereTheFieldWouldBeCut() {
        open()
        startTyping()
        waitUntil { keyboardHeight() > 0 }
        type("banana", best = "Banana")
        val whole = bounds("today.composer").height
        val density = rule.activity.resources.displayMetrics.density
        windowHeight = (keyboardHeight() / density).dp + 130.dp
        rule.waitForIdle()
        assertEquals(whole, bounds("today.composer").height)
        val place = bounds("today.composer")
        bridge.failsALog.set(true)
        rule.onNodeWithTag("today.composer").performImeAction()
        waitUntil { app.model.problem.value != null }
        rule.waitForIdle()
        assertEquals(emptyList<SemanticsNode>(), nodes("root.problem"))
        assertEquals(place, bounds("today.composer"))
        assertEquals("banana", typed())
        back()
        waitFor("root.problem")
        assertEquals("not as it's on its way", 0, keyboardHeight())
        rule.onNodeWithTag("root.problem").assertIsDisplayed()
        press("root.tryAgain")
        waitUntil { typed() == "" }
        waitForNo("root.problem")
    }

    /** The page is back where it was, and a tap that sent the keyboard away does nothing on it. */
    @Test
    fun thePageKeepsItsPlaceUnderIt() {
        open()
        swipeUpOn("today.screen")
        val place = scrolled("today.screen")
        assertTrue("Today doesn't scroll here", place > 0)
        startTyping()
        waitUntil { keyboardHeight() > 0 }
        press("today.closeKeyboard")
        rule.onNodeWithTag("today.composer").assertIsNotFocused()
        waitUntil { keyboardHeight() == 0 }
        rule.onNodeWithTag("today.screen").assertIsDisplayed()
        assertEquals(place, scrolled("today.screen"), 0f)
        startTyping()
        back()
        rule.onNodeWithTag("today.composer").assertIsNotFocused()
        rule.onNodeWithTag("today.screen").assertIsDisplayed()
    }

    /** A tap beside what's left of the day sends the keyboard away, and the page is under the finger at once. */
    @Test
    fun aSecondTapDoesntReachThePage() {
        openLog()
        val at =
            rule
                .onAllNodesWithTag("log.day")
                .onFirst()
                .fetchSemanticsNode()
                .boundsInRoot.center
        startTyping("tab.composer")
        waitUntil { keyboardHeight() > 0 }
        waitFor("tab.usual")
        assertTrue("$at is over ${bounds("tab.usual")}", at.y < bounds("tab.usual").top)

        fun tap() = rule.onRoot().performTouchInput { click(at) }
        rule.mainClock.autoAdvance = false
        tap()
        advanceUntil { nodes("today.typingHeader").isEmpty() }
        tap()
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
        rule.onNodeWithTag("log.list").assertIsDisplayed()
        assertEquals("still today's", "Add food", logsTo())
        rule.letADoubleTapPass()
        tap()
        waitUntil { logsTo()?.startsWith("Add food to ") == true }
    }

    private fun logsTo() = nodes("tab.composer").single().config.getOrNull(SemanticsProperties.StateDescription)

    private fun scrolled(tag: String) =
        rule
            .onNodeWithTag(tag)
            .fetchSemanticsNode()
            .config[SemanticsProperties.VerticalScrollAxisRange]
            .value()

    /** With the keyboard the screen is too low for the week to stand over the day, and the list would have it, and jump. */
    @Test
    fun theWeekStaysOverTheDayWhileTyping() {
        openLog()
        val inTheList = hasTestTag("log.left") and hasAnyAncestor(hasTestTag("log.list"))
        assertEquals("There's room for it here", 0, rule.onAllNodes(inTheList).fetchSemanticsNodes().size)
        val before = bounds("log.left")
        val place = scrolled("log.list")
        startTyping("tab.composer")
        waitUntil { keyboardHeight() > 0 }
        rule.waitForIdle()
        assertEquals(0, rule.onAllNodes(inTheList).fetchSemanticsNodes().size)
        back()
        waitUntil { keyboardHeight() == 0 }
        rule.waitForIdle()
        assertEquals(before, bounds("log.left"))
        assertEquals(place, scrolled("log.list"), 0f)
    }

    /** The bar is what stands over the keyboard then, and the page is as tall as it was all the same. */
    @Test
    fun norDoesTheWeekMoveUnderAFailuresBar() {
        openLog()
        val inTheList = hasTestTag("log.left") and hasAnyAncestor(hasTestTag("log.list"))
        startTyping("tab.composer")
        waitUntil { keyboardHeight() > 0 }
        type("banana", best = "Banana", tag = "tab")
        val list = nodes("log.list").single().size
        bridge.failsALog.set(true)
        rule.onNodeWithTag("tab.composer").performImeAction()
        waitFor("root.problem")
        rule.waitForIdle()
        assertTrue(keyboardHeight() > 0)
        assertEquals(0, rule.onAllNodes(inTheList).fetchSemanticsNodes().size)
        assertEquals(list, nodes("log.list").single().size)
    }

    /** A phone on its side with a failure's bar up leaves the field and what's over it next to nothing. */
    @Test
    fun theChipsMakeWayForTheField() {
        val earlier = listOf(MacroComposerPart("300 kcal", null, null, null, 300, unmatched = false))
        var room by mutableStateOf(200.dp)
        screen.setContent {
            MacroTheme {
                Box(Modifier.size(360.dp, room)) {
                    ComposerFoot(earlier) { Box(Modifier.testTag("field").fillMaxWidth().heightIn(min = 54.dp)) }
                }
            }
        }
        rule.onNodeWithTag("composer.chips").assertIsDisplayed()
        val height = bounds("field").height
        room = 100.dp
        rule.waitForIdle()
        rule.onNodeWithTag("composer.chips").assertIsNotDisplayed()
        assertEquals(height, bounds("field").height)
    }

    @Test
    fun theKeyboardDoesntCoverTheField() = overTheKeyboard(fontScale = 1f)

    @Test
    fun norDoesItAtTwiceTheFont() = overTheKeyboard(fontScale = 2f)

    private fun overTheKeyboard(fontScale: Float) {
        open(fontScale = fontScale)
        startTyping()
        waitUntil { keyboardHeight() > 0 }
        type("2 eggs, 300 kcal, greek", best = "Greek")
        rule.waitForIdle()
        val top = rule.activity.window.decorView.height - keyboardHeight()
        val field = bounds("today.composer")
        assertTrue("$field over $top", field.bottom <= top && field.height > 0)
        val best = bounds("today.match.0")
        assertTrue("$best over $field", best.bottom <= field.top)
        assertEquals(
            "All of the best match is in sight",
            nodes("today.match.0").single().size.height,
            best.height.toInt(),
        )
        val header = bounds("today.typingHeader")
        assertTrue("$header over $best", header.height > 0 && header.bottom <= best.top)
    }

    /** The last food comes clear of the field, however large the type. */
    @Test
    fun theLastFoodIsClearOfTheField() = lastFood(fontScale = 1f)

    @Test
    fun soItIsAtTwiceTheFont() = lastFood(fontScale = 2f)

    private fun lastFood(fontScale: Float) {
        openLog(daysAgo = 1, fontScale = fontScale)
        val last = foods(TUESDAY).last()
        val row = hasTestTag("log.entry") and hasText("${last.fullName}, ${last.caption}", substring = true)
        rule.onNodeWithTag("log.list").performScrollToNode(row)
        repeat(3) { swipeUpOn("log.list") }
        val food = rule.onNode(row).fetchSemanticsNode().boundsInRoot
        assertTrue("$food over ${bounds("tab.composer")}", food.bottom <= bounds("tab.composer").top)
    }

    /** What's typed, what it could be and the day after it; then the one-tap foods. */
    @Test
    fun nothingIsCutAtTwiceTheFont() {
        open(fontScale = 2f)
        startTyping()
        waitFor("today.usual.0")
        rule.assertNothingIsCut(atLeast = 8)
        type("2 eggs, 300 kcal, greek", best = "Greek")
        rule.assertNothingIsCut(atLeast = 12)
    }

    /** One stop for each thing there is, and each says all of itself. */
    @Test
    fun whatAReaderHears() {
        open()
        startTyping()
        type("2 eggs, banana", best = "Banana")
        val best = said("today.match.0")
        assertTrue(best, best.contains(" kcal") && best.endsWith("Return logs it with the 1 typed before it"))
        assertEquals("Also logging, Egg, 2 large · 92 g", said("composer.chips"))
        assertTrue(
            said("today.typingHeader"),
            Regex("^[\\d,]+ kcal left, [\\d,]+ after it\\. Then ").containsMatchIn(said("today.typingHeader")),
        )
        val field = nodes("today.composer").single().config
        assertEquals("With words in it too", "Add food", field.getOrNull(SemanticsProperties.StateDescription))
        assertEquals(
            "It would be read in place of none of them",
            null,
            field.getOrNull(SemanticsProperties.ContentDescription),
        )
        assertEquals("2 eggs, banana", typed())
        assertEquals("Log it", said("today.send"))
        assertNotEquals(null, nodes("today.send").single().config.getOrNull(SemanticsActions.OnClick))
    }

    private companion object {
        const val TUESDAY = "2026-12-15"

        /** More than any of the pages has. */
        const val MOST_STOPS = 80
    }
}
