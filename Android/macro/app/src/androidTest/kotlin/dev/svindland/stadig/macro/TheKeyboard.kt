package dev.svindland.stadig.macro

import androidx.compose.ui.platform.ViewRootForTest
import androidx.compose.ui.test.junit4.ComposeTestRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.core.view.WindowInsetsCompat
import kotlin.math.roundToInt

/**
 * Until the keyboard is all the way up, under the sheet or the button that's [above] it by that tag, with [gap] between the two: as it
 * comes it takes what's there along, from under a finger.
 */
internal fun ComposeTestRule.waitForTheKeyboard(
    above: String,
    gap: Dp = 0.dp,
) {
    val between = with(density) { gap.roundToPx() }
    waitUntil(READY_MILLIS) {
        val there = onNodeWithTag(above).fetchSemanticsNode()
        var over = -1
        runOnUiThread {
            val window = (there.root as ViewRootForTest).view.rootView
            val insets = WindowInsetsCompat.toWindowInsetsCompat(window.rootWindowInsets)
            val keyboard = insets.getInsets(WindowInsetsCompat.Type.ime()).bottom
            if (keyboard > 0) over = window.height - keyboard
        }
        there.boundsInWindow.bottom.roundToInt() + between == over
    }
}
