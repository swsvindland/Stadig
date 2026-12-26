package dev.svindland.stadig.lift

import android.content.res.Configuration
import android.os.ParcelFileDescriptor
import android.view.View
import android.view.WindowInsets.Type
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.text.BasicText
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextReplacement
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkDialog
import dev.svindland.stadig.design.InkTextField
import dev.svindland.stadig.design.StadigTheme
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Rule
import org.junit.Test

/** The dialog of both apps, from `:design`, with the phone's own touches. */
class InkDialogTest {
    @get:Rule
    val rule = createComposeRule()

    private var closed = 0

    private fun show() {
        rule.setContent {
            StadigTheme(accent = Ink.lift) {
                InkDialog("dialog", onDismiss = {
                    closed += 1
                }) { BasicText("A few words, of a dialog that's wider than any phone. ".repeat(3)) }
            }
        }
        rule.waitForIdle()
    }

    private fun shell(command: String) {
        val output = InstrumentationRegistry.getInstrumentation().uiAutomation.executeShellCommand(command)
        ParcelFileDescriptor.AutoCloseInputStream(output).use { val _ = it.readBytes() }
        rule.waitForIdle()
    }

    /** What's typed in it would go with it. */
    @Test
    fun onlyBackClosesItFromOutside() {
        show()
        val screen =
            InstrumentationRegistry
                .getInstrumentation()
                .targetContext.resources.displayMetrics
        shell("input tap ${screen.widthPixels / 2} ${screen.heightPixels / 6}")
        assertEquals("By a tap over it", 0, closed)
        shell("input keyevent 4")
        rule.waitUntil("Back closes it", timeoutMillis = 5_000) { closed == 1 }
    }

    /** What there's no room for over the keyboard scrolls there, and none of it goes under the clock. */
    @Test
    fun itsFootIsReachedOverTheKeyboard() {
        lateinit var view: View
        rule.setContent {
            StadigTheme(accent = Ink.lift) {
                InkDialog("dialog", onDismiss = {}) {
                    view = LocalView.current
                    InkTextField("", {}, "Steps", invalid = false, KeyboardType.Decimal, testTag = "field")
                    Spacer(Modifier.height(500.dp))
                    BasicText("The foot", Modifier.testTag("foot"))
                }
            }
        }
        rule.onNodeWithTag("field").performTextReplacement("5")
        val keys = view.resources.configuration.keyboard
        assumeTrue("The phone has keys, and shows none", keys == Configuration.KEYBOARD_NOKEYS)
        rule.waitUntil("The keyboard comes", 10_000) { view.rootWindowInsets.getInsets(Type.ime()).bottom > 0 }
        rule.waitForIdle()
        val dialog = rule.onNodeWithTag("dialog").fetchSemanticsNode().boundsInWindow
        assertTrue("Under the clock: $dialog", dialog.top >= view.rootWindowInsets.getInsets(Type.statusBars()).top)
        val keyboard = view.rootView.height - view.rootWindowInsets.getInsets(Type.ime()).bottom
        rule.onNodeWithTag("foot").performScrollTo()
        val foot = rule.onNodeWithTag("foot").fetchSemanticsNode()
        assertEquals("All of it", foot.size.height.toFloat(), foot.boundsInWindow.height, 1f)
        assertTrue("${foot.boundsInWindow}, and the keyboard is at $keyboard", foot.boundsInWindow.bottom <= keyboard)
    }

    @Test
    fun aNarrowPhoneShowsThePageBesideIt() {
        show()
        val wide =
            rule
                .onNodeWithTag("dialog")
                .fetchSemanticsNode()
                .size.width
        val screen =
            InstrumentationRegistry
                .getInstrumentation()
                .targetContext.resources.displayMetrics.widthPixels
        val margins = with(rule.density) { 48.dp.roundToPx() }
        assertTrue("$wide of $screen", wide <= screen - margins)
    }
}
