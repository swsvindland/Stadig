package dev.svindland.stadig.macro

import android.os.SystemClock
import android.view.InputDevice
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.View
import android.view.ViewGroup
import android.view.ViewTreeObserver
import android.view.accessibility.AccessibilityNodeInfo
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.ime
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.ExperimentalComposeUiApi
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toPixelMap
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.node.RootForTest
import androidx.compose.ui.platform.InterceptPlatformTextInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getAllSemanticsNodes
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertHasClickAction
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertIsNotDisplayed
import androidx.compose.ui.test.assertIsNotFocused
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.click
import androidx.compose.ui.test.doubleClick
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.isFocused
import androidx.compose.ui.test.isHeading
import androidx.compose.ui.test.junit4.StateRestorationTester
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performImeAction
import androidx.compose.ui.test.performKeyInput
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.performSemanticsAction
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
import dev.svindland.stadig.macro.shared.MacroFoodsRequest
import dev.svindland.stadig.macro.shared.MacroLogRequest
import dev.svindland.stadig.macro.shared.deleteFoods
import dev.svindland.stadig.macro.shared.logDay
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.awaitCancellation
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import java.util.UUID
import java.util.concurrent.ConcurrentLinkedQueue
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger
import kotlin.math.abs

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

private const val SHIFT = KeyEvent.META_SHIFT_ON or KeyEvent.META_SHIFT_LEFT_ON

/**
 * The composer on the app's tabs, over the real Swift core and the catalog that ships: what's typed and what it could be, what each tap
 * logs, and where it all stands with the emulator's own keyboard up.
 */
class ComposerTest {
    private lateinit var bridge: HeldComposer

    @get:Rule(order = 0)
    val app = ModelRule { real -> HeldComposer(real).also { bridge = it } }

    @get:Rule(order = 1)
    val phone = PhoneRule()

    @get:Rule(order = 2)
    val appsWindow = AppsWindow()

    @get:Rule(order = 3)
    val rule = createAndroidComposeRule<ComponentActivity>()

    private val screen by lazy { StateRestorationTester(rule) }

    /** How high the app's window is; null is as high as the phone's. */
    private var windowHeight by mutableStateOf<Dp?>(null)

    /** How much of the screen the keyboard has as it comes and goes. [keyboardHeight] is where it's going. */
    private var keyboardNow: () -> Int = { 0 }

    /** Compose's own view, which the page is in. */
    private lateinit var page: View

    /** A key takes the whole phone out of touch mode, and an Enter could pass for the first of two in the next test. */
    @After
    fun afterTheKeys() {
        InstrumentationRegistry.getInstrumentation().setInTouchMode(true)
        forgetEnters()
    }

    /** With [connects] false a field with the focus has nothing that types into it, and so brings up no keyboard. */
    @OptIn(ExperimentalComposeUiApi::class)
    private fun open(
        vararg arguments: String,
        fontScale: Float = 1f,
        waitFor: String = "today.calories",
        connects: Boolean = true,
    ) {
        app.seed("-seedSampleData", "-seedPlan", "-seedToday")
        val parsed = LaunchArguments.parse(arguments.toList(), debug = true)
        screen.setContent {
            val keyboard = WindowInsets.ime
            val density = LocalDensity.current
            val view = LocalView.current
            SideEffect {
                keyboardNow = { keyboard.getBottom(density) }
                page = view
            }
            CompositionLocalProvider(LocalDensity provides Density(density.density, fontScale)) {
                Box(Modifier.fillMaxSize(), Alignment.BottomCenter) {
                    Box(windowHeight?.let { Modifier.height(it) } ?: Modifier.fillMaxHeight()) {
                        val content: @Composable () -> Unit = {
                            MacroTheme { RootScreen(app.model, parsed, clock = { app.now }) }
                        }
                        if (connects) {
                            content()
                        } else {
                            InterceptPlatformTextInput(
                                { _, _ -> awaitCancellation() },
                                content,
                            )
                        }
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

    private fun waitUntil(
        what: String = "It's as it should be",
        condition: () -> Boolean,
    ) = rule.waitUntil(what, READY_MILLIS, condition)

    private fun waitFor(tag: String) = waitUntil("$tag is there") { nodes(tag).isNotEmpty() }

    private fun waitForNo(tag: String) = waitUntil("$tag has gone") { nodes(tag).isEmpty() }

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
        waitUntil("\"$words\" is there") {
            rule.onAllNodes(hasText(words, substring = true)).fetchSemanticsNodes().isNotEmpty()
        }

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

    private fun keyboardHeight(): Int = atTheFoot(WindowInsetsCompat.Type.ime())

    /** All the way, by when what stands over it stands still. */
    private fun waitUntilTheKeyboardIsUp() {
        waitUntil { keyboardHeight() > 0 && keyboardNow() == keyboardHeight() }
        rule.waitForIdle()
    }

    /** What the phone's own bar has of its foot: 24 dp or 48 on most. That isn't the app's, so a window's height is reckoned without it. */
    private fun phonesBar(): Dp = with(rule.density) { atTheFoot(WindowInsetsCompat.Type.navigationBars()).toDp() }

    private fun atTheFoot(what: Int): Int {
        var pixels = 0
        rule.runOnUiThread {
            val insets = rule.activity.window.decorView.rootWindowInsets
            pixels = WindowInsetsCompat.toWindowInsetsCompat(insets).getInsets(what).bottom
        }
        return pixels
    }

    /**
     * Android lifts a window over the keyboard by itself, unless it had asked for another way before it was up ([AppsWindow]). Where things
     * stand as the keyboard comes up would be Android's doing here, and not the app's.
     */
    @Test
    fun theWindowStandsStillAsTheKeyboardComes() {
        open()
        val root = rule.activity.window.decorView
        val lifts = ConcurrentLinkedQueue<Int>()
        val look =
            ViewTreeObserver.OnDrawListener {
                // Once the frame is drawn, which is when it's lifted.
                val _ =
                    root.handler.postAtFrontOfQueue {
                        val at = IntArray(2).also(root::getLocationInWindow)
                        val _ = lifts.add(-at[1])
                    }
            }
        rule.runOnUiThread { root.viewTreeObserver.addOnDrawListener(look) }
        startTyping()
        waitUntilTheKeyboardIsUp()
        rule.runOnUiThread { root.viewTreeObserver.removeOnDrawListener(look) }
        assertTrue("It was drawn as the keyboard came", lifts.size > 1)
        assertEquals("How far it was lifted, frame by frame: $lifts", setOf(0), lifts.toSet())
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
        waitUntilTheKeyboardIsUp()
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

    /** Out of the field, with what was typed beside them logged. The page is in sight again when that closes. */
    @Test
    fun wordsNothingIsFoundForOpenTheLogger() {
        open()
        val before = foods()
        startTyping()
        type("2 eggs, flurbx", best = "Find “flurbx”")
        rule.onNodeWithTag("today.match.0").assertHasClickAction()
        rule.onNodeWithTag("today.composer").performImeAction()
        waitFor("logger.search")
        waitUntil { typed("logger.search") == "flurbx" }
        waitUntil { foods().size == before.size + 1 }
        press("logger.done")
        waitForNo("logger.search")
        assertEquals("", typed())
        rule.onNodeWithTag("today.screen").assertIsDisplayed()

        // What a sheet was over takes no second tap as it goes.
        rule.letADoubleTapPass()
        startTyping()
        type("zorblat", best = "Find “zorblat”")
        press("today.match.0")
        waitUntil { nodes("logger.search").isNotEmpty() && typed("logger.search") == "zorblat" }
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
        // All the way: one that goes on its way up can be back in a moment, and is waited for.
        waitUntilTheKeyboardIsUp()
        rule.runOnUiThread {
            val window = rule.activity.window
            WindowCompat.getInsetsController(window, window.decorView).hide(WindowInsetsCompat.Type.ime())
        }
        waitUntil { keyboardHeight() == 0 }
        rule.waitForIdle()
        rule.onNodeWithTag("today.composer").assertIsNotFocused()
        rule.onNodeWithTag("today.screen").assertIsDisplayed()
    }

    /**
     * Has the page hear of a keyboard only as [ToldKeyboard] tells of it, with the caret in the field and [words] there. From here the time
     * goes on only as the test has it.
     */
    private fun typeWithAToldKeyboard(words: String = "eg"): ToldKeyboard {
        open(connects = false)
        val told = rule.runOnUiThread { ToldKeyboard(page, rule.activity.window) }
        startTyping()
        rule.onNodeWithTag("today.composer").performTextInput(words)
        rule.waitForIdle()
        assertEquals("The phone's own keyboard is up", 0, keyboardHeight())
        rule.mainClock.autoAdvance = false
        return told
    }

    /** The keyboard does [what], and the page has a few frames with it: a fraction of the time that one has to come back. */
    private fun ToldKeyboard.then(what: ToldKeyboard.() -> Unit) {
        rule.runOnUiThread { what() }
        repeat(FRAMES) { rule.mainClock.advanceTimeByFrame() }
    }

    private fun isTyping(): Boolean = nodes("today.typingHeader").isNotEmpty()

    /** Asked for a moment after it went, Android says it's coming, that it isn't, and brings it then. The composer closed as it came up. */
    @Test
    fun aKeyboardThatsCalledOffAndComesAfterAllDoesntCloseIt() {
        val keyboard = typeWithAToldKeyboard()
        keyboard.then { headsFor(TALL + 24) }
        keyboard.then { passes(TALL / 2) }
        keyboard.then { isCalledOff() }
        assertTrue("Called off on its way up", isTyping())
        keyboard.then { passes(TALL) }
        keyboard.then { passes(TALL + 24) }
        keyboard.then { stops() }
        assertTrue("Where it was headed, though it isn't there", isTyping())
        rule.mainClock.advanceTimeBy(1_000)
        keyboard.then { headsFor(TALL) }
        rule.mainClock.advanceTimeBy(COMES_BACK)
        assertTrue("On its way again", isTyping())
        keyboard.then { arrives() }
        rule.mainClock.advanceTimeBy(COMES_BACK)
        assertTrue("Up", isTyping())
        assertEquals("eg", typed())
        // Now it has been up, and its going is the way out.
        keyboard.then { headsFor(0) }
        assertFalse("Put away", isTyping())
        assertEquals("eg", typed())
    }

    /** What's still seen of it on its way is no news: its time is from when it was called off. */
    @Test
    fun oneThatDoesntComeBackClosesItOnceItsTimeIsUp() {
        val keyboard = typeWithAToldKeyboard()
        keyboard.then { headsFor(TALL) }
        keyboard.then { passes(TALL / 2) }
        keyboard.then { isCalledOff() }
        for (step in 9..16) {
            keyboard.then { passes(TALL * step / 16) }
        }
        val gone = (1 + 8) * FRAMES * FRAME_MILLIS
        rule.mainClock.advanceTimeBy(COMES_BACK - gone - 2 * FRAME_MILLIS)
        assertTrue("Before its time is up", isTyping())
        rule.mainClock.advanceTimeBy(6 * FRAME_MILLIS)
        assertFalse("After it", isTyping())
        assertEquals("eg", typed())
        rule.onNodeWithTag("today.composer").assertIsNotFocused()
        // And that was that: the field is there to be typed in again.
        rule.mainClock.autoAdvance = true
        startTyping()
        rule.mainClock.advanceTimeBy(COMES_BACK)
        assertTrue("Typed in again", isTyping())
    }

    @Test
    fun oneThatWasUpClosesItAsItGoes() {
        val keyboard = typeWithAToldKeyboard()
        keyboard.then { headsFor(TALL) }
        keyboard.then { arrives() }
        // Another of its faces, with emoji, is higher, and it's as much up on the way there.
        keyboard.then { headsFor(TALL + 40) }
        keyboard.then { headsFor(0) }
        assertFalse(isTyping())
        assertEquals("eg", typed())
    }

    /** With the phone's animations off it's there from one frame to the next, and is as much up. */
    @Test
    fun soDoesOneThatComesAtOnce() {
        val keyboard = typeWithAToldKeyboard()
        keyboard.then {
            headsFor(TALL)
            arrives()
        }
        assertTrue("Up", isTyping())
        keyboard.then { headsFor(0) }
        assertFalse("Put away", isTyping())
        assertEquals("eg", typed())
    }

    /** Closed and tapped at once: Android tells of the last keyboard's going only once the field is typed in again. */
    @Test
    fun theLastKeyboardsGoingDoesntCloseIt() {
        val keyboard = typeWithAToldKeyboard()
        keyboard.then { headsFor(TALL) }
        keyboard.then { arrives() }
        back()
        repeat(FRAMES) { rule.mainClock.advanceTimeByFrame() }
        assertFalse("After Back", isTyping())
        rule.letADoubleTapPass()
        rule.onNodeWithTag("today.composer").performClick()
        repeat(FRAMES) { rule.mainClock.advanceTimeByFrame() }
        assertTrue("Typed in again", isTyping())
        keyboard.then { headsFor(0) }
        assertTrue("The last one goes", isTyping())
        keyboard.then { headsFor(TALL) }
        rule.mainClock.advanceTimeBy(COMES_BACK)
        assertTrue("Its own is on its way", isTyping())
        keyboard.then { arrives() }
        keyboard.then { headsFor(0) }
        assertFalse("And goes", isTyping())
    }

    /** Tapped sooner still, before the last one has moved: the one that's asked for is as high as that from the start, and can be called off too. */
    @Test
    fun aKeyboardThatStartsWhereTheLastOneStoodCanBeCalledOffToo() {
        val keyboard = typeWithAToldKeyboard()
        keyboard.then { headsFor(TALL) }
        keyboard.then { arrives() }
        back()
        repeat(FRAMES) { rule.mainClock.advanceTimeByFrame() }
        rule.letADoubleTapPass()
        rule.onNodeWithTag("today.composer").performClick()
        repeat(FRAMES) { rule.mainClock.advanceTimeByFrame() }
        assertTrue("Typed in again", isTyping())
        keyboard.then { headsFor(0) }
        keyboard.then { headsFor(TALL) }
        keyboard.then { isCalledOff() }
        assertTrue("Called off", isTyping())
        rule.mainClock.advanceTimeBy(1_000)
        keyboard.then { headsFor(TALL) }
        rule.mainClock.advanceTimeBy(COMES_BACK)
        assertTrue("On its way again", isTyping())
        keyboard.then { arrives() }
        keyboard.then { headsFor(0) }
        assertFalse("Put away", isTyping())
        assertEquals("eg", typed())
    }

    /** What had the focus before the field is no field, and the last keyboard changed its face for that. It changes it back, and only then goes. */
    @Test
    fun theLastOneWithAnotherFaceIsStillTheLastOne() {
        val keyboard = typeWithAToldKeyboard()
        keyboard.then { headsFor(TALL) }
        keyboard.then { arrives() }
        back()
        repeat(FRAMES) { rule.mainClock.advanceTimeByFrame() }
        rule.letADoubleTapPass()
        rule.onNodeWithTag("today.composer").performClick()
        repeat(FRAMES) { rule.mainClock.advanceTimeByFrame() }
        keyboard.then { headsFor(TALL + 24) }
        keyboard.then { arrives() }
        keyboard.then { headsFor(0) }
        assertTrue("The last one goes", isTyping())
        keyboard.then { headsFor(TALL) }
        keyboard.then { isCalledOff() }
        assertTrue("Called off, where it stood", isTyping())
        keyboard.then { passes(TALL / 2) }
        keyboard.then { headsFor(TALL) }
        keyboard.then { arrives() }
        assertTrue("Its own is up", isTyping())
        keyboard.then { headsFor(0) }
        assertFalse("And goes", isTyping())
    }

    /** Back is no less the way out while a keyboard has its time to come back, and what's typed in next has nothing to do with that one. */
    @Test
    fun backDoesntWaitForAKeyboardToComeBack() {
        val keyboard = typeWithAToldKeyboard()
        keyboard.then { headsFor(TALL) }
        keyboard.then { isCalledOff() }
        assertTrue(isTyping())
        back()
        repeat(FRAMES) { rule.mainClock.advanceTimeByFrame() }
        assertFalse("After Back", isTyping())
        rule.mainClock.autoAdvance = true
        rule.onNodeWithTag("today.composer").performClick()
        waitFor("today.typingHeader")
        rule.mainClock.advanceTimeBy(COMES_BACK)
        assertTrue("Typed in again", isTyping())
        assertEquals("eg", typed())
    }

    @Test
    fun norDoesATapBesideIt() {
        val keyboard = typeWithAToldKeyboard()
        keyboard.then { headsFor(TALL) }
        keyboard.then { isCalledOff() }
        assertTrue(isTyping())
        rule.onNodeWithTag("today.typingHeader").performTouchInput { click(topCenter) }
        repeat(FRAMES) { rule.mainClock.advanceTimeByFrame() }
        assertFalse(isTyping())
        assertEquals("eg", typed())
    }

    /** The focus goes on to what's over the field by a key, and with it the keyboard. */
    @Test
    fun aKeyboardThatGoesWithTheFocusHasNothingToComeBackFor() {
        val keyboard = typeWithAToldKeyboard(words = " ")
        InstrumentationRegistry.getInstrumentation().setInTouchMode(false)
        keyboard.then { headsFor(TALL) }
        keyboard.then { isCalledOff() }
        rule.mainClock.autoAdvance = true
        tabBack()
        waitForTheFocusOn("today.usual.3")
        rule.mainClock.advanceTimeBy(COMES_BACK)
        assertTrue(isTyping())
        waitForTheFocusOn("today.usual.3")
    }

    /** Two taps, one on what puts the keyboard away and one on the field while it goes. */
    @Test
    fun theFieldTappedAsTheKeyboardGoesIsTypedIn() {
        open()
        startTyping()
        waitUntilTheKeyboardIsUp()
        rule.onNodeWithTag("today.closeKeyboard").performClick()
        waitForNo("today.typingHeader")
        // By the phone's time: the test's own goes on without its keyboard.
        waitUntil { keyboardHeight() == 0 }
        rule.letADoubleTapPass()
        rule.onNodeWithTag("today.composer").performClick()
        waitFor("today.typingHeader")
        waitUntilTheKeyboardIsUp()
        assertTrue(isTyping())
        rule.onNodeWithTag("today.composer").assertIsFocused()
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
        for (action in listOf(KeyEvent.ACTION_DOWN, KeyEvent.ACTION_UP)) half(action, code, meta)
        rule.waitForIdle()
    }

    /** A key going down or let go of. One that's held goes down again and again, the first time as its 0th [repeat]. */
    private fun half(
        action: Int,
        code: Int,
        meta: Int,
        repeat: Int = 0,
    ) {
        val now = SystemClock.uptimeMillis()
        InstrumentationRegistry.getInstrumentation().sendKeySync(KeyEvent(now, now, action, code, repeat, meta))
    }

    private fun tab() = key(KeyEvent.KEYCODE_TAB)

    private fun tabBack() = key(KeyEvent.KEYCODE_TAB, SHIFT)

    private fun holdTabBack(repeat: Int) {
        half(KeyEvent.ACTION_DOWN, KeyEvent.KEYCODE_TAB, SHIFT, repeat)
        rule.waitForIdle()
    }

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

    /** As Tab is past the last of it. It went round from the first to the button beside the field, and the page was out of reach. */
    @Test
    fun shiftTabPastTheFirstIsTheWayOutToo() {
        open()
        startTypingWithKeys()
        waitFor("today.usual.3")
        for (tile in 3 downTo 0) {
            tabBack()
            waitForTheFocusOn("today.usual.$tile")
        }
        tabBack()
        assertEquals(emptyList<SemanticsNode>(), nodes("today.typingHeader"))
        assertNotEquals(null, stop("today.screen"))
        rule.onNodeWithTag("today.screen").assertIsDisplayed()
        tab()
        waitForTheFocusOn("today.composer")
    }

    /** The way to the page is only there for the key that takes it: with nothing left where the focus was, that isn't a way out. */
    @Test
    fun aRowThatGoesWithTheFocusLeavesItInTheComposer() {
        open()
        startTypingWithKeys()
        type("banana", best = "Banana")
        // Held, as its end may not be heard: the keyboard on the screen, which goes as this moves the focus, can keep that to itself.
        holdTabBack(0)
        waitForTheFocusOn("today.match.0")
        // The log is another, so the words are looked up again. They can't be, and the matches give way to that.
        val gone = foods().first()
        bridge.failsToAnswer.set(true)
        val delete = MacroFoodsRequest(UUID.randomUUID().toString(), listOf(gone.id))
        rule.runOnUiThread { app.scope.launch { app.model.deleteFoods(delete, gone.fullName) } }
        waitFor("composer.retry")
        waitForTheFocusOn("today.composer")
        rule.onNodeWithText("Couldn't look up your foods.").assertIsDisplayed()
        rule.onNodeWithTag("composer.retry").assertIsDisplayed()
        rule.onNodeWithTag("today.screen").assertIsNotDisplayed()
        // The key goes on from there.
        holdTabBack(1)
        waitForTheFocusOn("composer.retry")
        rule.onNodeWithTag("today.screen").assertIsNotDisplayed()
        half(KeyEvent.ACTION_UP, KeyEvent.KEYCODE_TAB, SHIFT)
    }

    /** Nothing is over it on the Log until something's typed, which stays. */
    @Test
    fun soItIsFromTheFieldAndFromAMatch() {
        openLog()
        for (words in listOf("", "banana")) {
            startTyping("tab.composer")
            waitUntil { keyboardHeight() > 0 }
            InstrumentationRegistry.getInstrumentation().setInTouchMode(false)
            if (words.isNotEmpty()) type(words, best = "Banana", tag = "tab")
            backToThePage("log.list")
            assertEquals(words, typed("tab.composer"))
        }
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

    /** The first puts the focus in the field, where the second is a Return: on no words by then, which is the way out. */
    @Test
    fun enterTwiceOnAMatchOrSendIsNotTheWayOut() {
        open()
        startTypingWithKeys()
        type("banana", best = "Banana")
        tabBack()
        waitForTheFocusOn("today.match.0")
        enterTwice(logged = 1)
        type("2 egg", best = "Egg")
        tab()
        waitForTheFocusOn("today.send")
        enterTwice(logged = 2)
    }

    /** Frame by frame, so that the second comes as soon as the words have gone. */
    private fun enterTwice(logged: Int) {
        rule.letADoubleTapPass()
        rule.mainClock.autoAdvance = false
        key(KeyEvent.KEYCODE_ENTER)
        waitUntil { bridge.logged.get() == logged }
        rule.waitForIdle()
        repeat(4) { rule.mainClock.advanceTimeByFrame() }
        assertEquals("", typed())
        key(KeyEvent.KEYCODE_ENTER)
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
        rule.onNodeWithTag("today.composer").assertIsFocused()
        assertEquals(logged, bridge.sent.size)
    }

    /** The words haven't been looked up yet, and nobody has seen what they'd be logged as. */
    @Test
    fun enterTwiceOnTryAgainLogsNothing() {
        open()
        startTypingWithKeys()
        bridge.failsToAnswer.set(true)
        rule.onNodeWithTag("today.composer").performTextInput("lentils")
        waitFor("composer.retry")
        tabBack()
        waitForTheFocusOn("composer.retry")
        bridge.failsToAnswer.set(false)
        rule.letADoubleTapPass()
        rule.mainClock.autoAdvance = false
        key(KeyEvent.KEYCODE_ENTER)
        rule.onNodeWithTag("today.composer").assertIsFocused()
        key(KeyEvent.KEYCODE_ENTER)
        rule.mainClock.autoAdvance = true
        waitFor("today.match.0")
        assertEquals(0, bridge.sent.size)
        assertEquals("lentils", typed())
        rule.onNodeWithTag("today.composer").assertIsFocused()
    }

    /** Android takes the focus from the tile as the finger comes down. That's no way out, and the tile is still under it. */
    @Test
    fun aFingerOnATileThatAKeyCameToLogsIt() = aFingerOnATile(from = "today.usual.3", ::tabBack)

    @Test
    fun soItDoesFromTheButtonBesideTheField() = aFingerOnATile(from = "today.closeKeyboard", ::tab)

    private fun aFingerOnATile(
        from: String,
        key: () -> Unit,
    ) {
        open()
        startTypingWithKeys()
        waitFor("today.usual.3")
        key()
        waitForTheFocusOn(from)
        // All the way down: the tiles go with it.
        waitUntil { keyboardHeight() == 0 && keyboardNow() == 0 }
        rule.waitForIdle()
        assertFalse(asksForTheKeyboard())
        val tile = bounds("today.usual.3")
        rule.letADoubleTapPass()
        val lift = touch(tile.center)
        rule.onNodeWithTag("today.typingHeader").assertIsDisplayed()
        rule.onNodeWithTag("today.composer").assertIsFocused()
        assertEquals("it hasn't moved from under the finger", tile, bounds("today.usual.3"))
        lift()
        waitUntil { bridge.logged.get() == 1 }
        rule.onNodeWithTag("today.typingHeader").assertIsDisplayed()
        assertFalse("It would move the tiles", asksForTheKeyboard())
        rule.letADoubleTapPass()
        touch(bounds("today.composer").center)()
        assertTrue("A finger on the field does", asksForTheKeyboard())
        back()
        rule.waitForIdle()
        rule.onNodeWithTag("today.screen").assertIsDisplayed()
    }

    /** Whether something here is being typed in with the phone's own keyboard, which takes a while to come and go. */
    private fun asksForTheKeyboard(): Boolean =
        rule.runOnUiThread { rule.activity.currentFocus?.onCheckIsTextEditor() == true }

    /** By way of the window, which is told by it that keys are over with: a touch a test gives to Compose says nothing of that. */
    private fun touch(at: Offset): () -> Unit {
        val began = SystemClock.uptimeMillis()

        fun send(action: Int) {
            val event = MotionEvent.obtain(began, SystemClock.uptimeMillis(), action, at.x, at.y, 0)
            event.source = InputDevice.SOURCE_TOUCHSCREEN
            InstrumentationRegistry.getInstrumentation().sendPointerSync(event)
            event.recycle()
            rule.waitForIdle()
        }
        send(MotionEvent.ACTION_DOWN)
        return { send(MotionEvent.ACTION_UP) }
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

    /** The page goes into the ground on its way under the composer, and the message stands on the same foot. */
    @Test
    fun theUndoMessageDoesntFadeWithThePage() {
        open()
        startTyping()
        press("today.usual.0")
        waitFor("toast.undo")
        back()
        waitForNo("today.typingHeader")
        rule.waitForIdle()
        val drawn = rule.onNodeWithTag("toast").captureToImage().toPixelMap()
        // Down its left edge: inside of the margin around it (12) and the corners, and beside the words (28).
        val inset = with(rule.density) { 20.dp.roundToPx() }
        val colours = (inset until drawn.height - inset).map { drawn[inset, it] }.toSet()
        assertEquals("$colours", 1, colours.size)
    }

    /** The bar of a day in Today's week goes over into the ground, and isn't cut where the field's own begins. */
    @Test
    fun thePageFadesOutOverTheField() {
        open()
        val at = aDayOverTheField(over = 28.dp)
        val drawn = rule.onRoot().captureToImage().toPixelMap()
        val ground = bounds("today.composer").top - with(rule.density) { 8.dp.toPx() }

        fun colour(over: Dp) = drawn[at.x.toInt(), (ground - with(rule.density) { over.toPx() }).toInt()]

        fun differs(over: Dp) =
            listOf(Color::red, Color::green, Color::blue).maxOf { abs(it(colour(over)) - it(colour((-2).dp))) }
        assertTrue("${colour(1.dp)} on ${colour((-2).dp)}", differs(over = 1.dp) < 0.02f)
        assertTrue("${colour(36.dp)} on ${colour((-2).dp)}", differs(over = 36.dp) > 0.02f)
    }

    /** Scrolls Today until the first day of its week is [over] the field, and says where that is. */
    private fun aDayOverTheField(over: Dp): Offset {
        val at = bounds("today.composer").top - with(rule.density) { over.toPx() }
        val day = "today.thisWeek.day.0"
        // Wherever it is: with a bar at the phone's foot it's out of sight before this.
        val below = nodes(day).single().let { it.positionInRoot.y + it.size.height / 2f } - at
        rule.onNodeWithTag("today.screen").performSemanticsAction(SemanticsActions.ScrollBy) { val _ = it(0f, below) }
        rule.waitForIdle()
        val row = bounds(day)
        assertTrue("$row isn't at $at", at > row.top && at < row.bottom)
        return Offset(row.center.x, at)
    }

    /** Tab by Tab through the [page] and back: each thing that gets the focus is brought in sight, and not under the field. */
    private fun everyStopIsClear(
        page: String,
        composer: String,
    ) {
        val stops = tabThrough(page) { isClear(it, composer) }
        assertTrue("$stops, and the page has to scroll for one of them", scrolled(page) > 0)
        waitForTheFocusOn(composer)
        backToThePage(page)
        for ((back, before) in stops.asReversed().withIndex()) {
            if (back > 0) tabBack()
            val at = stop(page)
            assertEquals("$back back in $stops", before, at?.said())
            isClear(checkNotNull(at), composer)
        }
    }

    /** From the field, by what's over it. */
    private fun backToThePage(page: String) {
        var press = 0
        while (nodes("today.typingHeader").isNotEmpty() && press < MOST_STOPS) {
            press += 1
            tabBack()
        }
        assertNotEquals("$press back", null, stop(page))
        waitUntil { keyboardNow() == 0 }
        rule.waitForIdle()
    }

    /** What has the focus on the [page]. */
    private fun stop(page: String): SemanticsNode? =
        rule.onAllNodes(isFocused() and hasAnyAncestor(hasTestTag(page))).fetchSemanticsNodes().singleOrNull()

    /** Tab by Tab to the end of the [page], and what each stop says. */
    private fun tabThrough(
        page: String,
        each: (SemanticsNode) -> Unit = {},
    ): List<String> {
        InstrumentationRegistry.getInstrumentation().setInTouchMode(false)
        val stops = mutableListOf<String>()
        repeat(MOST_STOPS) {
            tab()
            val at = stop(page)
            if (at == null && stops.isNotEmpty()) return stops
            if (at == null) return@repeat
            stops += at.said()
            each(at)
        }
        throw AssertionError("It doesn't end: $stops")
    }

    /** The whole of it is in sight, over the [composer]. */
    private fun isClear(
        at: SemanticsNode,
        composer: String,
    ) {
        val seen = at.boundsInRoot
        val foot = bounds(composer).top
        assertTrue(
            "${at.said()}: $seen of ${at.size}, over $foot",
            seen.height >= at.size.height - 1 && seen.bottom <= foot,
        )
    }

    /** Nothing covers the end of what scrolls sideways: it goes only as far as it takes to have the next chip in sight. */
    @Test
    fun aRowOfChipsGoesNoFurtherThanItHasTo() {
        openLog()
        InstrumentationRegistry.getInstrumentation().setInTouchMode(false)
        val chip = hasTestTag("log.again") or hasTestTag("log.againMeal")

        fun atChip() = rule.onAllNodes(chip and isFocused()).fetchSemanticsNodes().singleOrNull()

        fun start() =
            rule
                .onAllNodes(chip)
                .onFirst()
                .fetchSemanticsNode()
                .positionInRoot.x
        var press = 0
        while (atChip() == null && press < MOST_STOPS) {
            press += 1
            tab()
        }
        val end = bounds("log.list").right - start()
        var moves = 0
        while (press < MOST_STOPS) {
            press += 1
            val before = start()
            tab()
            val at = atChip() ?: break
            if (start() == before) continue
            moves += 1
            assertEquals(at.said(), end, at.positionInRoot.x + at.size.width, 1f)
        }
        assertTrue("The chips are all in sight at once", moves > 0)
    }

    /** As on a phone on its side, with words left in the field: the matches are there where the page's heading has its room as well. */
    @Test
    fun theHeadingIsClearOfTheMatchesInALowWindow() {
        for ((tab, title, field) in listOf(
            Triple("today", "Today", "today"),
            Triple("log", "Log", "tab"),
            Triple("plan", "Plan", "tab"),
        )) {
            if (tab == "today") open() else rule.onNodeWithTag("tab.$tab").performClick()
            waitFor("$field.composer")
            // The page came up under the finger that asked for it.
            rule.letADoubleTapPass()
            startTyping("$field.composer")
            type("chicken", best = "Chicken", field)
            waitFor("$field.match.1")
            back()
            waitForNo("today.typingHeader")
            waitUntil { keyboardHeight() == 0 }
            rule.waitForIdle()
            val heading = isHeading() and hasText(title)
            val high = rule.onNode(heading).fetchSemanticsNode()
            val fade = with(rule.density) { 40.dp.toPx() }
            // Without a bar there's just no room for the best match at 320, and just enough at 436.
            val windows =
                if (phonesBar() ==
                    0.dp
                ) {
                    listOf(320.dp to false, 436.dp to true)
                } else {
                    listOf(296.dp to false, 436.dp to true)
                }
            for ((window, isThere) in windows) {
                windowHeight = window + phonesBar()
                rule.waitForIdle()
                val low = rule.onNode(heading).fetchSemanticsNode()
                assertEquals("$title is whole in $window", high.size.height, low.boundsInRoot.height.toInt())
                val best = bounds("$field.match.0")
                val over = if (isThere) best.top else bounds("$field.composer").top
                assertTrue("$title ${low.boundsInRoot} over $over", low.boundsInRoot.bottom <= over - fade)
                val whole = if (isThere) nodes("$field.match.0").single().size.height else 0
                assertEquals("The best match in $window", whole, best.height.toInt())
                assertEquals("chicken", typed("$field.composer"))
            }
            windowHeight = null
            rule.waitForIdle()
        }
    }

    /** As on a phone on its side: its bar would leave the field whole, and half of it under the status bar's foot. */
    @Test
    fun aFailureWaitsWhereTheFieldWouldBeCut() {
        open()
        startTyping()
        waitUntil { keyboardHeight() > 0 }
        type("banana", best = "Banana")
        roomForABar(spare = { it / 2 })
        val place = bounds("today.composer")
        failALog()
        assertEquals(emptyList<SemanticsNode>(), nodes("root.problem"))
        assertEquals(place, bounds("today.composer"))
        assertEquals("banana", typed())
        val left = keyboardAsTheBarComes()
        back()
        waitFor("root.problem")
        assertEquals("not as it's on its way", 0, left.get())
        rule.onNodeWithTag("root.problem").assertIsDisplayed()
        press("root.tryAgain")
        waitUntil { typed() == "" }
        waitForNo("root.problem")
    }

    /** What's typed before the food in the field makes way for the bar. */
    @Test
    fun aFailureIsSaidWhereTheFieldHasItsRoom() {
        open()
        startTyping()
        waitUntil { keyboardHeight() > 0 }
        type("300 kcal, banana", best = "Banana")
        rule.onNodeWithTag("composer.chips").assertIsDisplayed()
        roomForABar(spare = { it + 4 })
        failALog()
        assertEquals("At this height the field has its room", 1, nodes("root.problem").size)
        assertEquals(nodes("today.composer").single().size.height, bounds("today.composer").height.toInt())
        rule.onNodeWithTag("composer.chips").assertIsNotDisplayed()
        assertTrue(keyboardHeight() > 0)
    }

    /** How much of the keyboard is still there in the first frame with the bar. A test that waits for the bar waits for the keyboard too. */
    private fun keyboardAsTheBarComes(): AtomicInteger {
        val left = AtomicInteger(-1)
        rule.runOnUiThread {
            val content = rule.activity.findViewById<ViewGroup>(android.R.id.content).getChildAt(0) as ViewGroup
            val root = content.getChildAt(0) as RootForTest
            content.viewTreeObserver.addOnPreDrawListener {
                val drawn = root.semanticsOwner.getAllSemanticsNodes(mergingEnabled = true)
                if (left.get() < 0 &&
                    drawn.any { it.config.getOrNull(SemanticsProperties.TestTag) == "root.problem" }
                ) {
                    left.set(keyboardNow())
                }
                true
            }
        }
        return left
    }

    private fun failALog() {
        rule.letADoubleTapPass()
        bridge.failsALog.set(true)
        rule.onNodeWithTag("today.composer").performImeAction()
        waitUntil { app.model.problem.value != null }
        rule.waitForIdle()
    }

    /** Makes the window as high as the keyboard, a failure's bar, the field, and what [spare] makes of the status bar's height. */
    private fun roomForABar(spare: (statusBar: Int) -> Int) {
        failALog()
        val field = bounds("today.composer")
        val around = with(rule.density) { 8.dp.toPx() }
        val screen = rule.activity.window.decorView.height
        val under = screen - field.bottom - around
        assertTrue("$under is the bar and the keyboard", under > keyboardHeight())
        press("root.dismiss")
        waitForNo("root.problem")
        var statusBar = 0
        rule.runOnUiThread {
            val insets = WindowInsetsCompat.toWindowInsetsCompat(rule.activity.window.decorView.rootWindowInsets)
            statusBar = insets.getInsets(WindowInsetsCompat.Type.statusBars()).top
        }
        assertTrue("There's a status bar to be clear of", statusBar > 0)
        windowHeight = with(rule.density) { (under + around + field.height + around + spare(statusBar)).toDp() }
        rule.waitForIdle()
        assertEquals(field.height, bounds("today.composer").height)
    }

    /** What fails again is another failure, whose bar takes the first one's place: the composer stands on it, and would drop and jump. */
    @Test
    fun aFailuresBarStaysAsAnotherTakesItsPlace() {
        open()
        startTyping()
        waitUntil { keyboardHeight() > 0 }
        type("banana", best = "Banana")
        bridge.failsALog.set(true)
        rule.onNodeWithTag("today.composer").performImeAction()
        waitFor("root.problem")
        rule.waitForIdle()
        assertTrue(keyboardHeight() > 0)
        val place = bounds("today.composer")
        val first = app.model.problem.value
        rule.letADoubleTapPass()
        bridge.failsALog.set(true)
        rule.mainClock.autoAdvance = false
        rule.onNodeWithTag("root.tryAgain").performClick()
        waitUntil { app.model.problem.value !== first }
        repeat(6) { frame ->
            rule.waitForIdle()
            rule.mainClock.advanceTimeByFrame()
            assertEquals("frame $frame", 1, nodes("root.problem").size)
            assertEquals("frame $frame", place, bounds("today.composer"))
        }
        rule.mainClock.autoAdvance = true
    }

    /** What shows through the fade over the field is under a finger there as anywhere: iOS lets touches through it too. */
    @Test
    fun aDragOnTheFadeScrollsToday() {
        open()
        dragOnTheFade("today.screen", "today.composer")
    }

    @Test
    fun soItDoesTheLog() {
        openLog()
        dragOnTheFade("log.list", "tab.composer")
    }

    @Test
    fun soItDoesThePlan() {
        open("-tab", "plan", waitFor = "plan.screen")
        dragOnTheFade("plan.screen", "tab.composer")
    }

    private fun dragOnTheFade(
        page: String,
        composer: String,
    ) {
        // The field's ground begins 8 over it, and the page fades out over the 40 before that.
        val stuck =
            listOf(9, 20, 33, 47).filter { over ->
                rule.onNodeWithTag(page).performSemanticsAction(SemanticsActions.ScrollBy) { val _ = it(0f, -FAR) }
                rule.waitForIdle()
                val top = scrolled(page)
                rule.letADoubleTapPass()
                val from = Offset(bounds(page).center.x, bounds(composer).top - with(rule.density) { over.dp.toPx() })
                rule.onRoot().performTouchInput { swipe(from, from.copy(y = from.y / 2)) }
                rule.waitForIdle()
                scrolled(page) <= top
            }
        assertEquals("So many dp over the field nothing scrolls", emptyList<Int>(), stuck)
    }

    @Test
    fun aTapOnARowInTheFadeIsTheRows() {
        open()
        val at = aDayOverTheField(over = 16.dp)
        rule.letADoubleTapPass()
        rule.onRoot().performTouchInput { click(at) }
        waitFor("log.left")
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
        // Its top: the foods' title comes up over the rest of it.
        val day =
            rule
                .onAllNodesWithTag("log.day")
                .onFirst()
                .fetchSemanticsNode()
                .boundsInRoot
        val at = day.topCenter + with(rule.density) { Offset(0f, 6.dp.toPx()) }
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

    private fun logsTo() =
        nodes("tab.composer")
            .single()
            .config
            .getOrNull(SemanticsProperties.ContentDescription)
            ?.single()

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

    /** The last food comes clear of the field, however large the type, and so does a past day's mark under it. */
    @Test
    fun theLastFoodIsClearOfTheField() = lastFood(fontScale = 1f)

    @Test
    fun soItIsAtTwiceTheFont() = lastFood(fontScale = 2f)

    private fun lastFood(fontScale: Float) {
        openLog(daysAgo = 1, fontScale = fontScale)
        val last = foods(TUESDAY).last()
        val food = hasTestTag("log.entry") and hasText("${last.fullName}, ${last.caption}", substring = true)
        for (row in listOf(food, hasText(rule.activity.getString(R.string.day_state_note)))) {
            rule.onNodeWithTag("log.list").performScrollToNode(row)
            val field = bounds("tab.composer")

            fun there() = rule.onNode(row).fetchSemanticsNode().boundsInRoot
            repeat(3) { if (there().bottom > field.top) swipeUpOn("log.list") }
            assertTrue("${there()} over $field", there().bottom <= field.top)
        }
    }

    @Test
    @Upright(360, 800)
    fun nothingIsCutAtTwiceTheFont() = nothingIsCut()

    @Test
    @Upright(320, 712)
    fun norOnANarrowPhone() = nothingIsCut()

    /** What's typed, what it could be and the day after it; then the one-tap foods. */
    private fun nothingIsCut() {
        openAtTwiceTheFont()
        type("2 eggs, 300 kcal, greek", best = "Greek")
        rule.assertNothingIsCut(atLeast = 12)
    }

    private fun openAtTwiceTheFont() {
        open(fontScale = 2f)
        startTyping()
        waitFor("today.usual.0")
        rule.assertNothingIsCut(atLeast = 8)
    }

    /**
     * On a phone 640 dp high with a bar at its foot there isn't room for all of it. What Return logs is whole, and what's left of the day goes
     * on under it: its top is in sight, and a finger brings the rest.
     */
    @Test
    @Upright(320, 640)
    fun onALowPhoneWhatsLeftOfTheDayScrollsAtTwiceTheFont() {
        openAtTwiceTheFont()
        type("2 eggs, 300 kcal, greek", best = "Greek")
        rule.assertNothingIsCut(atLeast = 6, except = "today.typingHeader")

        fun header() = nodes("today.typingHeader").single()
        val top = header()
        val shown = top.boundsInRoot
        assertTrue("$shown of ${top.size}", shown.height >= with(rule.density) { 24.dp.toPx() })
        assertEquals("It begins with its top", top.positionInRoot.y, shown.top, 1f)
        val up = shown.center.copy(y = shown.center.y - with(rule.density) { 60.dp.toPx() })
        repeat(5) { rule.onRoot().performTouchInput { swipe(shown.center, up) } }
        rule.waitForIdle()
        val foot = header()
        assertTrue("Something of it is in sight", foot.boundsInRoot.height > 0)
        assertEquals("It ends with its foot", foot.positionInRoot.y + foot.size.height, foot.boundsInRoot.bottom, 1f)
        rule.onNodeWithTag("today.composer").assertIsFocused()
        // Without a bar there's as much room as each of its lines needs.
        if (phonesBar() == 0.dp) rule.assertNothingIsCut(atLeast = 12)
    }

    /** One stop for each thing there is, and each says all of itself. */
    @Test
    fun whatAReaderHears() {
        open()
        startTyping()
        assertEquals(listOf("Add food") to "", fieldGiven())
        type("2 eggs, banana", best = "Banana")
        val best = said("today.match.0")
        assertTrue(best, best.contains(" kcal") && best.endsWith("Return logs it with the 1 typed before it"))
        assertEquals("Also logging, Egg, 2 large · 92 g", said("composer.chips"))
        assertTrue(
            said("today.typingHeader"),
            Regex("^[\\d,]+ kcal left, [\\d,]+ after it\\. Then ").containsMatchIn(said("today.typingHeader")),
        )
        assertEquals(listOf("Add food") to "2 eggs, banana", fieldGiven())
        assertEquals("Log it", said("today.send"))
        assertNotEquals(null, nodes("today.send").single().config.getOrNull(SemanticsActions.OnClick))
    }

    /**
     * What Android has of the field: its name, and what's typed. Compose writes over what a text field says of its state, and hands its
     * description on as a child of its own, which TalkBack says last ("Editing. banana. Edit box. Add food").
     */
    private fun fieldGiven(): Pair<List<String>, String> {
        rule.waitForIdle()

        fun parts(node: AccessibilityNodeInfo): List<AccessibilityNodeInfo> {
            node.refresh()
            return listOf(node) + (0 until node.childCount).mapNotNull(node::getChild).flatMap(::parts)
        }
        val automation = InstrumentationRegistry.getInstrumentation().uiAutomation
        var field: AccessibilityNodeInfo? = null
        // A screen that's just shown isn't Android's active window yet.
        waitUntil {
            field = automation.rootInActiveWindow?.let(::parts)?.singleOrNull { it.isEditable }
            field != null
        }
        val names = parts(checkNotNull(field)).mapNotNull { it.contentDescription?.toString() }
        return names to field?.text?.toString().orEmpty()
    }

    private companion object {
        const val TUESDAY = "2026-12-15"

        /** More than any of the pages has. */
        const val MOST_STOPS = 80

        /** Pixels, and more than any of the pages scrolls. */
        const val FAR = 100_000f

        /** Pixels, for a [ToldKeyboard]: less than any window has. */
        const val TALL = 280

        const val FRAMES = 3
        const val FRAME_MILLIS = 16L

        /** How long one that was called off on its way up has to be on its way again, by the test's clock, which runs by frames and not by the phone's. */
        const val COMES_BACK = 1_500L
    }
}
