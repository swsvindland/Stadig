package dev.svindland.stadig.lift

import android.os.ParcelFileDescriptor
import androidx.compose.foundation.text.BasicText
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.dp
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkDialog
import dev.svindland.stadig.design.StadigTheme
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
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
