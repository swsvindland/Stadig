package dev.svindland.stadig.macro

import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.design.RootPage
import dev.svindland.stadig.design.RowsFocus
import dev.svindland.stadig.design.UndoMessage
import dev.svindland.stadig.design.followedBy
import dev.svindland.stadig.design.rememberRowsFocus
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test

/** The row a reader's focus has gone on to, on a page that's scrolled, as the message comes up and the deleted one goes. */
class RowsInSightTest {
    @get:Rule(order = 0)
    val reader = ReaderRule()

    @get:Rule(order = 1)
    val rule = createComposeRule()

    private var rows by mutableStateOf(listOf("a", "b"))
    private var said by mutableStateOf<UndoMessage?>(null)
    private lateinit var focus: RowsFocus

    private fun node(tag: String) = rule.onNodeWithTag(tag)

    /** The page goes up by the height of the one that goes, and the next was in sight over the message until then. */
    @Test
    fun itsBroughtBackOnceTheDeletedOneHasGone() {
        reader.turn(on = true)
        val scroll = ScrollState(with(rule.density) { 400.dp.roundToPx() })
        rule.setContent {
            MacroTheme {
                RootPage(problem = null, said) {
                    focus = rememberRowsFocus()
                    Column(Modifier.fillMaxSize().verticalScroll(scroll)) {
                        for (id in rows) {
                            key(id) {
                                val height = if (id == "a") 500.dp else 60.dp
                                BasicText(id, Modifier.followedBy(focus, id).testTag(id).height(height))
                            }
                        }
                        Spacer(Modifier.height(2000.dp))
                    }
                }
            }
        }
        reader.goTo(node("a"))
        rule.runOnUiThread { focus.leave("a", rows) }
        rule.waitUntil("It's on the next", 5_000) { reader.isOn(node("b")) }

        rule.mainClock.autoAdvance = false
        said = UndoMessage("a", "Deleted", "Undo", "Dismiss", onUndo = {}, onGone = {}, row = "a")
        rule.waitUntil("The message is up", 5_000) {
            rule.mainClock.advanceTimeByFrame()
            rule.onAllNodesWithTag("toast.undo").fetchSemanticsNodes().isNotEmpty()
        }
        rule.mainClock.advanceTimeBy(200)
        rows = listOf("b")
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()

        val row = node("b").fetchSemanticsNode()
        val message = node("toast").fetchSemanticsNode().positionInRoot
        val seen = row.boundsInRoot
        assertTrue(
            "It's at $seen, and the message at $message",
            seen.height >= row.size.height - 1 && seen.bottom <= message.y,
        )
        rule.waitUntil("It's on it still", 5_000) { reader.isOn(node("b")) }
    }
}
