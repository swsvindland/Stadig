package dev.svindland.stadig.lift

import android.view.ViewConfiguration
import androidx.compose.ui.test.junit4.ComposeTestRule

/**
 * Moves the test's clock past the time a double tap has for its second tap: until then a step's way on takes no touch, since it
 * could be the second half of a tap on the step before.
 */
internal fun ComposeTestRule.letADoubleTapPass() =
    mainClock.advanceTimeBy(ViewConfiguration.getDoubleTapTimeout() + 100L)
