package dev.svindland.stadig.lift

import android.content.Intent
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.test.core.app.ActivityScenario
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test

/**
 * Looking at another exercise of the session on a device, over the real Swift: opening one from the whole session, coming back by
 * the bar, doing it now and correcting a set there. When a look ends is LiftCore's tests'.
 */
class ExerciseLookTest {
    @get:Rule
    val rule = createEmptyComposeRule()

    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private val context = instrumentation.targetContext
    private var scenario: ActivityScenario<MainActivity>? = null

    @After
    fun close() {
        scenario?.close()
    }

    private fun launch(vararg args: String) {
        val intent =
            Intent(context, MainActivity::class.java)
                .putExtra("args", arrayOf("-uiTesting", "-skipOnboarding", "-startSession", *args))
        scenario = ActivityScenario.launch(intent)
        // The first call loads the Swift libraries: a slow emulator takes a while.
        waitFor("session.exerciseName", timeout = 30_000)
    }

    private fun exists(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    private fun waitFor(
        tag: String,
        timeout: Long = 15_000,
    ) = rule.waitUntil(timeoutMillis = timeout) { exists(tag) }

    private fun waitGone(tag: String) = rule.waitUntil(timeoutMillis = 15_000) { !exists(tag) }

    private fun click(tag: String) {
        waitFor(tag)
        rule.letADoubleTapPass()
        rule.onNodeWithTag(tag).performClick()
    }

    private fun config(
        tag: String,
        index: Int = 0,
    ) = rule.onAllNodesWithTag(tag)[index].fetchSemanticsNode().config

    /** What a node says, its own texts in order: a row's first is its exercise's name. */
    private fun words(
        tag: String,
        index: Int = 0,
    ): List<String> = config(tag, index).getOrNull(SemanticsProperties.Text)?.map { it.text }.orEmpty()

    private fun name() = words("session.exerciseName").first()

    private fun rowNames() =
        rule
            .onAllNodesWithTag(
                "session.exercise",
            ).fetchSemanticsNodes()
            .indices
            .map { words("session.exercise", it).first() }

    /** Opens the exercise at [index] of the whole session, and waits for its page. */
    private fun open(index: Int) {
        rule.onAllNodesWithTag("session.exercise")[index].performScrollTo().performClick()
        waitFor("session.backToCurrent")
    }

    @Test
    fun aLaterExerciseOpensAndTheBarGoesBack() {
        launch("-sessionAt", "rest")
        val current = name()
        val later = rowNames()[2]
        assertNotEquals(current, later)
        assertFalse("Nothing to go back to yet", exists("session.backToCurrent"))
        open(2)
        assertEquals(later, name())
        // From the foot of the page, where the list is, to its top.
        rule.onNodeWithTag("session.exerciseName").assertIsDisplayed()
        assertTrue("Its sets are there", exists("session.setRow"))
        assertFalse("None of them is logged", exists("session.loggedSet"))
        assertFalse("What's next is the current one's", exists("session.next"))
        assertTrue(words("session.doNowNote").first().endsWith("waits until it's done."))
        // With the rest's countdown between the two.
        val spoken = rule.rowWords("session.backToCurrent").words.single()
        assertTrue("The bar says $spoken", spoken.startsWith("Back to $current, "))
        assertTrue("The bar says $spoken", spoken.endsWith(". The exercise you're on"))
        // The row that shows says so, and no other does.
        val rows = rule.onAllNodesWithTag("session.exercise").fetchSemanticsNodes()
        assertEquals(listOf(2), rows.indices.filter { rows[it].config.getOrNull(SemanticsProperties.Selected) == true })
        click("session.backToCurrent")
        waitGone("session.backToCurrent")
        assertEquals(current, name())
        assertTrue("The rest went on", exists("rest.panel"))
    }

    @Test
    fun doingALaterOneNowBringsItToTheFront() {
        launch("-sessionAt", "rest")
        val before = rowNames()
        open(2)
        rule.onNodeWithTag("session.doNow").performScrollTo().performClick()
        waitGone("session.backToCurrent")
        assertEquals(before[2], name())
        assertEquals("Moved once, and nothing doubled", listOf(before[2]) + (before - before[2]), rowNames())
        assertFalse(exists("session.doNow"))
    }

    /** Left for Today and resumed, the session is at the exercise in front of you, as iOS's page is when it opens again. */
    @Test
    fun leavingAndComingBackShowsTheCurrentOne() {
        launch("-sessionAt", "rest")
        val current = name()
        open(2)
        assertNotEquals(current, name())
        click("session.minimize")
        click("today.resumeSession")
        waitFor("session.exerciseName")
        assertEquals(current, name())
        assertFalse(exists("session.backToCurrent"))
    }

    @Test
    fun aRecreateKeepsTheExerciseOpen() {
        launch("-sessionAt", "rest", "-sessionLook", "3")
        waitFor("session.backToCurrent")
        val looked = name()
        checkNotNull(scenario).recreate()
        waitFor("session.backToCurrent")
        assertEquals(looked, name())
        // Back is back for good: made again, the page doesn't return to it, nor does the launch argument open it twice.
        click("session.backToCurrent")
        waitGone("session.backToCurrent")
        checkNotNull(scenario).recreate()
        waitFor("session.exerciseName")
        assertFalse(exists("session.backToCurrent"))
        assertNotEquals(looked, name())
    }

    @Test
    fun aSetIsCorrectedOnAnExerciseLookedAt() {
        // The first lift has a set logged; skipped, the next one is in front.
        launch("-sessionAt", "rest")
        val first = name()
        click("session.options")
        click("session.skipExercise")
        rule.waitUntil(timeoutMillis = 15_000) { name() != first }
        open(0)
        assertEquals(first, name())
        assertFalse("A skipped one isn't offered", exists("session.doNow"))
        assertEquals("Skipped. To do it after all, add a set from its menu.", words("session.doNowNote").first())
        rule.onAllNodesWithTag("session.loggedSet")[0].performScrollTo().performClick()
        click("editSet.save")
        waitGone("editSet.save")
        assertTrue("Still on the exercise corrected", exists("session.backToCurrent"))
        assertEquals(first, name())
    }
}
