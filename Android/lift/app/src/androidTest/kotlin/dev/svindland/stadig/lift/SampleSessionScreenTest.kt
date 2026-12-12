package dev.svindland.stadig.lift

import android.content.Intent
import android.system.Os
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.test.core.app.ActivityScenario
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.swift.SwiftThread
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withContext
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import java.time.ZoneId

/** The screen on a device over the real Swift session: a rating moves on, and the same set survives a recreate. */
class SampleSessionScreenTest {
    @get:Rule
    val rule = createEmptyComposeRule()

    private lateinit var scenario: ActivityScenario<MainActivity>

    /** Launched on the sample session (`-sampleSession`): the app opens on onboarding otherwise. */
    @Before
    fun launch() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val intent = Intent(context, MainActivity::class.java).putExtra("args", arrayOf("-sampleSession"))
        scenario = ActivityScenario.launch(intent)
    }

    @After
    fun close() = scenario.close()

    private fun SemanticsNodeInteraction.words(): String =
        fetchSemanticsNode()
            .config
            .getOrNull(SemanticsProperties.Text)
            ?.joinToString { it.text }
            .orEmpty()

    /** The set's load and reps as a screen reader says them, which is the words the figure shows. */
    private fun spoken(): String =
        rule
            .onNodeWithTag("scoreboard.set")
            .fetchSemanticsNode()
            .config
            .getOrNull(SemanticsProperties.ContentDescription)
            ?.joinToString()
            .orEmpty()

    /** The eyebrow and the exercise together, which is what says which set this is. */
    private fun set(): String =
        rule.onNodeWithTag("scoreboard.eyebrow").words() + " | " + rule.onNodeWithTag("scoreboard.exercise").words()

    /** Waits for the first prompt: the session is built off the main thread. */
    private fun waitForTheSet() {
        // The first call loads the Swift libraries and builds the session: a slow emulator takes a while.
        rule.waitUntil(timeoutMillis = 30_000) {
            rule.onAllNodesWithTag("scoreboard.ratingOrange").fetchSemanticsNodes().isNotEmpty()
        }
    }

    @Test
    fun tappingJustRightMovesOn() {
        waitForTheSet()
        val first = set()
        rule.onNodeWithTag("scoreboard.ratingOrange").assertIsEnabled().performClick()
        rule.waitUntil(timeoutMillis = 10_000) { set() != first }
        assertNotEquals(first, set())
    }

    @Test
    fun loadsReadInTheirKindsWords() {
        waitForTheSet()
        // A novice's first set is a warm-up with a weight on the bar: a number and its unit.
        assertTrue(rule.onNodeWithTag("scoreboard.eyebrow").words().startsWith("Warm-up 1 of ", ignoreCase = true))
        assertTrue("The first set says ${spoken()}", Regex("""\d+(\.\d+)? kg, \d+ reps?""").matches(spoken()))
        // The first work set's weight is still to be found, and it says so in words, under the reps.
        rateUntil { rule.onNodeWithTag("scoreboard.eyebrow").words().startsWith("Set 1 of ", ignoreCase = true) }
        assertTrue("The first work set says ${spoken()}", spoken().startsWith("Pick a weight, "))
        rule.onNodeWithText("Pick a weight").assertExists()
        // The cardio after the lifts takes no load: the reps alone, as iOS's scoreboard shows them.
        rateUntil { Regex("""\d+ reps?""").matches(spoken()) }
        assertTrue("A set with no load says ${spoken()}", Regex("""\d+ reps?""").matches(spoken()))
        val shown = rule.onNodeWithTag("scoreboard.set").words()
        assertTrue("A set with no load shows $shown", Regex("""\d+, reps?""").matches(shown))
    }

    /** Rates each set Just right until [shown] holds. */
    private fun rateUntil(shown: () -> Boolean) {
        while (!shown()) {
            val before = set()
            rule.onNodeWithTag("scoreboard.ratingOrange").performClick()
            rule.waitUntil(timeoutMillis = 10_000) { set() != before }
        }
    }

    @Test
    fun recreateKeepsTheSet() {
        waitForTheSet()
        // Move off the first set, so a fresh session would show something else.
        val first = set()
        rule.onNodeWithTag("scoreboard.ratingGreen").performClick()
        rule.waitUntil(timeoutMillis = 10_000) { set() != first }
        val before = set()

        scenario.recreate()
        waitForTheSet()
        assertEquals(before, set())
    }

    @Test
    fun theAppSetsTZBeforeSwift() {
        // LiftApplication ran DeviceZone.start before the activity existed. A zone another test left on the
        // Swift thread is put back by its own @After; poll for that instead of racing it.
        val java = ZoneId.systemDefault().id
        var tz: String? = null
        val end = System.nanoTime() + 5_000_000_000L
        while (System.nanoTime() < end) {
            tz = runBlocking { withContext(SwiftThread.dispatcher) { Os.getenv("TZ") } }
            if (tz == java) break
            Thread.sleep(100)
        }
        assertEquals(java, tz)
    }
}
