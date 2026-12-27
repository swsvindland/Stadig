package dev.svindland.stadig.macro

import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.DropdownMenu
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.platform.WindowInfo
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.isDisplayed
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.design.ReadersFocus
import dev.svindland.stadig.design.readersPlace
import dev.svindland.stadig.design.rememberReadersFocus
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Rule
import org.junit.Test

/**
 * Where a reader's focus is once a menu has gone that was opened from "a". A test's reader never moves by itself, so what TalkBack makes of
 * a window that closes isn't seen here.
 */
class ReadersFocusTest {
    @get:Rule(order = 0)
    val reader = ReaderRule()

    @get:Rule(order = 1)
    val rule = createComposeRule()

    private var menu by mutableStateOf(false)
    private val scroll = ScrollState(0)
    private lateinit var focus: ReadersFocus
    private lateinit var window: WindowInfo

    @Before
    fun aPageThatScrolls() {
        reader.turn(on = true)
        rule.setContent {
            MacroTheme {
                focus = rememberReadersFocus()
                window = LocalWindowInfo.current
                Column(Modifier.height(PAGE.dp).verticalScroll(scroll)) {
                    for (id in listOf("a", "b", "c")) {
                        BasicText(id, Modifier.readersPlace(id).testTag(id).heightIn(min = 48.dp))
                    }
                    // Taller than what a message leaves of the page.
                    BasicText("tall", Modifier.readersPlace("tall").testTag("tall").height(TALL.dp))
                    Spacer(Modifier.height(900.dp))
                }
                DropdownMenu(expanded = menu, onDismissRequest = {}) { BasicText("Ignore", Modifier.testTag("menu")) }
            }
        }
    }

    private fun node(tag: String) = rule.onNodeWithTag(tag)

    private fun isThere(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    private fun isOn(tag: String) = rule.waitUntil("It's on $tag", 5_000) { reader.isOn(node(tag)) }

    private fun openTheMenu() {
        menu = true
        rule.waitUntil("The menu is up", 5_000) { node("menu").isDisplayed() && !window.isWindowFocused }
    }

    @Test
    fun itComesBackToWhatOpenedTheMenu() {
        reader.goTo(node("a"))
        rule.runOnUiThread { focus.comesBackTo("a") }
        openTheMenu()
        reader.goTo(node("menu"))
        menu = false
        isOn("a")
    }

    /** TalkBack is back there by itself as a rule, and Compose says no to what has the focus already. */
    @Test
    fun aSwipeOnIsNotTakenBack() {
        reader.goTo(node("a"))
        rule.runOnUiThread { focus.comesBackTo("a") }
        openTheMenu()
        rule.mainClock.autoAdvance = false
        menu = false
        var frames = 0
        while (frames < 600 && (isThere("menu") || !window.isWindowFocused)) {
            rule.mainClock.advanceTimeByFrame()
            Thread.sleep(10)
            frames += 1
        }
        rule.mainClock.advanceTimeBy(50)
        reader.goTo(node("c"))
        rule.mainClock.advanceTimeBy(300)
        isOn("c")
    }

    /** The sheet had nothing to open with. What's opened next isn't what the focus was to come back from. */
    @Test
    fun whatDoesntComeUpIsntWaitedFor() {
        rule.runOnUiThread { focus.comesBackTo("a") }
        rule.mainClock.advanceTimeBy(6_000)
        reader.goTo(node("c"))
        openTheMenu()
        menu = false
        rule.waitUntil("The menu has gone", 5_000) { !isThere("menu") && window.isWindowFocused }
        rule.mainClock.advanceTimeBy(1_500)
        isOn("c")
    }

    @Test
    fun whatHasGoneOutOfSightIsBroughtBack() {
        reader.goTo(node("a"))
        rule.runOnUiThread { focus.comesBackTo("a") }
        openTheMenu()
        reader.goTo(node("menu"))
        rule.runOnUiThread { val _ = scroll.dispatchRawDelta(600f) }
        menu = false
        isOn("a")
        node("a").assertIsDisplayed()
    }

    /** Its foot is clear of the message then, and its top is cut. It was looked at once more there, and went back down for its top. */
    @Test
    fun whatsTallerThanTheRoomGoesUpAndStays() {
        reader.goTo(node("a"))
        rule.runOnUiThread { focus.comesBackTo("tall") }
        openTheMenu()
        reader.goTo(node("menu"))
        menu = false
        isOn("tall")
        rule.waitForIdle()
        val foot = node("tall").fetchSemanticsNode().let { it.positionInRoot.y + it.size.height }
        with(rule.density) { assertEquals((PAGE - 72 * fontScale).dp.toPx(), foot, 2f) }
    }

    private companion object {
        const val PAGE = 300
        const val TALL = 260
    }
}
