package dev.svindland.stadig.lift

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.text.BasicText
import androidx.compose.material3.DropdownMenu
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.isDisplayed
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.RootPage
import dev.svindland.stadig.design.RowsFocus
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.design.UndoMessage
import dev.svindland.stadig.design.followedBy
import dev.svindland.stadig.design.inTheRowsPlace
import dev.svindland.stadig.design.rememberRowsFocus
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test

/** Where a reader's focus goes as a row is deleted, on a page of three. Each page that has such rows tests that it takes this on. */
class RowsFocusTest {
    @get:Rule
    val reader = ReaderRule()

    @get:Rule
    val rule = createComposeRule()

    private var rows by mutableStateOf(listOf("a", "b", "c"))
    private var menu by mutableStateOf(false)

    /** The row a message that's up is about. */
    private var said by mutableStateOf<String?>(null)
    private lateinit var focus: RowsFocus

    @Before
    fun aPageOfThree() {
        reader.turn(on = true)
        rule.setContent {
            StadigTheme(accent = Ink.lift) {
                val message =
                    said?.let {
                        UndoMessage(it, "Deleted", "Undo", "Dismiss", onUndo = {}, onGone = { said = null }, row = it)
                    }
                RootPage(problem = null, message) {
                    focus = rememberRowsFocus()
                    Column {
                        rows.forEach { id ->
                            key(id) { BasicText(id, Modifier.followedBy(focus, id).testTag(id).heightIn(min = 48.dp)) }
                        }
                        if (rows.isEmpty()) BasicText("None", Modifier.inTheRowsPlace(focus).testTag("none"))
                        DropdownMenu(
                            expanded = menu,
                            onDismissRequest = {},
                        ) { BasicText("Delete", Modifier.testTag("menu")) }
                    }
                }
            }
        }
    }

    private fun node(tag: String) = rule.onNodeWithTag(tag)

    private fun isThere(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    private fun delete(id: String) =
        rule.runOnUiThread {
            focus.leave(id, rows)
            rows = rows - id
        }

    private fun openTheMenu() {
        menu = true
        rule.waitUntil("The menu is up", 5_000) { rule.onNodeWithTag("menu").isDisplayed() }
    }

    /** Dismisses a message about [id] by its button, which has the focus. */
    private fun dismiss(id: String) {
        said = id
        rule.waitUntil("The message is up", 5_000) { isThere("toast.dismiss") }
        reader.goTo(node("toast.dismiss"))
        rule.letADoubleTapPass()
        node("toast.dismiss").performClick()
        rule.waitUntil("The message has gone", 5_000) { !isThere("toast.dismiss") }
        rule.waitForIdle()
    }

    /** Two fingers swipe a row away with the focus on another. */
    @Test
    fun itStaysOnAnotherRow() {
        reader.goTo(node("c"))
        delete("a")
        rule.waitForIdle()
        assertTrue(reader.isOn(node("c")))
    }

    /** The row that's next has it already, and a swipe on comes before anything else. */
    @Test
    fun aSwipeOnIsNotTakenBack() {
        reader.goTo(node("b"))
        rule.mainClock.autoAdvance = false
        delete("a")
        rule.mainClock.advanceTimeBy(100)
        reader.goTo(node("c"))
        rule.mainClock.advanceTimeBy(300)
        assertTrue(reader.isOn(node("c")))
    }

    /** What's given it with a menu in front loses it as that closes, when TalkBack looks for a place of its own. */
    @Test
    fun itWaitsForTheMenuToClose() {
        reader.goTo(node("a"))
        openTheMenu()
        delete("a")
        rule.waitForIdle()
        assertFalse("The menu is still up", reader.isAskedFor(node("b")))
        menu = false
        rule.waitUntil("It's on the next", 5_000) { reader.isOn(node("b")) }
    }

    /** With another app beside this one the page can be behind for long, and a touch there reads what's on it all the same. */
    @Test
    fun whoHasGoneOnMeanwhileStaysThere() {
        reader.goTo(node("a"))
        openTheMenu()
        delete("a")
        reader.goTo(node("c"))
        menu = false
        rule.waitUntil("The menu has gone", 5_000) { !isThere("menu") }
        rule.waitForIdle()
        assertTrue(reader.isAskedFor(node("c")))
    }

    /** The only row, from its menu, and refused while that's still closing. */
    @Test
    fun itWaitsForTheMenuToGoBackToo() {
        rows = listOf("a")
        reader.goTo(node("a"))
        openTheMenu()
        delete("a")
        rule.waitUntil("Something else is there instead", 5_000) { isThere("none") }
        rows = listOf("a")
        rule.waitUntil("The row is back", 5_000) { isThere("a") }
        rule.waitForIdle()
        assertFalse("The menu is still up", reader.isAskedFor(node("a")))
        menu = false
        rule.waitUntil("It's on the row", 5_000) { reader.isOn(node("a")) }
    }

    /** The place is the last deleted row's. One that went by a sheet, with no word of it here, has none. */
    @Test
    fun anotherRowsMessageDoesntUseItsPlace() {
        reader.goTo(node("a"))
        delete("a")
        dismiss("a")
        rule.waitUntil("It's on the row after it", 5_000) { reader.isOn(node("b")) }
        rows = listOf("b")
        dismiss("c")
        assertFalse("That was another's", reader.isAskedFor(node("b")))
    }

    /** One that couldn't be deleted after all: what stood in its place goes again, and the focus was on that. */
    @Test
    fun itGoesBackWithTheOnlyRow() {
        rows = listOf("a")
        reader.goTo(node("a"))
        delete("a")
        rule.waitUntil("It's on what's there instead", 5_000) { reader.isOn(node("none")) }
        rows = listOf("a")
        rule.waitUntil("It's on the row", 5_000) { reader.isOn(node("a")) }
    }
}
