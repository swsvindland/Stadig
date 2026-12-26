package dev.svindland.stadig.lift

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.input.InputMode
import androidx.compose.ui.input.InputModeManager
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.platform.LocalInputModeManager
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.assertHasClickAction
import androidx.compose.ui.test.click
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performKeyInput
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.pressKey
import dev.svindland.stadig.design.StackPage
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test

/** A page over another, and what's pressed once it has been closed and only fades. */
class StackPageTest {
    @get:Rule
    val rule = createComposeRule()

    private var onTop by mutableStateOf(true)
    private val focus = FocusRequester()
    private lateinit var modes: InputModeManager
    private val pressed = mutableListOf<String>()

    private fun pages() =
        rule.setContent {
            modes = LocalInputModeManager.current
            Box(Modifier.fillMaxSize().testTag("host")) {
                Page("under")
                StackPage({ onTop }) { Page("over", Modifier.focusRequester(focus)) }
            }
        }

    @Composable
    private fun Page(
        name: String,
        modifier: Modifier = Modifier,
    ) = Box(modifier.fillMaxSize().testTag(name).clickable { pressed += name })

    private fun close() {
        onTop = false
        rule.waitForIdle()
    }

    private fun tap() = rule.onNodeWithTag("host").performTouchInput { click() }

    @Test
    fun aClosedPageTakesNoTapAndLetsNoneThrough() {
        pages()
        tap()
        assertEquals(listOf("over"), pressed)
        close()
        tap()
        assertEquals(listOf("over"), pressed)
    }

    /** The finger came down on a page that was there, and it's let go of on one that isn't. */
    @Test
    fun aFingerThatWasDownPressesNothing() {
        pages()
        rule.onNodeWithTag("host").performTouchInput { down(center) }
        close()
        rule.onNodeWithTag("host").performTouchInput { up() }
        rule.waitForIdle()
        assertEquals(emptyList<String>(), pressed)
    }

    /** What was pressed keeps the focus until the page has gone. A row takes none while the phone is being touched. */
    @Test
    fun norDoesItTakeEnterOrSpace() {
        pages()
        rule.runOnUiThread { modes.requestInputMode(InputMode.Keyboard) }
        rule.runOnIdle { focus.requestFocus() }
        rule.onNodeWithTag("over").performKeyInput { pressKey(Key.Enter) }
        assertEquals(listOf("over"), pressed)
        val root = rule.onRoot()
        close()
        for (key in listOf(Key.Enter, Key.Spacebar, Key.DirectionCenter)) root.performKeyInput { pressKey(key) }
        assertEquals(listOf("over"), pressed)
    }

    @Test
    fun aReaderFindsNothingOnIt() {
        pages()
        rule.onNodeWithTag("over").assertHasClickAction()
        close()
        rule.onNodeWithTag("over").assertDoesNotExist()
        rule.onNodeWithTag("under").assertHasClickAction()
        rule.runOnIdle { onTop = true }
        rule.onNodeWithTag("over").assertHasClickAction()
    }
}
