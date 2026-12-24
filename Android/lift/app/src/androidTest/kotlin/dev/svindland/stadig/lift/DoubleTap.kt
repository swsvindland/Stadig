package dev.svindland.stadig.lift

import android.view.ViewConfiguration
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.test.click
import androidx.compose.ui.test.junit4.ComposeTestRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTouchInput

/**
 * Moves the test's clock past the time a double tap has for its second tap: until then a step's way on takes no touch, since it
 * could be the second half of a tap on the step before.
 */
internal fun ComposeTestRule.letADoubleTapPass() =
    mainClock.advanceTimeBy(ViewConfiguration.getDoubleTapTimeout() + 100L)

/** Waits for the session's page, and for its first tap to count. The first call loads the Swift libraries, which takes a slow emulator a while. */
internal fun ComposeTestRule.waitForTheSession() {
    waitUntil("the session shows", timeoutMillis = 30_000) {
        onAllNodesWithTag("session.screen").fetchSemanticsNodes().isNotEmpty()
    }
    letADoubleTapPass()
}

/**
 * A double tap on [tag] in a sheet, with [under] in the same place on the page behind it: the second tap lands on whichever of the two
 * is there a moment after the first is [answered].
 */
internal fun ComposeTestRule.doubleTap(
    tag: String,
    under: String,
    answered: () -> Boolean = { true },
) {
    letADoubleTapPass()
    mainClock.autoAdvance = false
    onNodeWithTag(tag).performClick()
    waitUntil("$tag is answered", timeoutMillis = 15_000) {
        answered().also { if (!it) mainClock.advanceTimeByFrame() }
    }
    mainClock.advanceTimeBy(BETWEEN_TWO_TAPS)
    val stillThere = onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()
    onNodeWithTag(if (stillThere) tag else under).performClick()
    mainClock.autoAdvance = true
    waitForIdle()
}

/**
 * A double tap where [tag] is in the page or sheet with [within], as a finger makes it: the second tap comes as soon as the first is
 * [answered], and lands in the same place on whatever is there by then. The place is the middle of it, or [at] of its size.
 */
internal fun ComposeTestRule.doubleTapInPlace(
    tag: String,
    within: String,
    index: Int = 0,
    at: Offset = Offset(0.5f, 0.5f),
    answered: () -> Boolean,
) {
    letADoubleTapPass()
    val first = onAllNodesWithTag(tag)[index]
    val bounds = first.fetchSemanticsNode().boundsInWindow
    val place = bounds.topLeft + Offset(bounds.width * at.x, bounds.height * at.y)
    mainClock.autoAdvance = false
    first.performTouchInput { click(place - bounds.topLeft) }
    waitUntil("$tag is answered", timeoutMillis = 15_000) {
        mainClock.advanceTimeByFrame()
        answered()
    }
    mainClock.advanceTimeBy(BETWEEN_TWO_TAPS)
    val page = onNodeWithTag(within)
    val corner = page.fetchSemanticsNode().boundsInWindow.topLeft
    page.performTouchInput { click(place - corner) }
    mainClock.autoAdvance = true
    waitForIdle()
}

/** A quick double tap's, well inside what the system allows (300 ms). */
private const val BETWEEN_TWO_TAPS = 100L
