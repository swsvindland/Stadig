package dev.svindland.stadig.lift

import android.os.SystemClock
import android.view.View
import android.view.ViewTreeObserver
import android.view.WindowInsets.Type
import android.view.WindowManager.LayoutParams
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.layout.boundsInWindow
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.dp
import androidx.test.core.app.ActivityScenario
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkTab
import dev.svindland.stadig.design.InkTabBar
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.design.keyboardIsUp
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import dev.svindland.stadig.design.R as DesignR

/**
 * The tab bar as the keyboard comes and goes, hidden for it as the apps hide it, over a page with a field at its foot. The keyboard is
 * the emulator's own and so is the clock (a Compose test's stands apart from the keyboard's), and what counts is where the foot is on
 * each frame that's drawn: at rest until the keyboard has come as far, and then on top of it, so that it moves only as that does.
 */
class InkTabBarKeyboardTest {
    private var scenario: ActivityScenario<ComponentActivity>? = null
    private val focus = FocusRequester()
    private val tabs =
        listOf(
            InkTab("Today", DesignR.drawable.ic_book, "tab.today"),
            InkTab("Log", DesignR.drawable.ic_pencil, "tab.log"),
        )

    /** Where the page's foot is, and the window's as the keyboard leaves it, in the window's pixels. */
    @Volatile private var foot = 0f

    @Volatile private var left = 0f

    /** Both, on each frame since [moves] was last asked. */
    private val frames = mutableListOf<Pair<Float, Float>>()

    @After
    fun close() {
        scenario?.close()
    }

    /** With [message], what couldn't be saved is under it all, and keeps clear of the bar and the keyboard as the root has it do. */
    private fun host(message: Boolean) {
        val launched = ActivityScenario.launch(ComponentActivity::class.java).also { scenario = it }
        launched.onActivity { activity ->
            activity.enableEdgeToEdge()
            // What the apps' manifests say, or Android slides the whole window up too.
            @Suppress("DEPRECATION")
            activity.window.setSoftInputMode(LayoutParams.SOFT_INPUT_ADJUST_RESIZE)
            activity.setContent {
                StadigTheme(accent = Ink.macro) {
                    val bottom = WindowInsets.safeDrawing.only(WindowInsetsSides.Bottom)
                    Box(Modifier.fillMaxSize().imePadding().onGloballyPositioned { left = it.boundsInWindow().bottom })
                    Column(Modifier.fillMaxSize()) {
                        InkTabBar(
                            tabs,
                            selected = 1,
                            onSelect = {},
                            visible = !keyboardIsUp(),
                            Modifier.weight(1f).consumeWindowInsets(if (message) bottom else WindowInsets()),
                        ) { Page() }
                        val tall = with(LocalDensity.current) { MESSAGE.toDp() }
                        if (message) Box(Modifier.windowInsetsPadding(bottom).fillMaxWidth().height(tall))
                    }
                }
            }
            // A frame's place is known once it has been drawn: layout can still change as drawing begins.
            val window = activity.window.decorView
            window.viewTreeObserver.addOnDrawListener(
                ViewTreeObserver.OnDrawListener { window.handler.postAtFrontOfQueue { frames += foot to left } },
            )
        }
        settle(up = false)
        moves()
    }

    @Composable
    private fun Page() {
        Box(Modifier.fillMaxSize().safeDrawingPadding(), contentAlignment = Alignment.BottomCenter) {
            BasicTextField(
                value = "",
                onValueChange = {},
                modifier =
                    Modifier
                        .fillMaxWidth()
                        .height(48.dp)
                        .focusRequester(focus)
                        .onGloballyPositioned { foot = it.boundsInWindow().bottom },
            )
        }
    }

    /** The keyboard's height; 0 while it's away. */
    private fun keyboard(): Int {
        var pixels = 0
        scenario?.onActivity {
            pixels = it.window.decorView.rootWindowInsets
                ?.getInsets(Type.ime())
                ?.bottom ?: 0
        }
        return pixels
    }

    /** Waits until the keyboard is up, or away, and the foot has stood still for longer than any two frames are apart. */
    private fun settle(up: Boolean) {
        val end = SystemClock.uptimeMillis() + 30_000
        var last = foot
        var since = SystemClock.uptimeMillis()
        while (SystemClock.uptimeMillis() - since < 700 || (keyboard() > 0) != up) {
            assertTrue("The keyboard is ${keyboard()} and the foot at $foot", SystemClock.uptimeMillis() < end)
            SystemClock.sleep(20)
            if (foot != last) {
                last = foot
                since = SystemClock.uptimeMillis()
            }
        }
    }

    /** Where the two were drawn since the last time, one place after another. */
    private fun moves(): List<Pair<Float, Float>> {
        val seen = mutableListOf<Pair<Float, Float>>()
        scenario?.onActivity {
            for (place in frames) if (seen.lastOrNull() != place) seen += place
            frames.clear()
        }
        return seen
    }

    private fun window(use: (View) -> Unit) = scenario?.onActivity { use(it.window.decorView) }

    private fun movesWithTheKeyboard(message: Boolean) {
        host(message)
        val rest = foot
        val under = if (message) MESSAGE else 0
        for (up in listOf(true, false)) {
            if (up) scenario?.onActivity { focus.requestFocus() }
            window { it.windowInsetsController?.run { if (up) show(Type.ime()) else hide(Type.ime()) } }
            settle(up)
            val moves = moves()
            assertEquals("Whether it's over the keyboard: $moves", up, foot < rest)
            assertEquals(
                "The foot, and the keyboard",
                moves.map { (_, left) -> minOf(rest, left - under) to left },
                moves,
            )
        }
    }

    @Test
    fun thePageMovesOnlyAsTheKeyboardDoes() = movesWithTheKeyboard(message = false)

    @Test
    fun soItDoesWithAMessageUnderTheBar() = movesWithTheKeyboard(message = true)

    private companion object {
        /** The message's height, in pixels. */
        const val MESSAGE = 48
    }
}
