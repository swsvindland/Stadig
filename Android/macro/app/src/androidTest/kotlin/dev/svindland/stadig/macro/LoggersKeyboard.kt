package dev.svindland.stadig.macro

import android.os.ParcelFileDescriptor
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
fun ComposeTestRule.loggerStandsOnTheKeyboard(): Boolean {
    val sheet = onAllNodesWithTag("logger").fetchSemanticsNodes().singleOrNull() ?: return false
    val window = (sheet.root as ViewRootForTest).view.rootView
    var keyboard = 0
    runOnUiThread {
        keyboard =
            WindowInsetsCompat
                .toWindowInsetsCompat(window.rootWindowInsets)
                .getInsets(WindowInsetsCompat.Type.ime())
                .bottom
    }
    return keyboard > 0 && sheet.boundsInWindow.bottom.roundToInt() == window.height - keyboard && isKeyboardUp()
}
