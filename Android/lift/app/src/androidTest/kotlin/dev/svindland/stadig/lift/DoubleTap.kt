package dev.svindland.stadig.lift

import android.view.ViewConfiguration
import androidx.compose.ui.test.junit4.ComposeTestRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick

/**
 * Moves the test's clock past the time a double tap has for its second tap: until then a step's way on takes no touch, since it
 * could be the second half of a tap on the step before.
 */
internal fun ComposeTestRule.letADoubleTapPass() =
    mainClock.advanceTimeBy(ViewConfiguration.getDoubleTapTimeout() + 100L)

/**
 * A double tap on [tag] in a sheet, with [under] in the same place on the page behind it: the second tap lands on whichever of the two
 * is there a moment after the first.
 */
internal fun ComposeTestRule.doubleTap(
    tag: String,
    under: String,
) {
    mainClock.autoAdvance = false
    onNodeWithTag(tag).performClick()
    mainClock.advanceTimeBy(BETWEEN_TWO_TAPS)
    val stillThere = onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()
    onNodeWithTag(if (stillThere) tag else under).performClick()
    mainClock.autoAdvance = true
    waitForIdle()
}

/** A quick double tap's, well inside what the system allows (300 ms). */
private const val BETWEEN_TWO_TAPS = 100L
