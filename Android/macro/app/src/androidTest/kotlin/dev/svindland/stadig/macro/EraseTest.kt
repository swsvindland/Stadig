package dev.svindland.stadig.macro

import androidx.activity.ComponentActivity
import androidx.activity.enableEdgeToEdge
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.isEnabled
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertFalse
import org.junit.Rule
import org.junit.Test

/** A debug build's erase with the app open, over the real Swift core: somebody else sets up in the same activity, with nothing left of before. */
class EraseTest {
    @get:Rule(order = 0)
    val app = ModelRule()

    @get:Rule(order = 1)
    val rule = createAndroidComposeRule<ComponentActivity>()

    private fun waitFor(tag: String) =
        rule.waitUntil(timeoutMillis = READY_MILLIS) { rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty() }

    private fun press(tag: String) {
        rule.waitUntil(timeoutMillis = READY_MILLIS) {
            rule.onAllNodes(hasTestTag(tag) and isEnabled()).fetchSemanticsNodes().isNotEmpty()
        }
        rule.letADoubleTapPass()
        rule.onNodeWithTag(tag).performClick()
    }

    /** From the welcome to Today, without a weight. */
    private fun setUp() {
        press("onboarding.getStarted")
        waitFor("onboarding.goal.leaner")
        rule.onNodeWithTag("onboarding.goal.leaner").performScrollTo().performClick()
        press("onboarding.continue")
        waitFor("onboarding.weight")
        press("onboarding.continue")
        waitFor("today.screen")
    }

    @Test
    fun setupIsDoneAgainFromTheWelcome() {
        val arguments = LaunchArguments.parse(emptyList(), debug = true)
        // As the app's own activity has it.
        rule.runOnUiThread { rule.activity.enableEdgeToEdge() }
        rule.setContent { MacroTheme { RootScreen(app.model, arguments, clock = { app.now }) } }
        setUp()
        rule.onNodeWithTag("today.composer").performTextInput("salmon")
        // The tabs leave while the keyboard is up, and are back once it's put away.
        waitFor("today.send")
        rule.runOnUiThread { rule.activity.onBackPressedDispatcher.onBackPressed() }
        press("tab.log")
        waitFor("log.date")

        runBlocking { app.model.debugErase() }
        waitFor("onboarding.getStarted")
        setUp()
        rule.onNodeWithTag("tab.today").assertIsSelected()
        val typed =
            rule
                .onNodeWithTag("today.composer")
                .fetchSemanticsNode()
                .config
                .getOrNull(SemanticsProperties.EditableText)
                ?.text
        assertFalse("Somebody else's words: $typed", typed.orEmpty().contains("salmon"))
    }
}
