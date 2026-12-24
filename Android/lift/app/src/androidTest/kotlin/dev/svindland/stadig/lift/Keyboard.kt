package dev.svindland.stadig.lift

import android.app.Activity
import android.os.SystemClock
import android.view.WindowInsets
import androidx.compose.ui.test.ComposeTimeoutException
import androidx.compose.ui.test.junit4.ComposeTestRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.test.core.app.ActivityScenario

/**
 * Waits for the keyboard a field has just asked for, and then for [tag] to have come to rest over it, as a person who has typed
 * sees it. It comes some time after the field takes the focus and the dock rises with it, so a tap aimed at once lands where
 * the button was.
 */
internal fun ComposeTestRule.waitForTheKeyboard(
    scenario: ActivityScenario<out Activity>,
    tag: String,
) {
    fun height(): Int {
        var pixels = 0
        scenario.onActivity {
            val insets = it.window.decorView.rootWindowInsets
            pixels = insets?.getInsets(WindowInsets.Type.ime())?.bottom ?: 0
        }
        return pixels
    }
    try {
        waitUntil(timeoutMillis = 10_000) { height() > 0 }
    } catch (_: ComposeTimeoutException) {
        // An emulator that types with the Mac's keys shows none.
    }

    fun place() = onNodeWithTag(tag).fetchSemanticsNode().boundsInRoot
    var last = place()
    var since = SystemClock.uptimeMillis()
    waitUntil("$tag stands still", timeoutMillis = 30_000) {
        val now = place()
        if (now != last) {
            last = now
            since = SystemClock.uptimeMillis()
        }
        SystemClock.uptimeMillis() - since >= STILL_MILLIS
    }
}

/** Longer than the keyboard's way up between two frames of a busy emulator. */
private const val STILL_MILLIS = 500L
