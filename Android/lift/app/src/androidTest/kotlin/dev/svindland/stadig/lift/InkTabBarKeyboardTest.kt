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
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.ime
import androidx.compose.foundation.layout.imeAnimationSource
import androidx.compose.foundation.layout.imeAnimationTarget
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.layout.boundsInWindow
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInWindow
import androidx.compose.ui.node.RootForTest
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getAllSemanticsNodes
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.unit.dp
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsAnimationCompat
import androidx.core.view.WindowInsetsCompat
import androidx.navigation3.runtime.NavEntry
import androidx.navigation3.ui.NavDisplay
import androidx.test.core.app.ActivityScenario
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkTab
import dev.svindland.stadig.design.InkTabBar
import dev.svindland.stadig.design.MessageButton
import dev.svindland.stadig.design.RootPage
import dev.svindland.stadig.design.RootProblem
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.design.TabPage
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
    /**
     * A frame as it was drawn: the page's foot, the window's as the keyboard leaves it, both in its pixels, whether the tabs are there,
     * where the bars begin when they have a row, and the foot of a page over the tabs while there is one.
     */
    private data class Drawn(
        val foot: Float,
        val left: Float,
        val tabs: Boolean,
        val bars: Float,
        val over: Float?,
    )

    private var scenario: ActivityScenario<ComponentActivity>? = null
    private val focus = FocusRequester()
    private val tabs =
        listOf(
            InkTab("Today", DesignR.drawable.ic_book, "tab.today"),
            InkTab("Log", DesignR.drawable.ic_pencil, "tab.log"),
        )
    private var atRoot by mutableStateOf(true)

    /** With a row over the tabs, and the page the tab's own, in a stack that has others over it. */
    private var withARow = false
    private var rowHeight by mutableStateOf(52.dp)
    private var bars = 0f
    private val stack = mutableStateListOf(TAB)

    @Volatile private var over: Float? = null
    private var foot = 0f
    private var left = 0f

    /** What the message under the page takes, in pixels. */
    private var under = 0
    private val frames = mutableListOf<Drawn>()

    /** FOR THE TRY ONLY: what Android told of the keyboard, and what Compose makes of it, for the message of a wait that ran out. */
    private val heard = mutableListOf<String>()
    private var composes = { "" }

    private fun View.listen() {
        val ime = WindowInsetsCompat.Type.ime()
        ViewCompat.setOnApplyWindowInsetsListener(this) { view, insets ->
            heard += "a${insets.getInsets(ime).bottom}"
            ViewCompat.onApplyWindowInsets(view, insets)
        }
        ViewCompat.setWindowInsetsAnimationCallback(
            this,
            object : WindowInsetsAnimationCompat.Callback(DISPATCH_MODE_CONTINUE_ON_SUBTREE) {
                private fun WindowInsetsAnimationCompat.name() = "$typeMask/${System.identityHashCode(this) % 97}"

                override fun onPrepare(animation: WindowInsetsAnimationCompat) {
                    heard += "p${animation.name()}"
                }

                override fun onStart(
                    animation: WindowInsetsAnimationCompat,
                    bounds: WindowInsetsAnimationCompat.BoundsCompat,
                ): WindowInsetsAnimationCompat.BoundsCompat {
                    heard += "s${animation.name()}:${bounds.lowerBound.bottom}-${bounds.upperBound.bottom}"
                    return bounds
                }

                override fun onProgress(
                    insets: WindowInsetsCompat,
                    runningAnimations: List<WindowInsetsAnimationCompat>,
                ): WindowInsetsCompat {
                    if (heard.lastOrNull()?.startsWith(">") == true) heard.removeAt(heard.lastIndex)
                    heard += ">${insets.getInsets(ime).bottom}"
                    return insets
                }

                override fun onEnd(animation: WindowInsetsAnimationCompat) {
                    heard += "e${animation.name()}"
                }
            },
        )
    }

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
                    Reads()
                    Box(Modifier.fillMaxSize().imePadding().onGloballyPositioned { left = it.boundsInWindow().bottom })
                    RootPage(problem.takeIf { message }, undo = null) { problemHeight ->
                        under = problemHeight
                        if (withARow) {
                            val row = @Composable { Row() }
                            InkTabBar(tabs, selected = 1, onSelect = {}, atRoot && stack.size == 1, row = row) {
                                NavDisplay(stack, onBack = {}) { key ->
                                    NavEntry(key) { if (key == TAB) TabPage { Page() } else PageOver() }
                                }
                            }
                        } else {
                            InkTabBar(tabs, selected = 1, onSelect = {}, atRoot) { Page() }
                        }
                    }
                }
            }
            activity.findViewById<View>(android.R.id.content).listen()
            // A frame's place is known once it has been drawn: layout can still change as drawing begins.
            val window = activity.window.decorView
            val compose = checkNotNull(window.compose())
            window.viewTreeObserver.addOnDrawListener(
                ViewTreeObserver.OnDrawListener {
                    window.handler.postAtFrontOfQueue { frames += Drawn(foot, left, compose.showsTabs(), bars, over) }
                },
            )
        }
        settle(up = false)
        moves()
    }

    @OptIn(ExperimentalLayoutApi::class)
    @Composable
    private fun Reads() {
        val (now, from, to) = listOf(WindowInsets.ime, WindowInsets.imeAnimationSource, WindowInsets.imeAnimationTarget)
        val density = LocalDensity.current
        composes = { "${now.getBottom(density)} of ${from.getBottom(density)}-${to.getBottom(density)}" }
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
    private fun Row() {
        Box(Modifier.fillMaxWidth().height(rowHeight).onGloballyPositioned { bars = it.positionInWindow().y })
    }

    @Composable
    private fun PageOver() {
        DisposableEffect(Unit) { onDispose { over = null } }
        Box(
            Modifier.fillMaxSize().safeDrawingPadding().onGloballyPositioned {
                over =
                    it.positionInWindow().y + it.size.height
            },
        )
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

    /** What the phone's own bar takes at the foot, which a page keeps clear of: nothing on some phones. */
    private fun systemBar(): Int {
        var pixels = 0
        scenario?.onActivity {
            val insets = it.window.decorView.rootWindowInsets
            pixels = insets?.getInsets(Type.navigationBars())?.bottom ?: 0
        }
        return pixels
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
                "KB $height, at $left, foot $foot, has ${composes()}, ${heard.takeLast(14).joinToString(" ")}, " +
                    frames.takeLast(3).joinToString(" ") { "${it.foot.toInt()}/${it.left.toInt()}/${it.tabs}" },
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
                val off = moves.withIndex().filter { (_, it) -> it.foot != minOf(rest, it.left - under) }
                assertTrue(
                    "Foot, rest $rest, under $under, up $up, ${off.size} of ${moves.size}: " +
                        off.take(5).joinToString(" ") { (at, it) -> "$at:${it.foot.toInt()}/${it.left.toInt()}/${it.tabs}" } +
                        ", ${heard.takeLast(8).joinToString(" ")}",
                    off.isEmpty(),
                )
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

    /** The row goes and comes back with the tabs, and the page has the room of both. */
    @Test
    fun soItDoesWithARowOverTheTabs() {
        withARow = true
        for (message in listOf(false, true)) {
            host(message)
            movesWithTheKeyboard()
            scenario?.close()
        }
    }

    /** No keyboard here, but the phone's clock all the same: a page that hears of the row a frame late is drawn with its foot under it. */
    @Test
    fun aRowThatComesOrGrowsMovesThePageInTheSameFrame() {
        withARow = true
        host(message = false)
        for (height in listOf(0.dp, 52.dp, 90.dp, 52.dp)) {
            val before = foot
            scenario?.onActivity { rowHeight = height }
            settle(up = false)
            val moves = moves()
            assertTrue("The page moved: $moves", foot != before)
            assertEquals("The foot, with a row of $height", moves.map { it.copy(foot = it.bars) }, moves)
        }
    }

    /** `TabPagesTest` goes by a held clock, which has a layout settled before it's drawn. Here each frame is as a person gets it. */
    @Test
    fun aPageOpensAndClosesOverTheTabsAndNeitherMoves() {
        withARow = true
        host(message = false)
        val rest = foot
        for (open in listOf(true, false)) {
            scenario?.onActivity { if (open) stack += "over" else stack.removeAt(1) }
            val end = SystemClock.uptimeMillis() + 10_000
            // As the display has it: the page that goes is there until its motion is over.
            while ((over != null) != open) assertTrue("It's done", SystemClock.uptimeMillis() < end)
            settle(up = false)
            val moves = moves()
            assertEquals("The tab's page, opening: $open", listOf(rest), moves.map { it.foot }.distinct())
            assertEquals("The one over it", listOf(left - systemBar()), moves.mapNotNull { it.over }.distinct())
            assertEquals("The tabs", !open, moves.last().tabs)
        }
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

    private companion object {
        const val TAB = "tab"
    }
}
