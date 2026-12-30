package dev.svindland.stadig.macro

import android.os.SystemClock
import android.view.KeyEvent
import android.view.ViewConfiguration
import android.view.inspector.WindowInspector
import androidx.compose.ui.platform.ViewRootForTest
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.ComposeTimeoutException
import androidx.compose.ui.test.isFocused
import androidx.compose.ui.test.junit4.ComposeTestRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.core.view.WindowInsetsCompat
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.assertEquals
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

/**
 * Puts a keyboard with keys to work, as a person's first key does: nothing is in touch mode then, where no button takes the focus. As Stadig
 * Lift's tests do it.
 *
 * Each window that's up is told by itself. Android 17 tells it as the phone's own mode changes, and Android 12 not before it next comes to
 * the front: it would spend the test's first key on that, and give no button the focus until then.
 */
internal fun useTheKeys() {
    val phone = InstrumentationRegistry.getInstrumentation()
    phone.setInTouchMode(false)
    phone.runOnMainSync {
        WindowInspector.getGlobalWindowViews().filter { it.isInTouchMode }.forEach { window ->
            (window.findFocus() ?: window).requestFocusFromTouch()
        }
    }
}

/** One key, as somebody at a keyboard has it. Two of Enter in a double tap's time are one, and that's by the phone's clock and not the test's. */
internal fun ComposeTestRule.press(key: Int) {
    if (key == KeyEvent.KEYCODE_ENTER) SystemClock.sleep(ViewConfiguration.getDoubleTapTimeout().toLong())
    InstrumentationRegistry.getInstrumentation().sendKeyDownUpSync(key)
    waitForIdle()
}

/** What a keyboard's focus is on, by its tag. */
internal fun ComposeTestRule.focused(): String? =
    onAllNodes(isFocused())
        .fetchSemanticsNodes()
        .firstOrNull()
        ?.config
        ?.getOrNull(SemanticsProperties.TestTag)

/** Goes to the [place] a key at a time. */
internal fun ComposeTestRule.tabTo(place: String) {
    var keys = 0
    while (focused() != place && keys++ < 40) press(KeyEvent.KEYCODE_TAB)
    assertEquals(place, focused())
}

/** Until the [place] has a keyboard's focus. If it never does, this says what has. */
internal fun ComposeTestRule.waitForTheKeysOn(place: String) {
    try {
        waitUntil(timeoutMillis = READY_MILLIS) { focused() == place }
    } catch (late: ComposeTimeoutException) {
        val has = onAllNodes(isFocused()).fetchSemanticsNodes().map { it.config.toString() }
        throw AssertionError("$place hasn't the focus. What has: $has", late)
    }
}
