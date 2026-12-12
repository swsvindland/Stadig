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

    /** The set's load and reps as a screen reader says them. */
    private fun spoken(): String =
        rule
            .onNodeWithTag("scoreboard.set")
            .fetchSemanticsNode()
            .config
            .getOrNull(SemanticsProperties.ContentDescription)
            ?.joinToString()
            .orEmpty()

    /** The numeral and the words beside it, as the face shows them. */
    private fun face(): String = rule.onNodeWithTag("scoreboard.set").words()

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
            .onNodeWithTag("rating.orange")
            .performScrollTo()
            .assertIsEnabled()
            .performClick()
        rule.waitUntil(timeoutMillis = 10_000) { set() != first }
        assertNotEquals(first, set())
    }

    @Test
    fun loadsReadAsTheWatchAppShowsThem() {
        waitForTheSet()
        // A novice's first set is a warm-up with a weight on the bar: the numeral and its unit.
        assertTrue("The first set says ${spoken()}", Regex("""\d+(\.\d+)? kg, \d+ reps?""").matches(spoken()))
        assertTrue("The first set shows ${face()}", Regex("""\d+(\.\d+)?, kg, × \d+ reps?""").matches(face()))
        // The first work set's weight is still to be found: the Watch app's dash and its words.
        rateUntil { rule.onNodeWithTag("scoreboard.eyebrow").words().startsWith("Set 1 of ", ignoreCase = true) }
        assertTrue("The first work set shows ${face()}", face().startsWith("–, pick a weight, × "))
        assertTrue("The first work set says ${spoken()}", spoken().startsWith("Pick a weight, "))
        // The cardio after the lifts takes no load: the reps alone, as the Watch app's set face shows them, and said
        // as shown.
        rateUntil { rule.onNodeWithTag("scoreboard.exercise").words() == "StairMaster Zone 2" }
        assertTrue("A set with no load shows ${face()}", Regex("""\d+, reps?""").matches(face()))
        assertTrue("A set with no load says ${spoken()}", Regex("""\d+ reps?""").matches(spoken()))
    }

    /** Rates each set Just right until [shown] holds. */
    private fun rateUntil(shown: () -> Boolean) {
        while (!shown()) {
            val before = set()
            rule.onNodeWithTag("rating.orange").performScrollTo().performClick()
            rule.waitUntil(timeoutMillis = 10_000) { set() != before }
        }
    }
}
