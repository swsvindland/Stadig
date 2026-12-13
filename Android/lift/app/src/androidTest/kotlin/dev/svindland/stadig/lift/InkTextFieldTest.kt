package dev.svindland.stadig.lift

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertTextContains
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.text.input.KeyboardType
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkTextField
import dev.svindland.stadig.design.StadigTheme
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test

/** What a screen reader gets from a field: its label with its value, and its error only while it is refused. */
class InkTextFieldTest {
    @get:Rule
    val rule = createComposeRule()

    private var invalid by mutableStateOf(true)

    @Test
    fun theLabelTheValueAndTheErrorAreOneNode() {
        rule.setContent {
            StadigTheme(accent = Ink.lift) {
                InkTextField(
                    value = "80kg",
                    onValueChange = {},
                    label = "Body weight",
                    invalid = invalid,
                    keyboard = KeyboardType.Decimal,
                    testTag = "field",
                    suffix = "kg",
                    message = "Enter a number, such as 80.5.",
                )
            }
        }
        val field = rule.onNodeWithTag("field")
        // The label is reachable from the field, and the editable text is the value, not replaced by the label.
        field.assertTextContains("Body weight")
        field.assert(
            SemanticsMatcher("editable text is the value") {
                it.config.getOrNull(SemanticsProperties.EditableText)?.text == "80kg"
            },
        )
        assertEquals(
            "Enter a number, such as 80.5.",
            field
                .fetchSemanticsNode()
                .config
                .getOrNull(SemanticsProperties.Error),
        )
        field.assert(
            SemanticsMatcher("no content description over the text") {
                it.config.getOrNull(SemanticsProperties.ContentDescription) ==
                    null
            },
        )

        invalid = false
        rule.waitForIdle()
        field.assert(SemanticsMatcher.keyNotDefined(SemanticsProperties.Error))
    }
}
