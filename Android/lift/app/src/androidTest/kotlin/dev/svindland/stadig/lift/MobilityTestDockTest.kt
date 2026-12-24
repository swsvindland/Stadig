package dev.svindland.stadig.lift

import android.content.Intent
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.state.ToggleableState
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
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
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test

/**
 * The session's mobility test on a device, over the real Swift: rated and saved, held against the clock through a recreate, and taken
 * again from its page. What counts as a result, and what is kept, are LiftCore's tests'; the clock running out is [HoldControlsTest]'s.
 */
class MobilityTestDockTest {
    @get:Rule
    val rule = createEmptyComposeRule()

    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private val context = instrumentation.targetContext
    private var scenario: ActivityScenario<MainActivity>? = null

    @After
    fun close() {
        scenario?.close()
    }

    /** The session at its test: `mobility-test` is the 90/90 switches, which are rated, and `mobility-hold` the deep squat's hold. */
    private fun at(point: String) {
        val intent =
            Intent(context, MainActivity::class.java)
                .putExtra("args", arrayOf("-uiTesting", "-skipOnboarding", "-startSession", "-sessionAt", point))
        scenario = ActivityScenario.launch(intent)
        // The first call loads the Swift libraries: a slow emulator takes a while.
        waitFor("mobilityTest.hurt", timeout = 30_000)
    }

    private fun exists(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    private fun waitFor(
        tag: String,
        timeout: Long = 15_000,
    ) = rule.waitUntil("$tag shows", timeoutMillis = timeout) { exists(tag) }

    private fun waitGone(tag: String) = rule.waitUntil("$tag goes", timeoutMillis = 15_000) { !exists(tag) }

    /** The dock takes no tap that could be the second of one on what was there before. */
    private fun click(tag: String) {
        waitFor(tag)
        rule.letADoubleTapPass()
        rule.onNodeWithTag(tag).performClick()
    }

    private fun config(tag: String) = rule.onNodeWithTag(tag).fetchSemanticsNode().config

    private fun words(tag: String) = config(tag).getOrNull(SemanticsProperties.Text)?.joinToString { it.text }.orEmpty()

    private fun waitForPick(
        tag: String,
        picked: Boolean = true,
    ) = rule.waitUntil("$tag is picked: $picked", timeoutMillis = 10_000) {
        config(tag).getOrNull(SemanticsProperties.Selected) == picked
    }

    private fun waitForHurt(on: Boolean) =
        rule.waitUntil("It hurt is $on", timeoutMillis = 10_000) {
            config("mobilityTest.hurt").getOrNull(SemanticsProperties.ToggleableState) == ToggleableState(on)
        }

    private fun waitToHear(words: String) =
        rule.waitUntil("Says $words", timeoutMillis = 10_000) {
            exists("session.announcement") &&
                config("session.announcement")
                    .getOrNull(SemanticsProperties.ContentDescription)
                    ?.joinToString()
                    ?.replace("\u200B", "") == words
        }

    @Test
    fun aRatingIsPickedThenSaved() {
        at("mobility-test")
        val name = words("session.exerciseName")
        // The eyebrow is set in capitals. A new person has no earlier result to name.
        assertEquals("MOBILITY TEST", words("mobilityTest.heading"))
        assertTrue("How it's done is on the page", exists("session.instructions"))
        assertFalse("It has no sets", exists("session.setRow"))
        assertFalse("Nor a set's header", exists("logger.header"))
        rule.onNodeWithTag("mobilityTest.save").assertIsNotEnabled()
        // Pain with nothing to keep it with says what's missing, in the test's own words.
        click("mobilityTest.hurt")
        waitFor("mobilityTest.needsResult")
        assertEquals(
            "Pick what you managed (Can't counts) so the pain is recorded.",
            words("mobilityTest.needsResult"),
        )
        click("mobilityTest.rating2")
        waitForPick("mobilityTest.rating2")
        assertFalse(exists("mobilityTest.needsResult"))
        // Picked, not saved: the other one is a tap away, and so is that it didn't hurt.
        click("mobilityTest.rating3")
        waitForPick("mobilityTest.rating3")
        waitForPick("mobilityTest.rating2", picked = false)
        click("mobilityTest.hurt")
        waitForHurt(false)
        assertEquals(name, words("session.exerciseName"))
        rule.onNodeWithTag("mobilityTest.save").assertIsEnabled()
        click("mobilityTest.save")
        waitToHear("Saved")
        rule.waitUntil(timeoutMillis = 10_000) { words("session.exerciseName") != name }
        assertFalse("The next drill's controls are up", exists("mobilityTest.save"))
    }

    @Test
    fun aHoldRunsThroughARecreateAndIsStopped() {
        at("mobility-hold")
        assertFalse("There's nothing to save yet", exists("mobilityTest.save"))
        val before = System.currentTimeMillis()
        click("mobilityTest.start")
        waitFor("mobilityTest.clock")
        Thread.sleep(2_500)
        checkNotNull(scenario).recreate()
        waitFor("mobilityTest.clock")
        val shown = words("mobilityTest.clock").removePrefix("0:").toInt()
        val most = (System.currentTimeMillis() - before) / 1000
        assertTrue("It reads $shown s after $most s", shown in 2..most)
        val spoken = config("mobilityTest.clock").getOrNull(SemanticsProperties.ContentDescription)?.first()
        assertEquals("What a screen reader says of it", "Time so far", spoken?.substringBeforeLast(' '))
        assertFalse("Save waits for Stop", exists("mobilityTest.save"))
        click("mobilityTest.stop")
        waitFor("mobilityTest.held")
        val held = Regex("""^(\d+) s held$""").find(words("mobilityTest.held"))
        assertTrue("It says ${words("mobilityTest.held")}", checkNotNull(held).groupValues[1].toInt() >= shown)
        // Again starts from nothing, and what was held is gone with Save.
        click("mobilityTest.again")
        waitFor("mobilityTest.clock")
        assertFalse(exists("mobilityTest.save"))
        click("mobilityTest.stop")
        click("mobilityTest.save")
        waitGone("mobilityTest.save")
    }

    /** Save comes up under what was held, and "It hurt" where Stop was. */
    @Test
    fun aDoubleTapOnStopIsntPain() {
        at("mobility-hold")
        click("mobilityTest.start")
        waitFor("mobilityTest.clock")
        rule.doubleTapInPlace("mobilityTest.stop", within = "session.dock") { exists("mobilityTest.held") }
        assertTrue("It's held", exists("mobilityTest.held"))
        assertEquals(
            "The second tap said it hurt",
            ToggleableState.Off,
            config("mobilityTest.hurt").getOrNull(SemanticsProperties.ToggleableState),
        )
        click("mobilityTest.hurt")
        waitForHurt(true)
    }

    @Test
    fun aSavedTestIsTakenAgainFromItsPage() {
        at("mobility-test")
        val name = words("session.exerciseName")
        click("mobilityTest.rating0")
        waitForPick("mobilityTest.rating0")
        click("mobilityTest.save")
        waitGone("mobilityTest.save")
        val rows = rule.onAllNodesWithTag("session.exercise")
        val row =
            rows.fetchSemanticsNodes().indexOfFirst {
                it.config
                    .getOrNull(SemanticsProperties.Text)
                    ?.first()
                    ?.text == name
            }
        rows[row].performScrollTo().performClick()
        waitFor("session.retakeMobility")
        assertEquals("Done: Can't.", words("session.doNowNote"))
        assertTrue("How it's done is still there", exists("session.instructions"))
        rule.onNodeWithTag("session.retakeMobility").performScrollTo().performClick()
        waitFor("mobilityTest.save")
        assertEquals(name, words("session.exerciseName"))
        assertFalse(exists("session.backToCurrent"))
        waitForPick("mobilityTest.rating0", picked = false)
        rule.onNodeWithTag("mobilityTest.save").assertIsNotEnabled()
    }
}
