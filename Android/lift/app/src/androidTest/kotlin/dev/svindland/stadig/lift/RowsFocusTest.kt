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
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.RowsFocus
import dev.svindland.stadig.design.StadigTheme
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
    private lateinit var focus: RowsFocus

    @Before
    fun aPageOfThree() {
        reader.turn(on = true)
        rule.setContent {
            StadigTheme(accent = Ink.lift) {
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

    private fun node(tag: String) = rule.onNodeWithTag(tag)

    private fun delete(id: String) =
        rule.runOnUiThread {
            focus.leave(id, rows)
            rows = rows - id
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
        menu = true
        rule.waitUntil("The menu is up", 5_000) { rule.onNodeWithTag("menu").isDisplayed() }
        delete("a")
        rule.waitForIdle()
        assertFalse("The menu is still up", reader.isAskedFor(node("b")))
        menu = false
        rule.waitUntil("It's on the next", 5_000) { reader.isOn(node("b")) }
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
