package dev.svindland.stadig.macro

import android.content.Intent
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.test.core.app.ActivityScenario
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Rule
import org.junit.Test

/** What comes with the intent the app is opened by, which any other app can send. */
class LaunchIntentTest {
    @get:Rule
    val rule = createEmptyComposeRule()

    private fun exists(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    /** Android hands it to the pages' ViewModels as what they had kept themselves: here a weigh-in's sheet, with a weight typed. */
    @Test
    fun whatAnotherAppSendsAlongIsLetGoOf() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val intent =
            Intent(context, MainActivity::class.java)
                .putExtra("args", arrayOf("-inMemoryStore", "-seedSampleData"))
                .putExtra("weighIn.record", "sent")
                .putExtra("weighIn.shown", """{"draft":{"text":"40","isTyped":true},"isIn":false}""")
        ActivityScenario.launch<MainActivity>(intent).use { scenario ->
            rule.waitUntil(timeoutMillis = 60_000) { exists("today.screen") }
            rule.waitForIdle()
            assertFalse("The weigh-in's sheet opened", exists("weighIn.sheet"))
            scenario.onActivity { assertEquals(setOf("args"), it.intent.extras?.keySet()) }
        }
    }
}
