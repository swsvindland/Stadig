package dev.svindland.stadig.lift

import android.app.Activity
import android.content.res.Configuration
import android.os.SystemClock
import android.view.WindowInsets
import androidx.compose.ui.test.ComposeTimeoutException
import androidx.compose.ui.test.junit4.ComposeTestRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.test.core.app.ActivityScenario
import androidx.test.platform.app.InstrumentationRegistry

/** How far up the window the keyboard reaches, in pixels: 0 while it's away. */
internal fun keyboardHeight(scenario: ActivityScenario<out Activity>): Int {
    var pixels = 0
    scenario.onActivity {
        val insets = it.window.decorView.rootWindowInsets
        pixels = insets?.getInsets(WindowInsets.Type.ime())?.bottom ?: 0
    }
    return pixels
}

/**
 * Waits for the keyboard a field has just asked for, and then for [tag] to have come to rest over it, as a person who has typed
 * sees it. It comes some time after the field takes the focus and the dock rises with it, so a tap aimed at once lands where
 * the button was.
 */
internal fun ComposeTestRule.waitForTheKeyboard(
    scenario: ActivityScenario<out Activity>,
    tag: String,
) {
    try {
        waitUntil("The keyboard comes", timeoutMillis = 10_000) { keyboardHeight(scenario) > 0 }
    } catch (never: ComposeTimeoutException) {
        // An emulator that types with the Mac's keys shows none. On any other the test would go on without what it's about.
        if (!hasKeys()) throw never
    }
    waitToStandStill(tag)
}

/** Waits for [tag] to have come to rest, as after the keyboard has come or gone. */
internal fun ComposeTestRule.waitToStandStill(tag: String) {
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

/** Whether the device has keys of its own to type with. */
private fun hasKeys(): Boolean {
    val context = InstrumentationRegistry.getInstrumentation().targetContext
    return context.resources.configuration.keyboard != Configuration.KEYBOARD_NOKEYS
}

/** Longer than the keyboard's way up between two frames of a busy emulator. */
private const val STILL_MILLIS = 500L
