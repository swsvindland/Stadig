package dev.svindland.stadig.macro

import android.os.ParcelFileDescriptor
import android.view.View
import androidx.compose.ui.platform.ViewRootForTest
import androidx.compose.ui.test.junit4.ComposeTestRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.core.view.WindowInsetsCompat
import androidx.test.platform.app.InstrumentationRegistry
import kotlin.math.roundToInt

/** By the phone's own word, for whichever window has it: the sheet is a window of its own, whose room isn't the activity's to ask for. */
fun isKeyboardUp(): Boolean {
    val said = InstrumentationRegistry.getInstrumentation().uiAutomation.executeShellCommand("dumpsys input_method")
    return ParcelFileDescriptor.AutoCloseInputStream(said).bufferedReader().use { "mInputShown=true" in it.readText() }
}

/**
 * Whether the logger stands on the keyboard, all the way up. While that's on its way, what's over and under the rows may go in among them,
 * and from under a tap, which is then for nothing. One that's up at first can be the last test's, before this sheet has heard of any.
 */
fun ComposeTestRule.loggerStandsOnTheKeyboard(): Boolean = heightOfTheLoggersKeyboard() > 0

/** How high that one is, in pixels, and 0 while the logger doesn't stand on it. One for numbers is lower than one for words. */
fun ComposeTestRule.heightOfTheLoggersKeyboard(): Int {
    val sheet = onAllNodesWithTag("logger").fetchSemanticsNodes().singleOrNull() ?: return 0
    val window = (sheet.root as ViewRootForTest).view.rootView
    val keyboard = atTheFootOf(window, WindowInsetsCompat.Type.ime())
    val isOnIt = sheet.boundsInWindow.bottom.roundToInt() == window.height - keyboard
    return if (keyboard > 0 && isOnIt && isKeyboardUp()) keyboard else 0
}

/** Whether the phone has a bar of its own at its foot, by what the logger's window hears: a line for the gestures, or three buttons. */
fun ComposeTestRule.hasABarUnderTheLogger(): Boolean {
    val sheet = onAllNodesWithTag("logger").fetchSemanticsNodes().single()
    return atTheFootOf((sheet.root as ViewRootForTest).view.rootView, WindowInsetsCompat.Type.navigationBars()) > 0
}

/** How much [what] has of a window's foot, in pixels. */
fun ComposeTestRule.atTheFootOf(
    window: View,
    what: Int,
): Int {
    var pixels = 0
    runOnUiThread { pixels = WindowInsetsCompat.toWindowInsetsCompat(window.rootWindowInsets).getInsets(what).bottom }
    return pixels
}
