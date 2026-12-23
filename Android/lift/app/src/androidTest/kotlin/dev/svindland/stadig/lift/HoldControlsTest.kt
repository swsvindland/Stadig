package dev.svindland.stadig.lift

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.lift.session.HoldControls
import dev.svindland.stadig.lift.shared.MobilityTestView
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test

/** A hold's clock running out, which the session's own test would take a minute to see: the stop it asks for, once, and what it says. */
class HoldControlsTest {
    @get:Rule
    val rule = createComposeRule()

    private var stops = 0

    private fun hold(
        started: Long? = null,
        end: Long? = null,
        held: Int? = null,
    ) = MobilityTestView(
        test = "deepSquatHold",
        label = "Deep squat hold",
        instructions = "",
        timed = true,
        ratings = emptyList(),
        rating = null,
        holdStartedMillis = started,
        holdEndsAtMillis = end,
        heldSeconds = held,
        painful = false,
        needsResult = false,
        hasResult = held != null,
    )

    private var test by mutableStateOf(hold())

    private fun host() =
        rule.setContent {
            StadigTheme(accent = Ink.lift) {
                HoldControls(test, "hold", onStart = {}, onStop = { stops++ })
            }
        }

    private fun exists(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    private fun said() =
        rule
            .onNodeWithTag("hold.announcement")
            .fetchSemanticsNode()
            .config
            .getOrNull(SemanticsProperties.ContentDescription)
            ?.joinToString()
            ?.replace("\u200B", "")

    @Test
    fun itStopsItselfWhenItsTimeIsUp() {
        val now = System.currentTimeMillis()
        test = hold(started = now - 58_500, end = now + 1_500)
        host()
        rule.onNodeWithTag("hold.clock").assertIsDisplayed()
        assertEquals("Not before its time", 0, stops)
        rule.waitUntil(timeoutMillis = 10_000) { stops > 0 }
        assertTrue("It waited for the end", System.currentTimeMillis() >= now + 1_500)
        // Nothing is said until Swift has the hold.
        assertEquals(false, exists("hold.announcement"))
        test = hold(started = now - 58_500, held = 60)
        rule.waitUntil(timeoutMillis = 5_000) { exists("hold.announcement") }
        assertEquals("60 seconds. That's all that counts.", said())
        assertEquals("Asked for once", 1, stops)
    }

    /** The phone was asleep, or the dock folded away, when the minute was up. */
    @Test
    fun oneThatRanOutUnseenIsStoppedAtOnceAndReadsNoMoreThanItsMinute() {
        val now = System.currentTimeMillis()
        test = hold(started = now - 300_000, end = now - 240_000)
        host()
        rule.waitUntil(timeoutMillis = 5_000) { stops > 0 }
        val clock =
            rule
                .onNodeWithTag("hold.clock")
                .fetchSemanticsNode()
                .config
                .getOrNull(SemanticsProperties.Text)
                ?.first()
                ?.text
        assertEquals("1:00", clock)
        assertEquals(1, stops)
    }

    @Test
    fun aStopByHandSaysNothingOfTheLimit() {
        val now = System.currentTimeMillis()
        test = hold(started = now, end = now + 60_000)
        host()
        rule.onNodeWithTag("hold.stop").performClick()
        assertEquals(1, stops)
        test = hold(started = now, held = 3)
        rule.waitUntil(timeoutMillis = 5_000) { exists("hold.held") }
        assertEquals(false, exists("hold.announcement"))
    }
}
