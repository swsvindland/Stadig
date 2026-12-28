package dev.svindland.stadig.lift

import android.content.Intent
import android.os.SystemClock
import android.view.View
import android.view.WindowInsets.Type
import android.view.WindowManager
import android.view.WindowManager.LayoutParams
import android.view.inspector.WindowInspector
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.test.core.app.ActivityScenario
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.fail
import org.junit.Rule
import org.junit.Test

/** FOR THE TRY ONLY: whether Android slides Stadig Lift's own windows as the keyboard comes up. Always red: it says what it saw. */
class WindowSlideTryTest {
    @get:Rule
    val rule = createEmptyComposeRule()

    @Test
    fun thePageAsItIs() = slides("logger.load.entry", null, "set")

    @Test
    fun thePageWithAdjustNothing() = slides("logger.load.entry", LayoutParams.SOFT_INPUT_ADJUST_NOTHING, "set")

    @Test
    fun aSheetAsItIs() = slides("editSet.load.entry", null, "rest", "-sessionSheet", "edit")

    @Test
    fun aSheetWithAdjustNothing() =
        slides("editSet.load.entry", LayoutParams.SOFT_INPUT_ADJUST_NOTHING, "rest", "-sessionSheet", "edit")

    @Suppress("DEPRECATION")
    @Test
    fun aSheetWithAdjustResize() =
        slides("editSet.load.entry", LayoutParams.SOFT_INPUT_ADJUST_RESIZE, "rest", "-sessionSheet", "edit")

    /** The window that a tap goes to: the sheet's when there's one. */
    private fun inFront(): View = WindowInspector.getGlobalWindowViews().last { it.hasWindowFocus() }

    private fun slides(
        field: String,
        mode: Int?,
        vararg at: String,
    ) {
        val args = arrayOf("-uiTesting", "-skipOnboarding", "-startSession", "-sessionAt", *at)
        val app = InstrumentationRegistry.getInstrumentation().targetContext
        val intent = Intent(app, MainActivity::class.java).putExtra("args", args)
        ActivityScenario.launch<MainActivity>(intent).use { scenario ->
            rule.waitUntil("$field is there", 30_000) { rule.onAllNodesWithTag(field).fetchSemanticsNodes().isNotEmpty() }
            rule.letADoubleTapPass()
            SystemClock.sleep(1_000)
            var slide: WindowSlide? = null
            scenario.onActivity { activity ->
                val window = inFront()
                if (mode != null) {
                    val asks = window.layoutParams as LayoutParams
                    asks.softInputMode = mode
                    activity.getSystemService(WindowManager::class.java).updateViewLayout(window, asks)
                }
                slide = WindowSlide(window).also { it.follow() }
            }
            rule.onNodeWithTag(field).performClick()
            scenario.onActivity { inFront().windowInsetsController?.show(Type.ime()) }
            val end = SystemClock.uptimeMillis() + 15_000
            var last = ""
            var since = SystemClock.uptimeMillis()
            while (SystemClock.uptimeMillis() < end && SystemClock.uptimeMillis() - since < 2_000) {
                SystemClock.sleep(50)
                scenario.onActivity {
                    val now = checkNotNull(slide).now()
                    if (now != last || ":0:" in now) since = SystemClock.uptimeMillis()
                    last = now
                }
            }
            var said = ""
            scenario.onActivity { said = checkNotNull(slide).said() }
            fail("SLIDE $said")
        }
    }
}
