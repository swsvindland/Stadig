package dev.svindland.stadig.macro

import android.content.Intent
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.longClick
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTouchInput
import androidx.test.core.app.ActivityScenario
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotSame
import org.junit.Rule
import org.junit.Test

/** The app's own activity made again, as for another language or for the night, with foods picked out or a saved meal's page open. */
class MadeAgainTest {
    @get:Rule(order = 0)
    val phone = PhoneRule()

    @get:Rule(order = 1)
    val rule = createEmptyComposeRule()

    @Test
    fun theFoodsPickedOutStayPickedOut() =
        within("-tab", "log", "-daysAgo", "1") { scenario ->
            waitUntil { nodes("log.entry").size > 1 }
            one("log.entry", 0).performTouchInput { longClick() }
            waitUntil { said("selection.clear") == "1 selected. Clear" }
            one("log.entry", 1).performClick()
            waitUntil { said("selection.clear") == "2 selected. Clear" }
            makeAgain(scenario)
            waitUntil { said("selection.clear").isNotEmpty() && nodes("log.entry").size > 1 }
            assertEquals("2 selected. Clear", said("selection.clear"))
        }

    @Test
    fun aSavedMealsPageStaysWithWhatWasLeftOut() =
        within("-log", "search") { scenario ->
            waitUntil { nodes("logger.savedMeal").isNotEmpty() && rule.loggerStandsOnTheKeyboard() }
            one("logger.savedMeal", 0).performClick()
            waitUntil { nodes("savedMeal.include").size > 1 }
            val some = "of ${nodes("savedMeal.include").size}"
            one("savedMeal.include", 0).performClick()
            waitUntil { some in said("savedMeal.log") }
            makeAgain(scenario)
            waitUntil { nodes("savedMeal.include").isNotEmpty() && some in said("savedMeal.log") }
        }

    private fun within(
        vararg arguments: String,
        test: (ActivityScenario<MainActivity>) -> Unit,
    ) {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val args = arrayOf("-inMemoryStore", "-seedSampleData", "-seedPlan", "-skipOnboarding", *arguments)
        ActivityScenario
            .launch<MainActivity>(Intent(context, MainActivity::class.java).putExtra("args", args))
            .use(test)
    }

    private fun makeAgain(scenario: ActivityScenario<MainActivity>) {
        rule.waitForIdle()
        var before: MainActivity? = null
        scenario.onActivity { before = it }
        scenario.recreate()
        scenario.onActivity { assertNotSame(before, it) }
    }

    /** In sight, and past the time a second tap is held back. */
    private fun one(
        tag: String,
        at: Int,
    ): SemanticsNodeInteraction {
        rule.letADoubleTapPass()
        return rule.onAllNodesWithTag(tag)[at].performScrollTo()
    }

    private fun nodes(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes()

    /** Its description, or else its words; nothing while it isn't there. */
    private fun said(tag: String): String {
        val node = nodes(tag).firstOrNull()?.config ?: return ""
        return node.getOrNull(SemanticsProperties.ContentDescription)?.joinToString()
            ?: node.getOrNull(SemanticsProperties.Text)?.joinToString { it.text }.orEmpty()
    }

    private fun waitUntil(condition: () -> Boolean) = rule.waitUntil(timeoutMillis = 60_000, condition)
}
