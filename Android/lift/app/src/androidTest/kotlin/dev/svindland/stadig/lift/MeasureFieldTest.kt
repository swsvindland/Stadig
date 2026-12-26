package dev.svindland.stadig.lift

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.focus.FocusManager
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextReplacement
import androidx.compose.ui.text.input.KeyboardType
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.lift.onboarding.MeasureField
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test

/** A number that Swift reads, by itself: whose number the field shows, the person's or Swift's. */
class MeasureFieldTest {
    @get:Rule
    val rule = createComposeRule()

    private var value by mutableStateOf("180")
    private var unit by mutableStateOf("cm")
    private var waiting by mutableStateOf(false)
    private lateinit var focus: FocusManager

    private fun show() =
        rule.setContent {
            focus = LocalFocusManager.current
            StadigTheme(accent = Ink.lift) {
                MeasureField(
                    value,
                    refused = null,
                    answer = Unit,
                    label = "Height",
                    testTag = TAG,
                    keyboard = KeyboardType.Decimal,
                    suffix = unit,
                    message = "",
                    waiting = waiting,
                    onType = { waiting = true },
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

    private companion object {
        const val TAG = "height"
    }
}
