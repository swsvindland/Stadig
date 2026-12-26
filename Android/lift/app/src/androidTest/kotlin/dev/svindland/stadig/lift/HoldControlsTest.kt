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
import dev.svindland.stadig.lift.session.Clocks
import dev.svindland.stadig.lift.session.HoldControls
import dev.svindland.stadig.lift.shared.MobilityTestView
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test

/** A hold's clock running out, which the session's own test would take a minute to see: the stop it asks for, once, and what it says. */
class HoldControlsTest {
    @get:Rule
    val rule = createComposeRule()

    private var stops = 0

    /** What the phone's clock was set to since. Both clocks run on the test's own, which goes only where it's sent. */
    private var setBy = 0L

    private fun wall() = WALL + rule.mainClock.currentTime + setBy

    private val clocks = Clocks(wall = ::wall, steady = { rule.mainClock.currentTime })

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

    private fun host() {
        rule.mainClock.autoAdvance = false
        rule.setContent {
            StadigTheme(accent = Ink.lift) {
                HoldControls(test, "hold", onStart = {}, onStop = { stops++ }, clocks = clocks)
            }
        }
    }

    private fun pass(millis: Long) {
        rule.mainClock.advanceTimeBy(millis)
        rule.waitForIdle()
    }

    /** Swift's answer, drawn. */
    private fun answer(view: MobilityTestView) {
        rule.runOnIdle { test = view }
        rule.waitForIdle()
        pass(ANSWER)
    }

    private fun clock() =
        rule
            .onNodeWithTag("hold.clock")
            .fetchSemanticsNode()
            .config
            .getOrNull(SemanticsProperties.Text)
            ?.first()
            ?.text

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
        val started = wall() - 58_500
        test = hold(started = started, end = started + MINUTE)
        host()
        rule.onNodeWithTag("hold.clock").assertIsDisplayed()
        pass(1_000)
        assertEquals("0:59", clock())
        assertEquals("Not before its time", 0, stops)
        pass(500)
        assertEquals("1:00", clock())
        assertEquals("Not with its last second still to be counted", 0, stops)
        pass(500)
        assertEquals("Asked for once", 1, stops)
        // Nothing is said until Swift has the hold.
        assertFalse(exists("hold.announcement"))
        answer(hold(started = started, held = 60))
        assertEquals("60 seconds. That's all that counts.", said())
        assertEquals("Asked for once", 1, stops)
    }

    /** The phone was asleep, or the dock folded away, when the minute was up. */
    @Test
    fun oneThatRanOutUnseenIsStoppedAtOnceAndReadsNoMoreThanItsMinute() {
        val started = wall() - 300_000
        test = hold(started = started, end = started + MINUTE)
        host()
        pass(ANSWER)
        assertEquals(1, stops)
        assertEquals("1:00", clock())
    }

    /** The network can put the phone's clock right in the middle of a hold, and a person can set it. The hold goes on as it was. */
    @Test
    fun aClockSetBackDoesntHoldItUp() {
        val started = wall()
        test = hold(started = started, end = started + MINUTE)
        host()
        pass(10_500)
        assertEquals("0:10", clock())
        setBy = -HOUR
        pass(10_000)
        assertEquals("0:20", clock())
        pass(39_000)
        assertEquals("Not before its time", 0, stops)
        pass(1_000)
        assertEquals("After its own minute", 1, stops)
    }

    /** A page opened on a hold from before the clock was set back can't know how long it's been, and gives it no more than a minute. */
    @Test
    fun oneThatBeganLaterThanNowStillEnds() {
        val started = wall()
        setBy = -HOUR
        test = hold(started = started, end = started + MINUTE)
        host()
        pass(5_500)
        assertEquals("0:05", clock())
        pass(55_000)
        assertEquals(1, stops)
    }

    @Test
    fun aStopByHandSaysNothingOfTheLimit() {
        val started = wall()
        test = hold(started = started, end = started + MINUTE)
        host()
        pass(3_500)
        rule.onNodeWithTag("hold.stop").performClick()
        pass(ANSWER)
        assertEquals(1, stops)
        answer(hold(started = started, held = 3))
        assertTrue(exists("hold.held"))
        assertFalse(exists("hold.announcement"))
    }

    /** The minute is up while Swift is still answering the tap: what they stopped at isn't "all that counts". */
    @Test
    fun aStopByHandJustBeforeTheEndSaysNothingOfItEither() {
        val started = wall() - 59_500
        test = hold(started = started, end = started + MINUTE)
        host()
        rule.onNodeWithTag("hold.stop").performClick()
        pass(1_000)
        answer(hold(started = started, held = 59))
        assertTrue(exists("hold.held"))
        assertFalse(exists("hold.announcement"))
    }

    private companion object {
        /** Some moment: 23 December 2026. */
        const val WALL = 1_798_000_000_000L
        const val MINUTE = 60_000L
        const val HOUR = 3_600_000L

        /** Time for an answer to be drawn, and what follows from it said. */
        const val ANSWER = 100L
    }
}
