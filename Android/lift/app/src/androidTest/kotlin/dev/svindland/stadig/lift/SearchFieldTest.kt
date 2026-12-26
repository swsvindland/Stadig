package dev.svindland.stadig.lift

import android.text.InputType
import android.view.inputmethod.EditorInfo
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.ExperimentalComposeUiApi
import androidx.compose.ui.platform.InterceptPlatformTextInput
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.platform.SoftwareKeyboardController
import androidx.compose.ui.test.assertHeightIsAtLeast
import androidx.compose.ui.test.assertWidthIsAtLeast
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performImeAction
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.lift.sheets.SearchField
import kotlinx.coroutines.awaitCancellation
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test

/** A search in a sheet: what's typed finds as it's typed, so all the keyboard's Search has left to do is to get out of the way. */
class SearchFieldTest {
    @get:Rule
    val rule = createComposeRule()

    private var query by mutableStateOf("")
    private var hidden = 0
    private var asked = EditorInfo()

    @OptIn(ExperimentalComposeUiApi::class)
    private fun host() {
        val keyboard =
            object : SoftwareKeyboardController {
                override fun show() = Unit

                override fun hide() {
                    hidden++
                }
            }
        rule.setContent {
            StadigTheme(accent = Ink.lift) {
                CompositionLocalProvider(LocalSoftwareKeyboardController provides keyboard) {
                    InterceptPlatformTextInput({ request, _ ->
                        request.createInputConnection(asked)
                        awaitCancellation()
                    }) {
                        SearchField(query, "Search exercises", "search") { query = it }
                    }
                }
            }
        }
    }

    private fun clears() = rule.onAllNodesWithTag("search.clear").fetchSemanticsNodes().size

    @Test
    fun searchPutsTheKeyboardAway() {
        host()
        rule.onNodeWithTag("search").performTextInput("row")
        rule.runOnIdle { hidden = 0 }
        rule.onNodeWithTag("search").performImeAction()
        rule.runOnIdle { assertEquals(1, hidden) }
        assertEquals("row", query)
    }

    @Test
    fun whatIsTypedCanBeCleared() {
        host()
        assertEquals("Nothing to clear", 0, clears())
        rule.onNodeWithTag("search").performTextInput("row")
        rule.onNodeWithTag("search.clear").assertHeightIsAtLeast(48.dp).assertWidthIsAtLeast(48.dp)
        assertEquals("Clear", rule.rowWords("search.clear").words.single())
        rule.onNodeWithTag("search.clear").performClick()
        rule.waitForIdle()
        assertEquals("", query)
        assertEquals(0, clears())
    }

    /** "Skull crusher" and the like aren't in the keyboard's words. */
    @Test
    fun aNameIsntCorrected() {
        host()
        rule.onNodeWithTag("search").performClick()
        rule.waitForIdle()
        assertEquals(EditorInfo.IME_ACTION_SEARCH, asked.imeOptions and EditorInfo.IME_MASK_ACTION)
        assertTrue("It's a field of words", asked.inputType and InputType.TYPE_CLASS_TEXT != 0)
        assertEquals("Corrected", 0, asked.inputType and InputType.TYPE_TEXT_FLAG_AUTO_CORRECT)
    }
}
