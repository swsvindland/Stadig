package dev.svindland.stadig.macro

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalInputModeManager
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.macro.composer.ComposerFocus
import dev.svindland.stadig.macro.composer.WordsField
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Rule
import org.junit.Test

/** The composer's field and the logger's by itself, in a room that a test sets the height of. */
class WordsFieldTest {
    @get:Rule
    val rule = createComposeRule()

    /**
     * Between the logger's handle and the keyboard, in a part of a small phone under a high bar, there's less than the field wants: what's round
     * the words gives way, and not the words.
     */
    @Test
    fun itsWordsAreWholeInALowRoom() {
        var room by mutableStateOf(80.dp)
        rule.setContent {
            MacroTheme {
                val input = LocalInputModeManager.current
                Box(Modifier.size(300.dp, room)) {
                    WordsField(
                        rememberTextFieldState("Yogurt"),
                        "Search foods",
                        "words",
                        remember(input) { ComposerFocus(input) },
                        onReturn = {},
                        onEmpty = {},
                    ) {}
                }
            }
        }
        for ((there, high) in listOf(80.dp to 54.dp, 48.dp to 48.dp, 37.dp to 37.dp, 32.dp to 32.dp, 24.dp to 24.dp)) {
            room = there
            rule.waitForIdle()
            val field = rule.onNodeWithTag("words").fetchSemanticsNode()
            assertEquals("With $there", high.value, with(rule.density) { field.size.height.toDp() }.value, 0.5f)
            val words = mutableListOf<TextLayoutResult>()
            rule.onNodeWithTag("words").performSemanticsAction(SemanticsActions.GetTextLayoutResult) {
                val _ = it(words)
            }
            assertFalse("Cut with $there", words.single().didOverflowHeight)
        }
    }
}
