package dev.svindland.stadig.lift

import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import org.junit.After
import org.junit.Rule
import org.junit.Test

/** The sauna question at twice the text. It's a window of its own, so only the system's setting gives it that, and not the page's. */
class RecoveryPromptTest {
    @get:Rule
    val rule = createEmptyComposeRule()

    private val host = SheetHost(rule)

    @After
    fun close() = host.close()

    @Test
    fun atTwiceTheFontNothingIsCut() {
        host.launch("-askRecovery", twiceTheText = true)
        host.waitFor("today.recoveryPrompt")
        rule.assertTextsUncut("today.recoveryPrompt")
    }
}
