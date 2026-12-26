package dev.svindland.stadig.lift

import android.content.res.Configuration
import android.view.View
import android.view.WindowInsets
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.focus.FocusManager
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextReplacement
import androidx.compose.ui.text.input.KeyboardType
import androidx.test.espresso.Espresso
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.lift.onboarding.MeasureField
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Rule
import org.junit.Test

/** A number that Swift reads, by itself: whose number the field shows, the person's or Swift's. */
class MeasureFieldTest {
    @get:Rule
    val rule = createComposeRule()

    private var value by mutableStateOf("180")
    private var unit by mutableStateOf("cm")
    private var waiting by mutableStateOf(false)
    private var refused by mutableStateOf<String?>(null)
    private var answer by mutableStateOf(Any())

    /** Swift has refused what's typed before the next frame. */
    private var atOnce = false
    private lateinit var focus: FocusManager
    private lateinit var view: View

    private fun show() =
        rule.setContent {
            focus = LocalFocusManager.current
            view = LocalView.current
            StadigTheme(accent = Ink.lift) {
                MeasureField(
                    value,
                    refused = refused,
                    answer = answer,
                    label = "Height",
                    testTag = TAG,
                    keyboard = KeyboardType.Decimal,
                    suffix = unit,
                    message = REASON,
                    waiting = waiting,
                    onType = {
                        if (atOnce) {
                            refused = it
                            answer = Any()
                        } else {
                            waiting = true
                        }
                    },
                )
            }
        }

    private val says get() =
        rule
            .onNodeWithTag(TAG)
            .fetchSemanticsNode()
            .config[SemanticsProperties.EditableText]
            .text

    /** The unit was picked in another app, say. What was typed is a number in the one there was. */
    @Test
    fun aNumberGoesWithItsUnit() {
        show()
        rule.onNodeWithTag(TAG).performTextReplacement("175")
        assertEquals("175", says)
        rule.runOnIdle {
            value = "70.9"
            unit = "in"
            waiting = false
        }
        assertEquals("70.9", says)
        rule.onNodeWithTag(TAG).assertIsFocused()
    }

    @Test
    fun whatWasTypedIsThereWhenTheFieldIsTappedBeforeItsAnswer() {
        show()
        rule.onNodeWithTag(TAG).performTextReplacement("175")
        rule.runOnIdle { focus.clearFocus() }
        assertEquals("175", says)
        rule.onNodeWithTag(TAG).performClick()
        assertEquals("175", says)
    }

    private fun type(text: String) {
        rule.onNodeWithTag(TAG).performTextReplacement(text)
        rule.runOnIdle {
            refused = text
            answer = Any()
            waiting = false
        }
        rule.waitForIdle()
    }

    private val said get() =
        rule
            .onAllNodesWithTag("$TAG.announcement")
            .fetchSemanticsNodes()
            .map { it.config[SemanticsProperties.ContentDescription].single() }

    private val keyboardShows get() = view.rootWindowInsets?.isVisible(WindowInsets.Type.ime()) == true

    /**
     * A screen reader goes on to the next thing and leaves the field its focus, so it's the keyboard put away that says the typing is over.
     * However long a key takes, nobody is told in the middle of a number.
     */
    @Test
    fun aRefusalIsSaidOnceTheTypingIsOver() {
        show()
        type("1")
        assumeTrue(
            "The phone has keys, and shows none",
            view.resources.configuration.keyboard == Configuration.KEYBOARD_NOKEYS,
        )
        rule.waitUntil("The keyboard comes", 10_000) { keyboardShows }
        rule.mainClock.advanceTimeBy(60_000)
        type("18")
        rule.mainClock.advanceTimeBy(60_000)
        assertEquals(emptyList<String>(), said)
        Espresso.closeSoftKeyboard()
        rule.waitUntil("It's said as the keyboard goes", 10_000) { said.isNotEmpty() }
        assertEquals(REASON, said.single().trimEnd('\u200B'))
        val first = said
        rule.runOnIdle { focus.clearFocus() }
        rule.waitForIdle()
        assertEquals("Said once", first, said)
    }

    @Test
    fun aRefusalIsSaidAsTheFieldIsLeft() {
        show()
        type("18")
        assertEquals(emptyList<String>(), said)
        rule.runOnIdle { focus.clearFocus() }
        rule.waitForIdle()
        val first = said
        assertEquals(REASON, first.single().trimEnd('\u200B'))
        type("19")
        rule.runOnIdle { focus.clearFocus() }
        rule.waitForIdle()
        assertTrue("Typed again, and left again", said != first)
    }

    /** Left where a reader finds it, it would be read out beside a number that's taken. */
    @Test
    fun putRightThereIsNothingToSay() {
        show()
        type("18")
        rule.runOnIdle { focus.clearFocus() }
        rule.waitForIdle()
        assertEquals(1, said.size)
        rule.onNodeWithTag(TAG).performTextReplacement("180")
        rule.runOnIdle {
            value = "180"
            refused = null
            answer = Any()
            waiting = false
        }
        rule.waitForIdle()
        assertEquals(emptyList<String>(), said)
    }

    /** However quickly Swift answers: 18, and then 1 and 8 again. */
    @Test
    fun theSameNumberTypedAgainIsSaidAgain() {
        atOnce = true
        show()
        val heard = mutableListOf<String>()
        repeat(2) {
            for (text in listOf("1", "18")) rule.onNodeWithTag(TAG).performTextReplacement(text)
            rule.runOnIdle { focus.clearFocus() }
            rule.waitForIdle()
            heard += said.single()
        }
        assertEquals("A reader hears of a change only", 2, heard.toSet().size)
    }

    /** 180 in inches, and then centimetres are picked: it's refused until Swift has read it in those. */
    @Test
    fun whatIsBeingAnsweredIsNotSaidToBeRefused() {
        show()
        type("180")
        rule.runOnIdle {
            focus.clearFocus()
            waiting = true
        }
        rule.waitForIdle()
        assertEquals(emptyList<String>(), said)
        rule.runOnIdle {
            refused = null
            answer = Any()
            waiting = false
        }
        rule.waitForIdle()
        assertEquals(emptyList<String>(), said)
    }

    /** Something else picked on the page, with the refused number standing: it's been said. */
    @Test
    fun anotherAnswerDoesNotSayItAgain() {
        show()
        type("18")
        rule.runOnIdle { focus.clearFocus() }
        rule.waitForIdle()
        val first = said.single()
        for (now in listOf(true, false)) {
            rule.runOnIdle { waiting = now }
            rule.waitForIdle()
        }
        assertEquals(first, said.single())
    }

    /** Opened with it, the page has the reason to read, and nobody has just typed it. */
    @Test
    fun whatWasRefusedBeforeIsNotSaidAgain() {
        refused = "18"
        show()
        rule.waitForIdle()
        assertEquals(emptyList<String>(), said)
    }

    private companion object {
        const val REASON = "Enter a height from 50 to 300 cm."
        const val TAG = "height"
    }
}
