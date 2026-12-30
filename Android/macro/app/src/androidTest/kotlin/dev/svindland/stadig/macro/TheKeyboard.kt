package dev.svindland.stadig.macro

import android.view.inspector.WindowInspector
import androidx.compose.ui.platform.ViewRootForTest
import androidx.compose.ui.test.junit4.ComposeTestRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.core.view.WindowInsetsCompat
import androidx.test.platform.app.InstrumentationRegistry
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
    forTheTryExplaining(above) {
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

/** FOR THE TRY ONLY: the wait as it was, which says what there is when it gives up, and whether the keyboard comes when it's asked for again. */
private fun ComposeTestRule.forTheTryExplaining(
    above: String,
    condition: () -> Boolean,
) {
    val phone = InstrumentationRegistry.getInstrumentation()

    fun state(): String {
        val there = onNodeWithTag(above).fetchSemanticsNode()
        var said = ""
        runOnUiThread {
            val window = (there.root as ViewRootForTest).view.rootView
            val insets = window.rootWindowInsets
            val ime =
                android.view.WindowInsets.Type
                    .ime()
            said = "$above ${there.boundsInWindow} window ${window.height} keyboard ${insets.getInsets(ime).bottom} " +
                "visible ${insets.isVisible(
                    ime,
                )} in front ${window.hasWindowFocus()} on ${window.findFocus()?.javaClass?.simpleName}"
        }
        val asked = phone.uiAutomation.executeShellCommand("dumpsys input_method")
        val lines =
            android.os.ParcelFileDescriptor
                .AutoCloseInputStream(asked)
                .bufferedReader()
                .readLines()
        val telling =
            Regex(
                "mInputShown|mShowRequested|mHaveConnection|mBoundToMethod|mCurMethodId|mImeWindowVis|mIsInputViewShown|mServedView=",
            )
        return "$said phone's ${lines.filter { telling in it }.joinToString { it.trim().take(150) }.take(900)}"
    }
    try {
        waitUntil(READY_MILLIS, condition)
    } catch (late: androidx.compose.ui.test.ComposeTimeoutException) {
        val first = state()
        val root = (onNodeWithTag(above).fetchSemanticsNode().root as ViewRootForTest).view
        runOnUiThread {
            androidx.core.view
                .SoftwareKeyboardControllerCompat(root.rootView.findFocus() ?: root)
                .show()
        }
        val again = runCatching { waitUntil(5_000, condition) }.isSuccess
        throw AssertionError("READ in vain: $first | ASKED AGAIN $again: ${state()}", late)
    }
}
