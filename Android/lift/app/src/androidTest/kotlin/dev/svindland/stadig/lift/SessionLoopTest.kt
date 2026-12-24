package dev.svindland.stadig.lift

import android.content.Intent
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.test.core.app.ActivityScenario
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test

/**
 * The session loop, the one UI test for it: start from Today, log the first lift's warm-ups and a work set, take it back, log
 * it again, finish, and read the summary. Everything decided is Swift's; this walks the screens.
 */
class SessionLoopTest {
    @get:Rule
    val rule = createEmptyComposeRule()

    private var scenario: ActivityScenario<MainActivity>? = null

    @After
    fun close() {
        scenario?.close()
    }

    private fun exists(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    // The first call loads the Swift libraries: a slow emulator takes a while.
    private fun waitFor(
        tag: String,
        timeout: Long = 30_000,
    ) = rule.waitUntil(timeoutMillis = timeout) { exists(tag) }

    private fun click(tag: String) {
        waitFor(tag)
        rule.onNodeWithTag(tag).performClick()
    }

    private fun words(tag: String): String =
        rule
            .onAllNodesWithTag(tag)[0]
            .fetchSemanticsNode()
            .config
            .getOrNull(SemanticsProperties.Text)
            ?.joinToString { it.text }
            .orEmpty()

    @Test
    fun aSessionIsStartedLoggedFinishedAndRead() {
        val intent =
            Intent(InstrumentationRegistry.getInstrumentation().targetContext, MainActivity::class.java)
                .putExtra("args", arrayOf("-uiTesting", "-skipOnboarding"))
        scenario = ActivityScenario.launch(intent)

        // 1. Today starts the session.
        click("today.startSession")

        // 2. Each warm-up of the first lift is logged as it stands, and its rest skipped, until the work set is in front.
        rule.waitForTheSession()
        waitFor("session.dock")
        var steps = 0
        while (!exists("logger.ratingOrange")) {
            assertTrue("The work set didn't come after $steps steps", steps++ < 12)
            when {
                exists("session.mobilitySkip") -> click("session.mobilitySkip")
                exists("logger.done") -> click("logger.done")
                exists("rest.skip") -> click("rest.skip")
            }
            rule.waitForIdle()
        }

        // 3. The first work set is rated Just right.
        val header = words("logger.header")
        click("logger.ratingOrange")

        // 4. The rest runs; Undo takes the set back, and the same set is in front again.
        waitFor("rest.clock")
        click("rest.undo")
        waitFor("logger.ratingOrange")
        assertEquals("The same set is in front", header, words("logger.header"))

        // 5. Rated again, and the rest skipped.
        click("logger.ratingOrange")
        click("rest.skip")

        // 6. Finish now, and save how it felt.
        click("session.options")
        click("session.finishNow")
        click("feedback.save")

        // 7. The summary.
        waitFor("summary.done")
        click("summary.done")

        // 8. Today again, and its hero no longer says the session is in progress.
        waitFor("today.screen")
        assertFalse("The page went", exists("session.screen"))
        waitFor("today.heroEyebrow")
        assertFalse(
            "The hero still says it is in progress",
            words("today.heroEyebrow").contains("In progress", ignoreCase = true),
        )
    }
}
