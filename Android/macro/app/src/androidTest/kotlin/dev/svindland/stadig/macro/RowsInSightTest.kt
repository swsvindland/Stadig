package dev.svindland.stadig.macro

import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.DropdownMenu
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.platform.WindowInfo
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.isDisplayed
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.design.RootPage
import dev.svindland.stadig.design.RowsFocus
import dev.svindland.stadig.design.UndoMessage
import dev.svindland.stadig.design.followedBy
import dev.svindland.stadig.design.rememberRowsFocus
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test

/**
 * The row that a reader's focus goes on to, as the one before it is deleted and a message says so. The page is scrolled, with the end of a
 * tall "a" over "b" and "c": once "a" has gone they're out of sight, unless the page is brought back to them.
 */
class RowsInSightTest {
    @get:Rule(order = 0)
    val reader = ReaderRule()

    @get:Rule(order = 1)
    val rule = createComposeRule()

    private var rows by mutableStateOf(listOf("a", "b", "c"))
    private var said by mutableStateOf<UndoMessage?>(null)
    private var menu by mutableStateOf(false)
    private lateinit var scroll: ScrollState
    private lateinit var focus: RowsFocus
    private lateinit var window: WindowInfo

    @Before
    fun aPageThatIsScrolled() {
        reader.turn(on = true)
        scroll = ScrollState(with(rule.density) { 900.dp.roundToPx() })
        rule.setContent {
            MacroTheme {
                RootPage(problem = null, said) {
                    focus = rememberRowsFocus()
                    window = LocalWindowInfo.current
                    Column(Modifier.fillMaxSize().testTag("page").verticalScroll(scroll)) {
                        for (id in rows) {
                            key(id) {
                                val height = if (id == "a") 1000.dp else 60.dp
                                BasicText(id, Modifier.followedBy(focus, id).testTag(id).height(height))
                            }
                        }
                        Spacer(Modifier.height(2000.dp))
                    }
                    DropdownMenu(
                        expanded = menu,
                        onDismissRequest = {},
                    ) { BasicText("Ignore", Modifier.testTag("menu")) }
                }
            }
        }
    }

    private fun node(tag: String) = rule.onNodeWithTag(tag)

    private fun isThere(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    private fun waitForTheReaderOn(tag: String) = rule.waitUntil("It's on $tag", 5_000) { reader.isOn(node(tag)) }

    /** Each says the same, whichever row it's about, and so is as high as the others. */
    private fun say(row: String) {
        said = UndoMessage(Any(), "Deleted", "Undo", "Dismiss", onUndo = {}, onGone = {}, row = row)
    }

    private fun frames(until: () -> Boolean) =
        rule.waitUntil("What's waited for is there", 5_000) {
            rule.mainClock.advanceTimeByFrame()
            until()
        }

    /** With "a" on its way out, and still on the page. */
    private fun goOnFromA() {
        reader.goTo(node("a"))
        rule.runOnUiThread { focus.leave("a", rows) }
        waitForTheReaderOn("b")
    }

    private fun isInSightWithTheReader(tag: String) {
        rule.waitForIdle()
        val row = node(tag).fetchSemanticsNode()
        val message = node("toast").fetchSemanticsNode().positionInRoot
        val seen = row.boundsInRoot
        assertTrue(
            "It's at $seen, and the message at $message",
            seen.height >= row.size.height - 1 && seen.bottom <= message.y,
        )
        waitForTheReaderOn(tag)
    }

    @Test
    fun itsBroughtBackOnceTheDeletedOneHasGone() {
        goOnFromA()
        rule.mainClock.autoAdvance = false
        say("a")
        frames { isThere("toast") }
        rule.mainClock.advanceTimeBy(200)
        rows = rows - "a"
        rule.mainClock.autoAdvance = true
        isInSightWithTheReader("b")
    }

    @Test
    fun itsBroughtBackWithTheMessageAfterThat() {
        goOnFromA()
        rows = rows - "a"
        rule.waitForIdle()
        say("a")
        rule.waitUntil("The message is up", 5_000) { isThere("toast") }
        isInSightWithTheReader("b")
    }

    /** A message stays until it's answered, so there's often one up. The next takes its place, and nothing else changes. */
    @Test
    fun itsBroughtBackUnderAMessageThatWasUp() {
        say("one before it")
        rule.waitUntil("The message is up", 5_000) { isThere("toast") }
        rule.waitForIdle()
        goOnFromA()
        rule.mainClock.autoAdvance = false
        say("a")
        rule.mainClock.advanceTimeBy(500)
        rows = rows - "a"
        rule.mainClock.autoAdvance = true
        isInSightWithTheReader("b")
    }

    /** Where a message comes, or is. What's half under one can lose the focus as it moves, and TalkBack goes to the page's first thing then. */
    @Test
    fun itsClearOfTheMessageBeforeItHasTheFocus() {
        val foot = node("page").fetchSemanticsNode().size.height
        val row = node("b").fetchSemanticsNode()
        rule.runOnUiThread { val _ = scroll.dispatchRawDelta(row.positionInRoot.y + row.size.height - foot) }
        rule.waitForIdle()
        reader.goTo(node("a"))
        rule.mainClock.autoAdvance = false
        rule.runOnUiThread { focus.leave("a", rows) }
        frames { reader.isOn(node("b")) }
        val end = node("b").fetchSemanticsNode().boundsInRoot.bottom
        val message = with(rule.density) { 72.dp.roundToPx() }
        assertTrue("It ends at $end of $foot", end <= foot - message + 1)
    }

    /** A list draws a row once it's asked to, and then it can be past the page's end. */
    @Test
    fun soIsOneThatIsntDrawnYet() {
        rows = listOf("a")
        rule.waitForIdle()
        val foot = node("page").fetchSemanticsNode().size.height
        val row = node("a").fetchSemanticsNode()
        rule.runOnUiThread { val _ = scroll.dispatchRawDelta(row.positionInRoot.y + row.size.height - foot) }
        rule.waitForIdle()
        reader.goTo(node("a"))
        rule.runOnUiThread { focus.leave("a", listOf("a", "b")) { rows = listOf("a", "b") } }
        waitForTheReaderOn("b")
        rule.waitForIdle()
        val end = node("b").fetchSemanticsNode().boundsInRoot.bottom
        assertTrue("It ends at $end of $foot", end <= foot - with(rule.density) { 72.dp.roundToPx() } + 1)
    }

    /** The row can go while the page still scrolls to the next, and a list doesn't draw what's over its top after that. */
    @Test
    fun itsBroughtBackThoughItWasStillOnItsWay() {
        val foot = node("page").fetchSemanticsNode().size.height
        val row = node("b").fetchSemanticsNode()
        rule.runOnUiThread { val _ = scroll.dispatchRawDelta(row.positionInRoot.y + row.size.height - foot) }
        rule.waitForIdle()
        reader.goTo(node("a"))
        rule.mainClock.autoAdvance = false
        rule.runOnUiThread { focus.leave("a", rows) { if (it !in rows) rows = listOf(it) + rows } }
        say("a")
        rule.mainClock.advanceTimeBy(100)
        assertTrue("It's on its way", reader.isOn(node("a")))
        rows = listOf("c")
        rule.mainClock.autoAdvance = true
        waitForTheReaderOn("b")
    }

    /** By then there's the way it was on and the one it's brought back by, and the next row comes in sight for both. */
    @Test
    fun whatItGoesOnToIsSaidOnce() {
        rule.runOnUiThread { val _ = scroll.dispatchRawDelta(-scroll.value.toFloat()) }
        rows = rows - "b"
        rule.waitForIdle()
        reader.goTo(node("a"))
        rule.mainClock.autoAdvance = false
        rule.runOnUiThread { focus.leave("a", listOf("a", "b", "c")) { if ("a" !in rows) rows = listOf(it) + rows } }
        say("a")
        rule.mainClock.advanceTimeBy(100)
        val times =
            reader.countsWhereItComes {
                rows = listOf("c")
                rule.mainClock.autoAdvance = true
                waitForTheReaderOn("b")
            }
        assertEquals(1, times)
    }

    /** What opens over the page has the focus then, and there's none on the page, as when that has lost it. */
    @Test
    fun nobodyIsTakenFromWhatHasOpenedSince() {
        goOnFromA()
        rule.mainClock.autoAdvance = false
        say("a")
        frames { isThere("toast") }
        menu = true
        frames { isThere("menu") && node("menu").isDisplayed() && !window.isWindowFocused }
        reader.goTo(node("menu"))
        rows = rows - "a"
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
        assertTrue("It's on the menu still", reader.isOn(node("menu")))
        val before = with(rule.density) { 900.dp.roundToPx() }
        assertEquals("The page is where it was", before, scroll.value)
    }

    /** Two fingers swipe a row away with the focus on another. */
    @Test
    fun thePageStaysWhereItIsForWhoeverIsElsewhere() {
        val brought = mutableListOf<String>()
        reader.goTo(node("c"))
        rule.runOnUiThread { focus.leave("a", rows) { brought += it } }
        assertEquals(emptyList<String>(), brought)
        reader.goTo(node("a"))
        rule.runOnUiThread { focus.leave("a", rows) { brought += it } }
        assertEquals(listOf("b"), brought)
    }
}
