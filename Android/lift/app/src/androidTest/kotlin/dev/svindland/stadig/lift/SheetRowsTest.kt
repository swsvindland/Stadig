package dev.svindland.stadig.lift

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.input.InputMode
import androidx.compose.ui.input.InputModeManager
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.platform.LocalInputModeManager
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.hasParent
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performKeyInput
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTextClearance
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.pressKey
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.design.Covers
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.InkStepperRow
import dev.svindland.stadig.design.LocalCovers
import dev.svindland.stadig.design.MenuRow
import dev.svindland.stadig.design.NoteField
import dev.svindland.stadig.design.SheetCard
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.design.SwitchRow
import dev.svindland.stadig.design.ValueRow
import dev.svindland.stadig.design.ignoringSecondTap
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import dev.svindland.stadig.design.R as DesignR

/** The rows the sheets are made of, in a card of their own. */
class SheetRowsTest {
    @get:Rule
    val keyboard = KeyboardRule()

    @get:Rule
    val rule = createComposeRule()

    private fun bounds(tag: String): Rect = rule.onNodeWithTag(tag).fetchSemanticsNode().boundsInRoot

    /** No part of a card of rows is there to miss: the first and the last take what's over and under them, and each what's beside it. */
    @Test
    fun aCardOfRowsIsAllToBeTapped() {
        rule.setContent {
            StadigTheme(accent = Ink.lift) {
                Box(Modifier.width(300.dp).testTag("card")) {
                    SheetCard(ofRows = true) {
                        ValueRow("From", "Dec 31", "value") {}
                        SwitchRow("It hurt", on = false, tag = "switch") {}
                    }
                }
            }
        }
        val card = bounds("card")
        val (value, switch) = listOf("value", "switch").map(::bounds)
        assertEquals(card, Rect(value.left, value.top, value.right, switch.bottom))
        assertEquals("One ends where the next begins", value.bottom, switch.top)
        assertEquals(card.left to card.right, switch.left to switch.right)
    }

    /** By what Android is given: TalkBack says what's typed and then the name. */
    @Test
    fun aNoteKeepsItsNameOnceSomethingIsTyped() {
        rule.setContent {
            var note by remember { mutableStateOf("") }
            StadigTheme(accent = Ink.lift) { NoteField(note, "Anything to remember", "note") { note = it } }
        }
        assertEquals(listOf("Anything to remember"), rule.rowWords("note").words)
        assertEquals(listOf("Anything to remember") to "", rule.fieldGiven())
        rule.onNodeWithTag("note").performTextInput("Left knee")
        assertEquals(listOf("Anything to remember") to "Left knee", rule.fieldGiven())
    }

    @Test
    fun aSteppersNumberKeepsItsNameAsItsTyped() {
        rule.setContent {
            StadigTheme(accent = Ink.lift) {
                InkStepperRow("12", "Time", onMinus = {}, onPlus = {}, onEntry = {}, tag = "time")
            }
        }
        rule.onNodeWithTag("time.entry").performClick()
        assertEquals(listOf("Time") to "12", rule.fieldGiven())
        rule.onNodeWithTag("time.entry").performTextClearance()
        assertEquals(listOf("Time") to "", rule.fieldGiven())
    }

    /** The mark is drawn before the words, and only the words are said. */
    @Test
    fun aButtonsMarkIsSilent() {
        rule.setContent {
            StadigTheme(accent = Ink.lift) {
                Column(Modifier.width(300.dp)) {
                    InkButton("Go", enabled = true, testTag = "plain", onClick = {})
                    InkButton("Go", enabled = true, testTag = "marked", onClick = {}, icon = DesignR.drawable.ic_pencil)
                }
            }
        }
        assertEquals(rule.rowWords("plain"), rule.rowWords("marked"))
        assertEquals(listOf("Go"), rule.rowWords("marked").words)

        fun words(tag: String) =
            rule
                .onNode(
                    hasText("Go") and hasParent(hasTestTag(tag)),
                    useUnmergedTree = true,
                ).fetchSemanticsNode()
                .boundsInRoot
        assertTrue("The mark is before them", words("marked").left > words("plain").left)
        assertEquals("The button is as tall", bounds("plain").height, bounds("marked").height)
    }

    /** A menu is a window of its own: the page isn't told of the Enter that picks in it, and the next lands on the row that opened it. */
    @Test
    fun aSecondEnterAfterAPickLeavesTheMenuClosed() {
        val covers = Covers()
        var picked by mutableStateOf("One")
        lateinit var modes: InputModeManager
        rule.setContent {
            modes = LocalInputModeManager.current
            StadigTheme(accent = Ink.lift) {
                Box(Modifier.ignoringSecondTap(covers.gone, fromTheFirst = false)) {
                    CompositionLocalProvider(LocalCovers provides covers) {
                        MenuRow(
                            "Kind",
                            options = listOf("One", "Two").map { it to it },
                            selected = picked,
                            tag = "kind",
                            optionTag = { "kind.$it" },
                            onPick = { picked = it },
                        )
                    }
                }
            }
        }

        fun enter(tag: String) = rule.onNodeWithTag(tag).performKeyInput { pressKey(Key.Enter) }

        fun isOpen() = rule.onAllNodesWithTag("kind.Two").fetchSemanticsNodes().isNotEmpty()
        rule.runOnUiThread { modes.requestInputMode(InputMode.Keyboard) }
        rule.onNodeWithTag("kind").performSemanticsAction(SemanticsActions.RequestFocus)
        enter("kind")
        rule.waitForIdle()
        rule.onNodeWithTag("kind.Two").performSemanticsAction(SemanticsActions.RequestFocus)
        rule.letADoubleTapPass()
        rule.mainClock.autoAdvance = false
        // A menu picks as the key is let go of.
        rule.onNodeWithTag("kind.Two").performKeyInput {
            keyDown(Key.Enter)
            advanceEventTime(200)
            keyUp(Key.Enter)
        }
        var frames = 0
        while (isOpen() && frames++ < 12) rule.mainClock.advanceTimeByFrame()
        assertFalse("The menu has gone, within a double tap's time", isOpen())
        enter("kind")
        repeat(5) { rule.mainClock.advanceTimeByFrame() }
        assertEquals("Two", picked)
        assertFalse("It's open again", isOpen())
        rule.letADoubleTapPass()
        enter("kind")
        repeat(5) { rule.mainClock.advanceTimeByFrame() }
        assertTrue("One in good time opens it", isOpen())
    }
}
