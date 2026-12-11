package dev.svindland.stadig.lift.wear

import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test

/** The watch screen on a Wear device over the real Swift session. */
class WearSetScreenTest {
    @get:Rule
    val rule = createAndroidComposeRule<WearActivity>()

    private fun SemanticsNodeInteraction.words(): String =
        fetchSemanticsNode()
            .config
            .getOrNull(SemanticsProperties.Text)
            ?.joinToString { it.text }
            .orEmpty()

    /** The eyebrow and the exercise together, which is what says which set this is. */
    private fun set(): String =
        rule.onNodeWithTag("scoreboard.eyebrow").words() + " | " + rule.onNodeWithTag("scoreboard.exercise").words()

    /** Waits for the first prompt: the session is built off the main thread. */
    private fun waitForTheSet() {
        rule.waitUntil(timeoutMillis = 10_000) {
            rule.onAllNodesWithTag("scoreboard.eyebrow").fetchSemanticsNodes().isNotEmpty()
        }
    }

    @Test
    fun firstSetShowsAndRatingMovesOn() {
        waitForTheSet()
        val first = set()
        assertTrue("The first set names its exercise: $first", first.substringAfter(" | ").isNotBlank())
        rule
            .onNodeWithTag("scoreboard.ratingOrange")
            .performScrollTo()
            .assertIsEnabled()
            .performClick()
        rule.waitUntil(timeoutMillis = 10_000) { set() != first }
        assertNotEquals(first, set())
    }
}
