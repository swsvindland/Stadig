package dev.svindland.stadig.lift

import android.os.SystemClock
import android.view.View
import android.view.ViewGroup
import android.view.ViewTreeObserver
import android.view.WindowInsets.Type
import android.view.WindowManager.LayoutParams
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.layout.boundsInWindow
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.node.RootForTest
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getAllSemanticsNodes
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.unit.dp
import androidx.test.core.app.ActivityScenario
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkTab
import dev.svindland.stadig.design.InkTabBar
import dev.svindland.stadig.design.MessageButton
import dev.svindland.stadig.design.RootPage
import dev.svindland.stadig.design.RootProblem
import dev.svindland.stadig.design.StadigTheme
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import dev.svindland.stadig.design.R as DesignR

/**
 * The tab bar as the keyboard comes and goes over a page with a field at its foot. The keyboard is the emulator's own and so is the
 * clock (a Compose test's stands apart from the keyboard's), and what counts is where the foot is on each frame that's drawn: at rest
 * until the keyboard has come as far, and then on top of it, so that it moves only as that does.
 */
class InkTabBarKeyboardTest {
    /** A frame as it was drawn: the page's foot, the window's as the keyboard leaves it, both in its pixels, and whether the tabs are there. */
    private data class Drawn(
        val foot: Float,
        val left: Float,
        val tabs: Boolean,
    )

    private var scenario: ActivityScenario<ComponentActivity>? = null
    private val focus = FocusRequester()
    private val tabs =
        listOf(
            InkTab("Today", DesignR.drawable.ic_book, "tab.today"),
            InkTab("Log", DesignR.drawable.ic_pencil, "tab.log"),
        )
    private var atRoot by mutableStateOf(true)
    private var foot = 0f
    private var left = 0f

    /** What the message under the page takes, in pixels. */
    private var under = 0
    private val frames = mutableListOf<Drawn>()

    @After
    fun close() {
        scenario?.close()
    }

    /** With [message], what couldn't be saved is under it all. */
    private fun host(message: Boolean) {
        val launched = ActivityScenario.launch(ComponentActivity::class.java).also { scenario = it }
        launched.onActivity { activity ->
            activity.enableEdgeToEdge()
            // What the apps' manifests say, or Android slides the whole window up too.
            @Suppress("DEPRECATION")
            activity.window.setSoftInputMode(LayoutParams.SOFT_INPUT_ADJUST_RESIZE)
            val nothing = MessageButton("Dismiss", "problem.dismiss") {}
            val problem =
                RootProblem(Unit, "That wasn't saved.", "problem", nothing, nothing.copy(testTag = "problem.again"))
            activity.setContent {
                StadigTheme(accent = Ink.macro) {
                    Box(Modifier.fillMaxSize().imePadding().onGloballyPositioned { left = it.boundsInWindow().bottom })
                    RootPage(problem.takeIf { message }, undo = null) { problemHeight ->
                        under = problemHeight
                        InkTabBar(tabs, selected = 1, onSelect = {}, atRoot) { Page() }
                    }
                }
            }
            // A frame's place is known once it has been drawn: layout can still change as drawing begins.
            val window = activity.window.decorView
            val compose = checkNotNull(window.compose())
            window.viewTreeObserver.addOnDrawListener(
                ViewTreeObserver.OnDrawListener {
                    window.handler.postAtFrontOfQueue { frames += Drawn(foot, left, compose.showsTabs()) }
                },
            )
        }
        settle(up = false)
        moves()
    }

    private fun View.compose(): RootForTest? =
        this as? RootForTest
            ?: (this as? ViewGroup)?.let { group ->
                (0 until group.childCount).firstNotNullOfOrNull { group.getChildAt(it).compose() }
            }

    private fun RootForTest.showsTabs() =
        semanticsOwner
            .getAllSemanticsNodes(mergingEnabled = true)
            .any { it.config.getOrNull(SemanticsProperties.TestTag) == "tab.today" }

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

    /** The keyboard's height, 0 while it's away, and whether it's drawn as far as that: Android says where it will be as it sets off. */
    private fun keyboard(): Pair<Int, Boolean> {
        var pixels = 0
        var there = false
        scenario?.onActivity {
            val window = it.window.decorView
            pixels = window.rootWindowInsets?.getInsets(Type.ime())?.bottom ?: 0
            there = left == (window.height - pixels).toFloat()
        }
        return pixels to there
    }

    /** Waits until the keyboard is drawn all the way up, or away, and has stood still for longer than any two frames are apart. */
    private fun settle(up: Boolean) {
        val end = SystemClock.uptimeMillis() + 30_000
        var last = foot to left
        var since = SystemClock.uptimeMillis()
        while (true) {
            val (height, there) = keyboard()
            if ((height > 0) != up || !there || last != foot to left) {
                last = foot to left
                since = SystemClock.uptimeMillis()
            }
            if (SystemClock.uptimeMillis() - since >= 700) return
            assertTrue(
                "The keyboard is $height, drawn at $left, and the foot at $foot",
                SystemClock.uptimeMillis() < end,
            )
            SystemClock.sleep(20)
        }
    }

    /** What was drawn since the last time, each change of it. */
    private fun moves(): List<Drawn> {
        val seen = mutableListOf<Drawn>()
        scenario?.onActivity {
            for (frame in frames) if (seen.lastOrNull() != frame) seen += frame
            frames.clear()
        }
        return seen
    }

    /** Brings the keyboard [up], or sends it away, and gives what was drawn meanwhile. */
    private fun type(up: Boolean): List<Drawn> {
        if (up) scenario?.onActivity { focus.requestFocus() }
        scenario?.onActivity { activity ->
            activity.window.decorView.windowInsetsController
                ?.run { if (up) show(Type.ime()) else hide(Type.ime()) }
        }
        settle(up)
        return moves()
    }

    /** Up and away, until the keyboard has been caught partway both times: on a busy Mac it can be there from one frame to the next. */
    private fun movesWithTheKeyboard() {
        val rest = foot
        val partway = mutableSetOf<Boolean>()
        var rounds = 0
        while (partway.size < 2) {
            assertTrue("The keyboard was only ever drawn up or away", rounds++ < 10)
            for (up in listOf(true, false)) {
                val moves = type(up)
                assertEquals("Whether it's over the keyboard: $moves", up, foot < rest)
                assertEquals("The foot", moves.map { it.copy(foot = minOf(rest, it.left - under)) }, moves)
                assertEquals("Whether the tabs are there, with the keyboard up: $up", atRoot && !up, moves.last().tabs)
                if (!atRoot) assertTrue("The tabs came up on a pushed page: $moves", moves.none { it.tabs })
                val ends = listOf(moves.first().left, moves.last().left)
                if (moves.count { it.left > ends.min() && it.left < ends.max() } >= 3) partway += up
            }
        }
    }

    @Test
    fun thePageMovesOnlyAsTheKeyboardDoes() {
        host(message = false)
        movesWithTheKeyboard()
    }

    @Test
    fun soItDoesWithAMessageUnderTheBar() {
        host(message = true)
        assertTrue("The message has a height", under > 0)
        movesWithTheKeyboard()
    }

    @Test
    fun soItDoesOnAPushedPageWhichHasNoTabs() {
        atRoot = false
        host(message = false)
        movesWithTheKeyboard()
    }

    /** Pushed, or gone back from, with the keyboard up: the page stays on top of it, and the tabs are the root's alone. */
    @Test
    fun aPagePushedOverTheKeyboardHasNoTabsUnderIt() {
        host(message = false)
        val rest = foot
        type(up = true)
        val over = foot
        scenario?.onActivity { atRoot = false }
        settle(up = true)
        assertEquals("Pushed", listOf(over to false), moves().map { it.foot to it.tabs }.distinct())
        val away = type(up = false)
        assertTrue("The tabs came up on a pushed page: $away", away.none { it.tabs })
        assertTrue("It has the tabs' room: $foot is under $rest", foot > rest)
        type(up = true)
        scenario?.onActivity { atRoot = true }
        settle(up = true)
        assertEquals("Gone back from", listOf(over to false), moves().map { it.foot to it.tabs }.distinct())
        assertTrue("The tabs are back with the keyboard away", type(up = false).last().tabs)
        assertEquals(rest, foot)
    }
}
