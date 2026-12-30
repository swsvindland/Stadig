package dev.svindland.stadig.lift

import android.content.pm.ActivityInfo
import android.content.res.Configuration
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.view.Choreographer
import android.view.View
import android.view.ViewGroup
import android.view.ViewTreeObserver
import androidx.activity.BackEventCompat
import androidx.activity.ComponentActivity
import androidx.activity.OnBackPressedDispatcher
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.requiredWidth
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.node.RootForTest
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getAllSemanticsNodes
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.click
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.graphics.Insets
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import androidx.navigation3.runtime.NavEntry
import androidx.navigation3.ui.NavDisplay
import androidx.test.core.app.ActivityScenario
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkDestination
import dev.svindland.stadig.design.InkNavigation
import dev.svindland.stadig.design.MessageButton
import dev.svindland.stadig.design.RootPage
import dev.svindland.stadig.design.RootProblem
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.design.TabPage
import dev.svindland.stadig.design.UndoMessage
import dev.svindland.stadig.design.resolve
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import dev.svindland.stadig.design.R as DesignR

/**
 * A page opening and closing over an app's tabs, which have a row over their bar, in the apps' own [NavDisplay] with its own motion. The
 * clock is held, and what counts is each frame that's drawn: how tall each page is, where it ends, and where the bars are, in pixels.
 */
class TabPagesTest {
    /** A page as a frame has it: its height, and where its foot is, in the page itself (a gesture shrinks it) and in the window. */
    private data class PageAt(
        val height: Int,
        val foot: Float,
        val inWindow: Float,
    )

    /** A frame as it was drawn. The bars' tops are null while they aren't there. */
    private data class Drawn(
        val pages: Map<String, PageAt>,
        val row: Float?,
        val tabs: Float?,
        val toast: Float?,
    ) {
        /** Where the bars begin: the row, or the tabs when there's none. */
        val bars get() = row ?: tabs
    }

    @get:Rule
    val rule = createEmptyComposeRule()

    private var scenario: ActivityScenario<ComponentActivity>? = null
    private lateinit var compose: RootForTest
    private val stack = mutableStateListOf(TODAY)

    /** What the row over the tabs says, null while there's none, and whether it's composed at all. */
    private var row by mutableStateOf<String?>(null)
    private var rowAsks = 0
    private var undo by mutableStateOf<UndoMessage?>(null)
    private var problem by mutableStateOf<RootProblem?>(null)
    private val taps = mutableListOf<String>()

    private val placed = mutableMapOf<String, LayoutCoordinates>()
    private val frames = mutableListOf<Drawn>()

    @After
    fun close() {
        rule.mainClock.autoAdvance = true
        scenario?.close()
    }

    private fun px(dp: Int) = with(rule.density) { dp.dp.roundToPx() }

    /** With [sides], the phone lies on its side and has the system's three buttons there and nothing at the foot. */
    private fun host(
        sides: Boolean = false,
        small: Boolean = false,
        rightToLeft: Boolean = false,
    ) {
        val launched = ActivityScenario.launch(ComponentActivity::class.java).also { scenario = it }
        if (sides) lieOnItsSide(launched)
        launched.onActivity { activity ->
            activity.enableEdgeToEdge()
            val content = activity.findViewById<View>(android.R.id.content)
            ViewCompat.setOnApplyWindowInsetsListener(content) { _, insets ->
                val bar = if (sides) Insets.of(0, 0, px(BAR), 0) else Insets.of(0, 0, 0, px(BAR))
                WindowInsetsCompat.Builder(insets).setInsets(WindowInsetsCompat.Type.navigationBars(), bar).build()
            }
            activity.setContent {
                val base = LocalDensity.current
                val direction = if (rightToLeft) LayoutDirection.Rtl else LayoutDirection.Ltr
                CompositionLocalProvider(
                    LocalDensity provides Density(base.density, if (small) 2f else base.fontScale),
                    LocalLayoutDirection provides direction,
                ) {
                    StadigTheme(accent = Ink.lift) { App(if (small) Modifier.requiredWidth(320.dp) else Modifier) }
                }
            }
            // A frame's places are known once it has been drawn: layout can still change as drawing begins.
            val window = activity.window.decorView
            compose = checkNotNull(window.compose())
            window.viewTreeObserver.addOnDrawListener(
                ViewTreeObserver.OnDrawListener { window.handler.postAtFrontOfQueue { frames += drawn() } },
            )
            ViewCompat.requestApplyInsets(content)
        }
        rule.waitForIdle()
        rule.mainClock.autoAdvance = false
        settle()
    }

    private fun View.compose(): RootForTest? =
        this as? RootForTest
            ?: (this as? ViewGroup)?.let { group ->
                (0 until group.childCount).firstNotNullOfOrNull { group.getChildAt(it).compose() }
            }

    private fun lieOnItsSide(launched: ActivityScenario<ComponentActivity>) {
        launched.onActivity { it.requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_LANDSCAPE }
        val end = SystemClock.uptimeMillis() + 15_000
        var lies = false
        while (!lies) {
            assertTrue("It lies on its side", SystemClock.uptimeMillis() < end)
            launched.onActivity {
                lies = it.resources.configuration.orientation == Configuration.ORIENTATION_LANDSCAPE
            }
        }
    }

    @Composable
    private fun App(modifier: Modifier) {
        RootPage(problem, undo, modifier) {
            InkNavigation(
                TABS,
                selected = if (stack.first() == PLAN) 1 else 0,
                onSelect = { taps += TABS[it].label },
                atRoot = stack.size == 1,
                covered = stack.size > 1,
                row = { Row() },
            ) {
                NavDisplay(stack, Modifier.fillMaxSize(), onBack = { stack.removeAt(stack.lastIndex) }) { key ->
                    NavEntry(key) { if (key in listOf(TODAY, PLAN)) TabPage { Page(key) } else Page(key) }
                }
            }
        }
    }

    @Composable
    private fun Row() {
        DisposableEffect(Unit) {
            rowAsks++
            onDispose { rowAsks-- }
        }
        val words = row ?: return
        Box(
            Modifier
                .testTag("row")
                .keep("row")
                .fillMaxWidth()
                .heightIn(min = 52.dp)
                .clickable { taps += "row" },
            contentAlignment = Alignment.CenterStart,
        ) { BasicText(words, Modifier.testTag("row.words"), style = TextStyle(fontSize = 15.sp)) }
    }

    /** It keeps clear of what it's told of, as the apps' do, and has a button as its foot. */
    @Composable
    private fun Page(name: String) {
        Box(
            Modifier
                .fillMaxSize()
                .background(Ink.ground.resolve())
                .keep(name)
                .clickable { taps += name }
                .safeDrawingPadding(),
        ) {
            Box(
                Modifier
                    .align(Alignment.BottomCenter)
                    .testTag("$name.foot")
                    .keep("$name.foot")
                    .fillMaxWidth()
                    .height(40.dp)
                    .clickable { taps += name },
            )
        }
    }

    private fun Modifier.keep(name: String) = onGloballyPositioned { placed[name] = it }

    private fun at(name: String) = placed[name]?.takeIf { it.isAttached }

    /** On the main thread, right after a frame. */
    private fun drawn(): Drawn {
        val pages =
            listOf(TODAY, PLAN, OVER).mapNotNull { name ->
                val page = at(name) ?: return@mapNotNull null
                val foot = at("$name.foot") ?: return@mapNotNull null
                val bottom = Offset(0f, foot.size.height.toFloat())
                name to
                    PageAt(
                        page.size.height,
                        page.localPositionOf(foot, bottom).y,
                        foot.localToWindow(bottom).y,
                    )
            }
        // What's there for a person: bars measured for their height alone aren't placed, and a reader isn't told of them.
        val said =
            compose.semanticsOwner.getAllSemanticsNodes(mergingEnabled = false).filter { it.layoutInfo.isPlaced }

        fun find(tag: String) = said.firstOrNull { it.config.getOrNull(SemanticsProperties.TestTag) == tag }
        return Drawn(
            pages.toMap(),
            row = find("row")?.positionInWindow?.y,
            tabs = find("tab.today")?.positionInWindow?.y,
            toast = find("toast")?.run { positionInWindow.y + size.height },
        )
    }

    /** Moves the clock a frame on, and waits until what comes of it has been drawn. */
    private fun step() {
        rule.mainClock.advanceTimeByFrame()
        val done = CountDownLatch(1)
        rule.runOnUiThread {
            Choreographer.getInstance().postFrameCallback {
                Handler(Looper.getMainLooper()).post {
                    frames += drawn()
                    done.countDown()
                }
            }
        }
        assertTrue("A frame was drawn", done.await(10, TimeUnit.SECONDS))
    }

    /** What's drawn in the next [steps] frames, after [change]. */
    private fun through(
        steps: Int = WHOLE,
        change: () -> Unit = {},
    ): List<Drawn> {
        rule.runOnUiThread {
            frames.clear()
            change()
        }
        repeat(steps) { step() }
        return rule.runOnUiThread { frames.toList() }
    }

    /** Lets whatever is under way come to its end, and gives how it stands then. */
    private fun settle(change: () -> Unit = {}): Drawn = through(change = change).last()

    private fun back(call: OnBackPressedDispatcher.() -> Unit) {
        scenario?.onActivity { it.onBackPressedDispatcher.call() }
    }

    private fun gesture(progress: Float) = BackEventCompat(0f, 100f, progress, BackEventCompat.EDGE_LEFT)

    private val window get() = rule.runOnUiThread { compose.semanticsOwner.rootSemanticsNode.size }

    /** [name] has one height and one foot in all of these, [height] and [foot], in pixels. */
    private fun List<Drawn>.assertStill(
        name: String,
        height: Int,
        foot: Float,
    ) {
        val seen = mapNotNull { it.pages[name] }
        assertTrue("$name was there", seen.isNotEmpty())
        assertEquals("$name's height", listOf(height), seen.map { it.height }.distinct())
        assertEquals("$name's foot", listOf(foot), seen.map { it.foot }.distinct())
    }

    /** As [assertStill] for a page over the tabs: the window's height, less the system's bar for its foot. */
    private fun List<Drawn>.assertWhole(name: String = OVER) =
        assertStill(name, window.height, (window.height - px(BAR)).toFloat())

    /** As [assertStill] for a tab's own page, which is as it was in [rest]. */
    private fun List<Drawn>.assertAsIn(
        rest: Drawn,
        name: String = TODAY,
    ) = rest.pages.getValue(name).let { assertStill(name, it.height, it.foot) }

    /** The two pages were in sight together for most of the motion, or there was nothing to see. */
    private fun List<Drawn>.assertBothInSight() =
        assertTrue("Both pages in sight", count { it.pages.keys.containsAll(listOf(TODAY, OVER)) } > 20)

    /** With nothing over the tabs, their page ends where the bars begin, in each frame, and there are bars in each. */
    private fun List<Drawn>.assertEndsAtTheBars() {
        for ((index, frame) in withIndex()) {
            assertEquals("Frame $index of $size: $frame", frame.bars, frame.pages[TODAY]?.inWindow)
        }
    }

    @Test
    fun aPageOpenedOverTheTabsIsWholeFromItsFirstFrame() {
        for (words in listOf(null, WORDS)) {
            row = words
            host()
            val rest = settle()
            assertEquals(rest.bars, rest.pages.getValue(TODAY).inWindow)
            val seen = through { stack += OVER }
            seen.assertBothInSight()
            seen.assertWhole()
            seen.assertAsIn(rest)
            assertEquals("The bars go at once", emptyList<Drawn>(), seen.filter { OVER in it.pages && it.bars != null })
            scenario?.close()
            stack.removeAt(1)
        }
    }

    /** What was seen first: the page that goes keeps its size while it fades, and the bars are over it from the first frame. */
    @Test
    fun aPageThatClosesKeepsItsSizeUnderTheBars() {
        row = WORDS
        host()
        val rest = settle()
        settle { stack += OVER }
        val seen = through { stack.removeAt(1) }
        seen.assertBothInSight()
        seen.assertWhole()
        seen.assertAsIn(rest)
        assertEquals("The row", listOf(rest.row), seen.filter { TODAY in it.pages }.map { it.row }.distinct())
        assertEquals("The tabs", listOf(rest.tabs), seen.filter { TODAY in it.pages }.map { it.tabs }.distinct())
        assertEquals(rest, seen.last())
    }

    /** A session opened by the launch: the tab's page has never been seen, and there's nothing to go by but the bars themselves. */
    @Test
    fun soItDoesWhenTheTabsHaveNeverBeenSeen() {
        stack += OVER
        host()
        val seen = through { stack.removeAt(1) }
        seen.assertBothInSight()
        seen.assertWhole()
        seen.assertAsIn(seen.last())
        assertTrue(
            "The page has the bars' room: ${seen.last()}",
            seen
                .last()
                .pages
                .getValue(TODAY)
                .height < window.height,
        )
    }

    @Test
    fun aBackGestureMovesNeitherWhetherItsCancelledOrNot() {
        row = WORDS
        host()
        val rest = settle()
        settle { stack += OVER }
        for (cancelled in listOf(true, false)) {
            back { dispatchOnBackStarted(gesture(0f)) }
            val seen = mutableListOf<Drawn>()
            for (progress in 1..15) {
                back { dispatchOnBackProgressed(gesture(progress / 20f)) }
                seen += through(steps = 2)
            }
            assertTrue("Today is seen under the finger", seen.count { TODAY in it.pages } > 10)
            assertEquals("The bars wait for it", emptyList<Drawn>(), seen.filter { it.bars != null })
            back { if (cancelled) dispatchOnBackCancelled() else onBackPressed() }
            seen += through()
            assertEquals("Whether it's gone", !cancelled, stack.size == 1)
            seen.assertWhole()
            seen.assertAsIn(rest)
        }
        assertEquals(rest, settle())
    }

    /** Opened from Today, a session has a row there from then on, which nobody has seen as a gesture begins to close it. */
    @Test
    fun aRowThatCameMeanwhileHasItsRoomFromTheFirstFrame() {
        host()
        val before = settle()
        settle { stack += OVER }
        row = WORDS
        back { dispatchOnBackStarted(gesture(0f)) }
        back { dispatchOnBackProgressed(gesture(0.2f)) }
        val seen = through(steps = 10).toMutableList()
        assertTrue("Today is seen under the finger", seen.any { TODAY in it.pages })
        back { onBackPressed() }
        seen += through()
        val rest = seen.last()
        assertTrue("There's a row now", rest.row != null && before.row == null)
        seen.assertWhole()
        seen.assertAsIn(rest)
    }

    /** The row's first answer comes when it comes. The page on its way out isn't moved by it, and the tab's page is, with the row. */
    @Test
    fun aRowThatComesHalfwayMovesOnlyTheTabsPage() {
        stack += OVER
        host()
        val seen = through(steps = 12) { stack.removeAt(1) } + through { row = WORDS }
        seen.assertBothInSight()
        seen.assertWhole()
        assertTrue("The row came while the page was going", seen.any { it.row != null && OVER in it.pages })
        seen.filter { TODAY in it.pages }.assertEndsAtTheBars()
        assertEquals("The tab's page moved once", 2, seen.mapNotNull { it.pages[TODAY]?.foot }.distinct().size)
    }

    /** It comes, takes more lines, and goes. Both heights are the page's to keep clear of, in the frame they change in. */
    @Test
    fun thePageEndsAtTheRowWhateverItsHeight() {
        host()
        val none = settle()
        val seen =
            listOf(WORDS, List(4) { WORDS }.joinToString("\n"), null).flatMap { words ->
                through(steps = 6) {
                    row =
                        words
                }
            }
        seen.assertEndsAtTheBars()
        val feet = seen.mapNotNull { it.pages[TODAY]?.inWindow }.distinct()
        assertEquals("Without, with one line, with four: $feet", 3, feet.size)
        assertEquals("Without it the page is as it was", none, seen.last())
        assertEquals("The tabs stay", listOf(none.tabs), seen.map { it.tabs }.distinct())
    }

    @Test
    fun aRowOfTwoLinesAtTwiceTheTextOnTheNarrowestPhone() {
        row = "$WORDS, and a few words more"
        host(small = true)
        val rest = settle()
        assertTrue("Two lines", layout("row.words").lineCount > 1)
        rule.assertUncut("row.words")
        assertEquals(rest.row, rest.pages.getValue(TODAY).inWindow)
        assertEquals("The row stands on the tabs", rest.tabs, bounds("row").bottom)
        settle { stack += OVER }
        val seen = through { stack.removeAt(1) }
        seen.assertWhole()
        seen.assertAsIn(rest)
    }

    /**
     * The tabs are at the side the text begins at, and the row is beside them. The system's three buttons are on the right then, and the tabs
     * and the row keep clear of them, whichever way the text runs.
     */
    @Test
    fun onItsSideTheRowIsBetweenTheTabsAndTheSystemsButtons() {
        row = WORDS
        for (rightToLeft in listOf(false, true)) {
            host(sides = true, rightToLeft = rightToLeft)
            val rest = settle()
            val clear = (window.width - px(BAR)).toFloat()
            val tabs = TABS.map { bounds(it.tag) }
            val side = px(SIDE).toFloat()
            assertEquals("The tabs' left", if (rightToLeft) clear - side else 0f, tabs.minOf { it.left })
            assertEquals("The tabs' right", if (rightToLeft) clear else side, tabs.maxOf { it.right })
            assertTrue("One under the other: $tabs", tabs[0].bottom <= tabs[1].top)
            assertEquals("The row's left", if (rightToLeft) 0f else side, bounds("row").left)
            assertEquals("The row's right", if (rightToLeft) clear - side else clear, bounds("row").right)
            assertEquals(rest.row, rest.pages.getValue(TODAY).inWindow)
            settle { stack += OVER }
            val closing = through(steps = 4) { stack.removeAt(1) }
            val beside = Offset(window.width - px(BAR) / 2f, bounds("row").center.y)
            rule.onRoot().performTouchInput { click(beside) }
            val seen = closing + through()
            assertEquals("A tap beside the row is for nobody", emptyList<String>(), taps)
            seen.assertStill(OVER, window.height, window.height.toFloat())
            seen.assertAsIn(rest)
            scenario?.close()
        }
    }

    /** On the row, on the tabs without one, and on the system's bar where there are neither, in each frame it's up. */
    @Test
    fun theSnackbarStandsOnTheBars() {
        host()
        settle { undo = UndoMessage(1, "Water, 250 ml", "Undo", "Dismiss", onUndo = {}, onGone = {}) }
        val seen = listOf(WORDS, null).flatMap { words -> through(steps = 6) { row = words } }
        for (frame in seen) assertEquals("$frame", frame.bars, frame.toast)
        assertEquals("On the row and on the tabs", 2, seen.map { it.toast }.distinct().size)
        val over = through(steps = 12) { stack += OVER }
        assertEquals((window.height - px(BAR)).toFloat(), over.last().toast)
        val closed = through(steps = 12) { stack.removeAt(1) }.filter { it.bars != null }
        assertTrue("The bars come back", closed.isNotEmpty())
        for (frame in closed) assertEquals("$frame", frame.bars, frame.toast)
    }

    @Test
    fun theProblemIsUnderTheBars() {
        row = WORDS
        host()
        val none = settle()
        val away = MessageButton("Dismiss", "problem.dismiss") { problem = null }
        val rest = settle { problem = RootProblem(1, "That wasn't saved.", "problem", away, tryAgain = null) }
        val taken = bounds("problem").height
        assertEquals("The bars go up by it", checkNotNull(none.tabs) - taken, rest.tabs)
        assertEquals("The tabs stand on it", bounds("problem").top, bounds("tab.today").bottom)
        assertEquals(rest.row, rest.pages.getValue(TODAY).inWindow)
        settle { stack += OVER }
        val foot = bounds("problem").top
        val seen = through { stack.removeAt(1) }
        seen.assertStill(OVER, foot.toInt(), foot)
        seen.assertAsIn(rest)
    }

    /** A page on its way out has a button where the bars come up. A tap there is for the bars. */
    @Test
    fun aTapOnTheBarsDoesntReachThePageUnderThem() {
        row = WORDS
        host()
        settle { stack += OVER }
        // Not in the middle, which is between the two tabs.
        val foot = bounds("over.foot").run { Offset(left + width / 4, center.y) }
        through(steps = 4) { stack.removeAt(1) }
        assertTrue("The tabs are over it", TABS.any { bounds(it.tag).contains(foot) })
        for (at in listOf(foot, bounds("row").center)) rule.onRoot().performTouchInput { click(at) }
        step()
        assertEquals(1, taps.count { it in TABS.map(InkDestination::label) })
        assertEquals("$taps", emptyList<String>(), taps.filter { it == OVER || it == TODAY })
    }

    /** An app's row asks for what it says while it's there, so it's there only while a tab's page is. */
    @Test
    fun theRowIsMadeOnlyWhileATabsPageIsInSight() {
        row = WORDS
        host()
        assertEquals("On the tab", 1, rowAsks)
        settle { stack += OVER }
        assertEquals("Behind another page", 0, rowAsks)
        back { dispatchOnBackStarted(gesture(0f)) }
        back { dispatchOnBackProgressed(gesture(0.4f)) }
        through(steps = 4)
        assertEquals("Under the finger", 1, rowAsks)
        back { dispatchOnBackCancelled() }
        settle()
        assertEquals("Behind it again", 0, rowAsks)
    }

    /** A reader has the page, the snackbar, the row and the tabs, in that order, and neither bar on a page over them. */
    @Test
    fun aReaderHasTheBarsAfterThePageAndOnlyOnTheTabs() {
        row = WORDS
        host()
        settle { undo = UndoMessage(1, "Water, 250 ml", "Undo", "Dismiss", onUndo = {}, onGone = {}) }
        val all = listOf("today.foot", "toast.undo", "row", "tab.today", "tab.plan")
        assertEquals(all, read().filter { it in all })
        settle { stack += OVER }
        assertEquals(listOf("toast.undo"), read().filter { it in all })
    }

    private fun read(): List<String> =
        rule.runOnUiThread {
            compose.semanticsOwner
                .getAllSemanticsNodes(mergingEnabled = true)
                .mapNotNull { it.config.getOrNull(SemanticsProperties.TestTag) }
        }

    private fun bounds(tag: String) = rule.onNodeWithTag(tag).fetchSemanticsNode().boundsInWindow

    private fun layout(tag: String): TextLayoutResult {
        val results = mutableListOf<TextLayoutResult>()
        val text = rule.onNodeWithTag(tag, useUnmergedTree = true).fetchSemanticsNode()
        rule.runOnUiThread { text.config[SemanticsActions.GetTextLayoutResult].action?.invoke(results) }
        return results.single()
    }

    private companion object {
        const val TODAY = "today"
        const val PLAN = "plan"
        const val OVER = "over"

        /** What the row says, as a session's does. */
        const val WORDS = "Barbell bench press"

        /** The system's bar, in dp, and the tabs down the side. */
        const val BAR = 48
        const val SIDE = 80

        /** Frames enough for the display's own motion, which is 700 ms, and what comes after it. */
        const val WHOLE = 55

        val TABS =
            listOf(
                InkDestination("Today", DesignR.drawable.ic_book, "tab.today"),
                InkDestination("Plan", DesignR.drawable.ic_pencil, "tab.plan"),
            )
    }
}
