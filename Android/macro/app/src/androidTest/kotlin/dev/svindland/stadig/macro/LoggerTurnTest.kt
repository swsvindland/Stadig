package dev.svindland.stadig.macro

import android.content.Intent
import android.os.ParcelFileDescriptor
import androidx.compose.ui.platform.ViewRootForTest
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performImeAction
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.text.TextRange
import androidx.core.view.WindowInsetsCompat
import androidx.test.core.app.ActivityScenario
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotSame
import org.junit.Rule
import org.junit.Test
import kotlin.math.roundToInt

/** The logger in the app's own activity, which takes a turn of the phone itself. */
class LoggerTurnTest {
    @get:Rule(order = 0)
    val phone = PhoneRule()

    @get:Rule(order = 1)
    val rule = createEmptyComposeRule()

    /** Made again, as for another language or for the night: the word and the caret are as they were. The keyboard may be a tap away. */
    @OptIn(ExperimentalTestApi::class)
    @Test
    fun aWordHalfTypedIsThereInAnActivityMadeAgain() =
        withTheLogger { scenario ->
            rule.onNodeWithTag("logger.search").performTextInput("chicken br")
            rule.onNodeWithTag("logger.search").performTextInputSelection(TextRange(CARET))
            rule.waitForIdle()
            var before: MainActivity? = null
            scenario.onActivity { before = it }
            scenario.recreate()
            scenario.onActivity { assertNotSame(before, it) }
            waitUntil { fields().isNotEmpty() }
            assertItIsAsItWas()
            rule.letADoubleTapPass()
            rule.onNodeWithTag("logger.search").performClick()
            waitUntil { isKeyboardUp() }
        }

    /** Turned on its side and back with a word half typed: the word, the caret within it and the keyboard are as they were. */
    @OptIn(ExperimentalTestApi::class)
    @Test
    fun aWordHalfTypedIsThereAfterATurn() =
        withTheLogger {
            rule.onNodeWithTag("logger.search").performTextInput("chicken br")
            rule.onNodeWithTag("logger.search").performTextInputSelection(TextRange(CARET))
            for (turn in listOf({}, { phone.turn(across = 640, down = 320) }, { phone.turnBack() })) {
                turn()
                waitUntil { fields().isNotEmpty() && isKeyboardUp() }
                assertItIsAsItWas()
            }
        }

    /**
     * On its side the last food's Undo waits while the next is typed. Upright it's there on a phone of 360 by 780 dp, which has room for both
     * with the keyboard all the way up. 360 by 750 hasn't, nor 320 by 640, where it goes on waiting
     * ([LoggerTest.onASmallPhoneTheUndoWaitsForRoom]). While the keyboard is on its way there's room on any.
     */
    @Test
    fun theUndoThatWaitsIsThereUpright() =
        withTheLogger {
            phone.turn(across = 640, down = 320)
            waitUntil { fields().isNotEmpty() && isKeyboardUp() }
            rule.onNodeWithTag("logger.search").performTextInput("banana")
            rule.onNodeWithTag("logger.search").performImeAction()
            waitUntil { there("toast.undo") && fields().single().config[SemanticsProperties.EditableText].text == "" }
            rule.onNodeWithTag("logger.search").performTextInput("egg")
            waitUntil { !there("toast") }
            phone.turnUpright(across = 360, down = 780)
            waitUntil { isKeyboardUp() && theSheetEndsAtTheKeyboard() }
            waitUntil { there("toast.undo") }
            rule.onNodeWithTag("toast.undo").assertIsDisplayed()
            assertEquals("egg", fields().single().config[SemanticsProperties.EditableText].text)
        }

    private fun withTheLogger(test: (ActivityScenario<MainActivity>) -> Unit) {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val args = arrayOf("-inMemoryStore", "-seedSampleData", "-skipOnboarding", "-log", "search")
        val intent = Intent(context, MainActivity::class.java).putExtra("args", args)
        ActivityScenario.launch<MainActivity>(intent).use {
            waitUntil { fields().isNotEmpty() && isKeyboardUp() }
            test(it)
        }
    }

    private fun there(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    private fun assertItIsAsItWas() {
        rule.waitForIdle()
        rule.onNodeWithTag("logger.search").assertIsFocused()
        val field = fields().single().config
        assertEquals("chicken br", field[SemanticsProperties.EditableText].text)
        assertEquals(TextRange(CARET), field[SemanticsProperties.TextSelectionRange])
    }

    private fun theSheetEndsAtTheKeyboard(): Boolean {
        val sheet = rule.onAllNodesWithTag("logger").fetchSemanticsNodes().singleOrNull() ?: return false
        val window = (sheet.root as ViewRootForTest).view.rootView
        var keyboard = 0
        rule.runOnUiThread {
            keyboard =
                WindowInsetsCompat
                    .toWindowInsetsCompat(window.rootWindowInsets)
                    .getInsets(WindowInsetsCompat.Type.ime())
                    .bottom
        }
        return keyboard > 0 && sheet.boundsInWindow.bottom.roundToInt() == window.height - keyboard
    }

    private fun fields() = rule.onAllNodesWithTag("logger.search").fetchSemanticsNodes()

    private fun waitUntil(condition: () -> Boolean) = rule.waitUntil(timeoutMillis = 60_000, condition)

    /** By the phone's own word, for whichever window has it. */
    private fun isKeyboardUp(): Boolean {
        val said =
            InstrumentationRegistry.getInstrumentation().uiAutomation.executeShellCommand("dumpsys input_method")
        return ParcelFileDescriptor.AutoCloseInputStream(said).bufferedReader().use {
            "mInputShown=true" in it.readText()
        }
    }

    private companion object {
        /** After "chic". */
        const val CARET = 4
    }
}
