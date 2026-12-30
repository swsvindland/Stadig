package dev.svindland.stadig.lift

import android.view.View
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.click
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performTouchInput
import androidx.core.graphics.Insets
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import androidx.test.core.app.ActivityScenario
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkDestination
import dev.svindland.stadig.design.InkNavigation
import dev.svindland.stadig.design.MessageButton
import dev.svindland.stadig.design.RootPage
import dev.svindland.stadig.design.RootProblem
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.design.TabPage
import dev.svindland.stadig.design.UndoMessage
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import dev.svindland.stadig.design.R as DesignR

/**
 * What both apps' roots are made of, put together as an app does: the page with its tab bar, what couldn't be saved under them, and the
 * snackbar over the page. The page here is one row that can be pressed anywhere. (Stadig Lift's own root is RootInsetsTest's.)
 */
class RootPageTest {
    @get:Rule
    val rule = createEmptyComposeRule()

    private var scenario: ActivityScenario<ComponentActivity>? = null
    private var atRoot by mutableStateOf(true)
    private var problem by mutableStateOf<RootProblem?>(null)
    private var undo by mutableStateOf<UndoMessage?>(null)

    /** The system bar's height, and the keyboard's, in pixels: the emulator has no bar at the bottom, so the window is given both. */
    private var keyboard = 0
    private val taps = mutableListOf<String>()

    @After
    fun close() {
        scenario?.close()
    }

    private fun host() {
        val launched = ActivityScenario.launch(ComponentActivity::class.java).also { scenario = it }
        launched.onActivity { activity ->
            activity.enableEdgeToEdge()
            val content = activity.findViewById<View>(android.R.id.content)
            ViewCompat.setOnApplyWindowInsetsListener(content) { _, insets ->
                WindowInsetsCompat
                    .Builder(insets)
                    .setInsets(WindowInsetsCompat.Type.navigationBars(), Insets.of(0, 0, 0, BAR))
                    .setInsets(WindowInsetsCompat.Type.ime(), Insets.of(0, 0, 0, keyboard))
                    .build()
            }
            activity.setContent {
                StadigTheme(accent = Ink.macro) {
                    RootPage(problem, undo) {
                        InkNavigation(TABS, selected = 0, { taps += TABS[it].label }, atRoot, covered = false) {
                            TabPage { Box(Modifier.fillMaxSize().testTag("row").clickable { taps += "row" }) }
                        }
                    }
                }
            }
            ViewCompat.requestApplyInsets(content)
        }
        rule.waitForIdle()
    }

    private fun type(height: Int) {
        keyboard = height
        scenario?.onActivity { ViewCompat.requestApplyInsets(it.findViewById(android.R.id.content)) }
        rule.waitForIdle()
    }

    private fun fail() {
        val away = MessageButton("Dismiss", "problem.dismiss") { problem = null }
        val again = MessageButton("Try again", "problem.again") {}
        rule.runOnUiThread { problem = RootProblem(Any(), "That wasn't saved.", "problem", away, again) }
        rule.waitForIdle()
    }

    private fun logged(): UndoMessage {
        val about = Any()
        val gone = { if (undo?.about === about) undo = null }
        return UndoMessage(about, "Water, 250 ml", "Undo", "Dismiss", onUndo = { taps += "undo" }, onGone = gone)
    }

    private fun log() {
        rule.runOnUiThread { undo = logged() }
        rule.waitUntil(timeoutMillis = 10_000) { shows("toast") }
        rule.waitForIdle()
    }

    private fun shows(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    private fun bounds(tag: String) = rule.onNodeWithTag(tag).fetchSemanticsNode().boundsInRoot

    private fun tapTwice(
        at: Offset,
        apart: Long,
    ) {
        rule.onRoot().performTouchInput {
            click(at)
            advanceEventTime(apart)
            click(at)
        }
        rule.waitForIdle()
    }

    /** The tab bar comes down to where the button was. */
    @Test
    fun aSecondTapOnTheProblemsDismissDoesntChangeTab() {
        host()
        for (apart in listOf(50L, 200L)) {
            fail()
            rule.letADoubleTapPass()
            val at = bounds("problem.dismiss").center
            tapTwice(at, apart)
            assertTrue("It went", !shows("problem"))
            val tabs = TABS.map { bounds(it.tag) }
            assertTrue("The tabs at $tabs come down to $at", tabs.any { it.contains(at) })
            assertEquals("With $apart ms between", emptyList<String>(), taps)
        }
        rule.letADoubleTapPass()
        rule.onRoot().performTouchInput { click(bounds("tab.plan").center) }
        rule.runOnIdle { assertEquals("The bar is only passing over that one", listOf("Plan"), taps) }
    }

    @Test
    fun aSecondTapOnUndoDoesntPressWhatIsUnderIt() {
        host()
        for (apart in listOf(50L, 200L)) {
            log()
            rule.letADoubleTapPass()
            taps.clear()
            val at = bounds("toast.undo").center
            assertTrue("The row is under it", bounds("row").contains(at))
            tapTwice(at, apart)
            assertEquals("With $apart ms between", listOf("undo"), taps)
            rule.letADoubleTapPass()
            assertTrue("It went", !shows("toast"))
            rule.onRoot().performTouchInput { click(at) }
            rule.runOnIdle { assertEquals("The row is only passing over that one", listOf("undo", "row"), taps) }
        }
    }

    /** Two glasses logged one after the other, as fast as anyone taps: the first one's snackbar doesn't swallow the second. */
    @Test
    fun aSnackbarComingDoesntHoldThePage() {
        host()
        val at = bounds("row").topCenter + Offset(0f, 100f)
        rule.onRoot().performTouchInput { click(at) }
        rule.runOnUiThread { undo = logged() }
        rule.waitUntil(timeoutMillis = 10_000) { shows("toast") }
        rule.onRoot().performTouchInput { click(at) }
        rule.runOnUiThread { undo = logged() }
        rule.onRoot().performTouchInput { click(at) }
        rule.runOnIdle { assertEquals(listOf("row", "row", "row"), taps) }
    }

    /** Whatever is at the foot of the page, the snackbar is over it and hides none of it. */
    @Test
    fun theSnackbarStandsOnWhatIsUnderThePage() {
        host()
        log()
        val foot =
            rule
                .onRoot()
                .fetchSemanticsNode()
                .boundsInRoot.bottom

        fun assertStandsAt(
            whose: String,
            y: Float,
        ) {
            rule.waitForIdle()
            assertEquals("On $whose", y, bounds("toast").bottom, 1f)
        }
        assertStandsAt("the tabs", bounds("tab.today").top)
        rule.runOnUiThread { atRoot = false }
        assertStandsAt("the system's bar", foot - BAR)
        fail()
        assertStandsAt("the problem", bounds("problem").top)
        rule.runOnUiThread { atRoot = true }
        assertStandsAt("the tabs over the problem", bounds("tab.today").top)
        assertEquals("The tabs stand on the problem", bounds("problem").top, bounds("tab.today").bottom, 1f)
        rule.runOnUiThread { problem = null }
        type(KEYBOARD)
        assertStandsAt("the keyboard", foot - KEYBOARD)
        rule.runOnUiThread { atRoot = false }
        assertStandsAt("the keyboard on a pushed page", foot - KEYBOARD)
        type(0)
        assertStandsAt("the system's bar again", foot - BAR)
    }

    private companion object {
        const val BAR = 48
        const val KEYBOARD = 210

        val TABS =
            listOf(
                InkDestination("Today", DesignR.drawable.ic_book, "tab.today"),
                InkDestination("Plan", DesignR.drawable.ic_pencil, "tab.plan"),
            )
    }
}
