package dev.svindland.stadig.macro

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.clickable
import androidx.compose.foundation.focusable
import androidx.compose.foundation.gestures.ScrollableState
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.interaction.DragInteraction
import androidx.compose.foundation.interaction.Interaction
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshots.Snapshot
import androidx.compose.ui.Modifier
import androidx.compose.ui.MotionDurationScale
import androidx.compose.ui.focus.FocusDirection
import androidx.compose.ui.focus.FocusManager
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertIsNotFocused
import androidx.compose.ui.test.click
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performMouseInput
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performScrollToIndex
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.requestFocus
import androidx.compose.ui.test.swipeDown
import androidx.compose.ui.test.swipeUp
import androidx.compose.ui.unit.dp
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.design.PageList
import dev.svindland.stadig.design.PageSheet
import dev.svindland.stadig.design.ignoringSecondTap
import dev.svindland.stadig.design.pageScroll
import dev.svindland.stadig.design.repeatingClickable
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.launch
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import kotlin.math.abs

/**
 * A finger on a page that moves: `pageScroll` and `PageList`. The app moves it for a third of a second to have a row far down in sight, and
 * whoever taps meanwhile means what's under their finger. Frame by frame, since it was lost in some of them and not in others.
 */
@OptIn(ExperimentalFoundationApi::class, ExperimentalTestApi::class)
class PageScrollTest {
    /** How long motion takes: 0 is what "Remove animations" makes it. */
    private class Motion : MotionDurationScale {
        override var scaleFactor = 1f
    }

    private val motion = Motion()

    @get:Rule val rule = createComposeRule(motion)

    /** A test before this one may have gone by the keys, and so does one here. */
    @Before
    @After
    fun byTouch() = InstrumentationRegistry.getInstrumentation().setInTouchMode(true)

    /** What each row was tapped. */
    private val taps = IntArray(ROWS)
    private var height by mutableIntStateOf(HEIGHT)
    private var step by mutableIntStateOf(0)
    private var onTap: (Int) -> Unit = {}
    private val places = List(ROWS) { BringIntoViewRequester() }
    private val far = places[FAR]
    private val fields = List(ROWS) { FocusRequester() }
    private val field = fields[FIELD]

    /** Under the last row. */
    private var tail by mutableIntStateOf(0)

    /** Whether a row goes on counting while it's held. */
    private var repeats = false

    /** Whether a row can be swiped, as the log's are, and those that were. */
    private var swipes = false
    private val swiped = mutableListOf<Int>()
    private lateinit var focus: FocusManager
    private lateinit var scope: CoroutineScope
    private lateinit var state: ScrollableState

    @Composable
    private fun Row(
        index: Int,
        modifier: Modifier = Modifier,
    ) = Box(
        modifier
            .fillMaxWidth()
            .height(ROW.dp)
            .testTag("row.$index")
            .bringIntoViewRequester(places[index])
            .focusRequester(fields[index])
            .focusable()
            .then(
                if (swipes) {
                    Modifier.pointerInput(Unit) {
                        detectHorizontalDragGestures(onDragEnd = { swiped += index }) { _, _ -> }
                    }
                } else {
                    Modifier
                },
            ).then(
                if (repeats) {
                    Modifier.repeatingClickable {
                        press(index)
                    }
                } else {
                    Modifier.clickable { press(index) }
                },
            ),
    )

    private fun press(index: Int) {
        taps[index]++
        step++
        onTap(index)
    }

    private fun page(
        once: Boolean = false,
        fromItsFoot: Boolean = false,
    ) {
        rule.setContent {
            focus = LocalFocusManager.current
            scope = rememberCoroutineScope()
            val scroll = rememberScrollState().also { state = it }
            MacroTheme {
                val hold = if (once) Modifier.ignoringSecondTap(step, fromTheFirst = false) else Modifier
                Column(
                    Modifier
                        .fillMaxWidth()
                        .height(height.dp)
                        .testTag(PAGE)
                        .then(hold)
                        .pageScroll(scroll, fromItsFoot),
                ) {
                    repeat(ROWS) { Row(it) }
                    Spacer(Modifier.height(tail.dp))
                }
            }
        }
    }

    private fun list() =
        rule.setContent {
            scope = rememberCoroutineScope()
            val scroll = rememberLazyListState().also { state = it }
            MacroTheme {
                PageList(Modifier.fillMaxWidth().height(height.dp).testTag(PAGE), scroll) {
                    // One item more than a screen tall, so that the far row is there to be gone to.
                    item { Column { repeat(ROWS) { Row(it) } } }
                }
            }
        }

    /** A page with a shorter one under it, which scrolls too: a session's sets over its dock. */
    private fun twoPages() =
        rule.setContent {
            scope = rememberCoroutineScope()
            val scroll = rememberScrollState().also { state = it }
            MacroTheme {
                Column {
                    Column(
                        Modifier
                            .fillMaxWidth()
                            .height(HEIGHT.dp)
                            .testTag(PAGE)
                            .pageScroll(scroll),
                    ) {
                        repeat(ROWS) { Row(it) }
                    }
                    Column(
                        Modifier
                            .fillMaxWidth()
                            .height(DOCK.dp)
                            .testTag("dock")
                            .pageScroll(),
                    ) {
                        Box(Modifier.fillMaxWidth().height((2 * DOCK).dp))
                    }
                }
            }
        }

    private fun sheet(onDismiss: () -> Unit = {}) {
        rule.setContent {
            scope = rememberCoroutineScope()
            MacroTheme {
                Box(Modifier.fillMaxSize()) {
                    PageSheet(
                        PAGE,
                        "Cancel",
                        "bar",
                        onBar = {},
                        onDismiss = onDismiss,
                    ) { Column { repeat(ROWS) { Row(it) } } }
                }
            }
        }
        rule.waitForIdle()
    }

    /** How far down [index] stands, in the window it's in. */
    private fun top(index: Int) =
        rule
            .onNodeWithTag("row.$index")
            .fetchSemanticsNode()
            .positionInRoot.y

    private fun isInSight(index: Int) =
        rule.onNodeWithTag("row.$index").fetchSemanticsNode().let { it.boundsInRoot.height >= it.size.height - 1 }

    private fun frames(count: Int) = repeat(count) { rule.mainClock.advanceTimeByFrame() }

    /** The row that's whole and nearest the middle of the page. */
    private fun rowInTheMiddle(): Int {
        val page = rule.onNodeWithTag(PAGE).fetchSemanticsNode().boundsInRoot
        return (0 until ROWS).filter { isInSight(it) && it != FAR && it != FIELD }.minBy {
            abs(top(it) + ROW / 2 - page.center.y)
        }
    }

    /** From the top of the page, a tap that comes down [after] so many frames of the way to the far row, and is up again 48 ms later. */
    private fun tapOnTheWay(after: Int): Pair<Int, Boolean> {
        rule.mainClock.autoAdvance = false
        rule.runOnIdle { scope.launch { far.bringIntoView() } }
        frames(after)
        val was = top(0)
        val row = rowInTheMiddle()
        val page = rule.onNodeWithTag(PAGE).fetchSemanticsNode().positionInRoot
        val at = Offset(100f, top(row) + ROW / 2 - page.y)
        rule.onNodeWithTag(PAGE).performTouchInput { down(at) }
        frames(3)
        // Not a step more: one can be half a row, and somebody who taps near a row's edge would have lifted the finger off it.
        assertEquals("Held still under the finger, $after frames on the way", was, top(0))
        rule.onNodeWithTag(PAGE).performTouchInput { up() }
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
        return row to (was != top(0))
    }

    private fun aTapCountsInEachFrame(toTheTop: () -> Unit) {
        var moving = 0
        for (after in 0..24) {
            toTheTop()
            rule.waitForIdle()
            taps.fill(0)
            val (row, wasMoving) = tapOnTheWay(after)
            if (wasMoving) moving++
            val expected = IntArray(ROWS).also { it[row] = 1 }
            assertEquals("A tap on row $row, $after frames on the way", expected.toList(), taps.toList())
            assertTrue("The far row is come to all the same, $after frames on the way", isInSight(FAR))
        }
        assertTrue("$moving of the taps were made on the way", moving >= 6)
    }

    @Test
    fun aTapCountsWhileTheAppMovesAPage() {
        page()
        aTapCountsInEachFrame { rule.runOnIdle { scope.launch { (state as ScrollState).scrollTo(0) } } }
    }

    @Test
    fun aTapCountsWhileTheAppMovesAList() {
        list()
        aTapCountsInEachFrame { rule.runOnIdle { scope.launch { (state as LazyListState).scrollToItem(0) } } }
    }

    @Test
    fun aTapCountsWhileTheAppMovesASheet() {
        sheet()
        val itsPage = rule.onNode(SemanticsMatcher.keyIsDefined(SemanticsActions.ScrollBy))
        aTapCountsInEachFrame {
            itsPage.performSemanticsAction(
                SemanticsActions.ScrollBy,
            ) { val _ = it(0f, -100_000f) }
        }
    }

    /** The second of two would press the row that took the first one's place, as ever. */
    @Test
    fun aDoubleTapOnTheWayIsStillOne() {
        page(once = true)
        rule.mainClock.autoAdvance = false
        rule.runOnIdle { scope.launch { far.bringIntoView() } }
        frames(5)
        val at = Offset(100f, HEIGHT / 2f)
        repeat(2) {
            rule.onNodeWithTag(PAGE).performTouchInput { down(at) }
            frames(2)
            rule.onNodeWithTag(PAGE).performTouchInput { up() }
            frames(3)
        }
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
        assertEquals(1, taps.sum())
    }

    /** Both are on the row that was aimed at. The page goes on a frame after the lift, and the second would press whatever had come there. */
    @Test
    fun bothTapsOfADoubleTapOnTheWayAreOnTheSameRow() {
        page()
        for (after in 1..13 step 3) {
            rule.runOnIdle { scope.launch { (state as ScrollState).scrollTo(0) } }
            rule.waitForIdle()
            taps.fill(0)
            rule.mainClock.autoAdvance = false
            rule.runOnIdle { scope.launch { far.bringIntoView() } }
            frames(after)
            val row = rowInTheMiddle()
            val at = Offset(100f, top(row) + ROW / 2)
            repeat(2) {
                rule.onNodeWithTag(PAGE).performTouchInput { down(at) }
                frames(3)
                rule.onNodeWithTag(PAGE).performTouchInput { up() }
                frames(6)
            }
            rule.mainClock.autoAdvance = true
            rule.waitForIdle()
            val expected = IntArray(ROWS).also { it[row] = 2 }
            assertEquals("Both on row $row, $after frames on the way", expected.toList(), taps.toList())
            assertTrue("The far row is come to all the same", isInSight(FAR))
        }
    }

    /** The page stood still for the first, which has it move, as a field does that's brought over its keyboard with the next row under it. */
    @Test
    fun theSecondTapIsNotOneOnTheRowThatComesThere() {
        page()
        onTap = { scope.launch { far.bringIntoView() } }
        var moved = 0
        for (after in 0..16) {
            rule.runOnIdle { scope.launch { (state as ScrollState).scrollTo(0) } }
            rule.waitForIdle()
            taps.fill(0)
            rule.letADoubleTapPass()
            rule.mainClock.autoAdvance = false
            val at = Offset(100f, top(FIELD) + ROW / 2)
            rule.onNodeWithTag(PAGE).performTouchInput { down(at) }
            frames(3)
            rule.onNodeWithTag(PAGE).performTouchInput { up() }
            frames(after)
            if (top(FIELD) + ROW < at.y) moved++
            rule.onNodeWithTag(PAGE).performTouchInput { down(at) }
            frames(3)
            rule.onNodeWithTag(PAGE).performTouchInput { up() }
            rule.mainClock.autoAdvance = true
            rule.waitForIdle()
            assertEquals("On no other row, $after frames after the first", taps[FIELD], taps.sum())
            assertTrue("The far row is come to all the same", isInSight(FAR))
        }
        assertTrue("$moved of them came down where another row was", moved >= 6)
    }

    /** Two taps on one spot, as quick as a double tap. */
    private fun tapTwice(at: Offset) {
        rule.letADoubleTapPass()
        rule.mainClock.autoAdvance = false
        repeat(2) {
            rule.onNodeWithTag(PAGE).performTouchInput { down(at) }
            frames(3)
            rule.onNodeWithTag(PAGE).performTouchInput { up() }
            frames(6)
        }
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
    }

    /** + twice, where the first has what was said of the number go: at its foot the page is lowered by that, and + is still under the finger. */
    @Test
    fun bothTapsCountOnAPageThatGetsShorter() {
        page()
        rule.runOnUiThread { tail = 10 }
        rule.waitForIdle()
        rule.runOnIdle { scope.launch { (state as ScrollState).run { scrollTo(maxValue) } } }
        rule.waitForIdle()
        onTap = { tail = 0 }
        val row = rowInTheMiddle()
        val was = top(row)
        tapTwice(Offset(100f, was + ROW / 2))
        assertEquals("The page has moved", was + 10, top(row), 1f)
        assertEquals("On row $row", 2, taps[row])
        assertEquals(2, taps.sum())
    }

    /** The list counts one row more over the first it shows, and nothing has moved. */
    @Test
    fun bothTapsCountWhereARowComesInAbove() {
        var more by mutableStateOf(false)
        rule.setContent {
            scope = rememberCoroutineScope()
            val scroll = rememberLazyListState().also { state = it }
            MacroTheme {
                PageList(Modifier.fillMaxWidth().height(height.dp).testTag(PAGE), scroll) {
                    if (more) item(key = "more") { Box(Modifier.fillMaxWidth().height(ROW.dp)) }
                    items(ROWS, key = { it }) { Row(it) }
                }
            }
        }
        rule.runOnIdle { scope.launch { (state as LazyListState).scrollToItem(5) } }
        rule.waitForIdle()
        onTap = { more = true }
        tapTwice(Offset(100f, 3f * ROW + ROW / 2))
        assertEquals("The one over the first is counted", 6, (state as LazyListState).firstVisibleItemIndex)
        assertEquals("On row 8", 2, taps[8])
        assertEquals(2, taps.sum())
    }

    /** After a tap that has the page move, a touch in the same place that's held or drags is no second half of a double tap. */
    private fun touchWhereAnotherRowHasCome(): Int {
        page()
        onTap = { if (it == FIELD) scope.launch { far.bringIntoView() } }
        rule.letADoubleTapPass()
        rule.mainClock.autoAdvance = false
        val at = Offset(100f, top(FIELD) + ROW / 2)
        rule.onNodeWithTag(PAGE).performTouchInput { down(at) }
        frames(3)
        rule.onNodeWithTag(PAGE).performTouchInput { up() }
        frames(5)
        val row = (0 until ROWS).single { at.y >= top(it) && at.y < top(it) + ROW }
        assertNotEquals("Another row is there", FIELD, row)
        rule.onNodeWithTag(PAGE).performTouchInput { down(at) }
        return row
    }

    @Test
    fun aSecondTouchThatsHeldRepeats() {
        repeats = true
        val row = touchWhereAnotherRowHasCome()
        frames(120)
        rule.onNodeWithTag(PAGE).performTouchInput { up() }
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
        assertTrue("Row $row was held for two seconds: ${taps[row]}", taps[row] >= 3)
    }

    /** It's let go of on its way, and flung. */
    @Test
    fun aSecondTouchThatDragsHasThePage() {
        val _ = touchWhereAnotherRowHasCome()
        val from = top(0)
        repeat(6) {
            rule.onNodeWithTag(PAGE).performTouchInput { moveBy(Offset(0f, -20f)) }
            frames(1)
        }
        rule.onNodeWithTag(PAGE).performTouchInput { up() }
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
        assertTrue("From $from to ${top(0)}: on by itself, past the finger's 120", top(0) < from - 130)
        assertEquals("And only the first was a tap", 1, taps.sum())
    }

    /** A row that's swiped does what that does as it's let go of, and nothing if the release is taken from it. */
    @Test
    fun aSecondTouchThatSwipesARowIsOne() {
        swipes = true
        val row = touchWhereAnotherRowHasCome()
        repeat(6) {
            rule.onNodeWithTag(PAGE).performTouchInput { moveBy(Offset(20f, 0f)) }
            frames(1)
        }
        rule.onNodeWithTag(PAGE).performTouchInput { up() }
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
        assertEquals("Swiped", listOf(row), swiped)
        assertEquals("And only the first was a tap", 1, taps.sum())
    }

    /** There's nothing to wait for after a drag, and what's asked for next is gone to. */
    @Test
    fun whatsAskedForAfterADragIsGoneTo() {
        page()
        rule.mainClock.autoAdvance = false
        rule.runOnIdle { scope.launch { far.bringIntoView() } }
        frames(5)
        rule.onNodeWithTag(PAGE).performTouchInput { down(center) }
        repeat(4) {
            rule.onNodeWithTag(PAGE).performTouchInput { moveBy(Offset(0f, 20f)) }
            frames(1)
        }
        // Held still before it's let go of, so it isn't flung.
        frames(10)
        rule.onNodeWithTag(PAGE).performTouchInput { up() }
        frames(2)
        rule.runOnIdle { scope.launch { places[ROWS - 1].bringIntoView() } }
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
        assertTrue(isInSight(ROWS - 1))
    }

    /**
     * The keyboard takes a step of [steps] in each frame, all of them in one go. On a phone the page goes on after one frame is laid out,
     * and the keyboard takes its next step before the next is. Between two calls a test would lay the page out once more.
     */
    private fun keyboardAsOnAPhone(steps: List<Int>) =
        rule.runOnUiThread {
            for (by in steps) {
                height -= by
                Snapshot.sendApplyNotifications()
                rule.mainClock.advanceTimeByFrame()
            }
        }

    /**
     * A field that's tapped on the way, whose keyboard begins to come so many frames after the lift. The page is still waiting then, or
     * just goes on, or is there. A field that's whole at the page's foot, one that's cut there, one that asks for its caret as well, and one
     * whose tap has something over it asked for, as when the number before was refused.
     */
    @Test
    fun aFieldTappedOnTheWayEndsOverItsKeyboard() {
        page()
        val behind = mutableListOf<String>()
        for (which in listOf("whole", "cut", "cut, with a caret", "whole, with another")) {
            onTap = {
                fields[it].requestFocus()
                if ("caret" in which) scope.launch { places[it].bringIntoView(Rect(0f, 4f, 1f, 16f)) }
                if ("another" in which) scope.launch { places[it - 3].bringIntoView() }
            }
            for (start in 0..24) {
                rule.runOnUiThread { height = HEIGHT }
                // One that has the focus already asks for nothing.
                rule.runOnIdle { focus.clearFocus() }
                rule.runOnIdle { scope.launch { (state as ScrollState).scrollTo(0) } }
                rule.waitForIdle()
                rule.letADoubleTapPass()
                rule.mainClock.autoAdvance = false
                rule.runOnIdle { scope.launch { far.bringIntoView() } }
                frames(4)
                val whole = (0 until ROWS).last(::isInSight)
                val row = if ("whole" in which) whole else whole + 1
                val at = (top(row) + minOf(top(row) + ROW, HEIGHT.toFloat())) / 2
                rule.onNodeWithTag(PAGE).performTouchInput { down(Offset(100f, at)) }
                frames(3)
                rule.onNodeWithTag(PAGE).performTouchInput { up() }
                keyboardAsOnAPhone(List(start) { 0 } + SLOW_KEYBOARD + List(40) { 0 })
                rule.mainClock.autoAdvance = true
                rule.waitForIdle()
                rule.onNodeWithTag("row.$row").assertIsFocused()
                if (!isInSight(row)) behind += "$which, $start"
            }
        }
        assertEquals("Behind the keyboard, so many frames after the lift", emptyList<String>(), behind)
    }

    /**
     * A field that's cut at the foot of a page at rest, with its caret in sight, is tapped twice. The second touch stops the page before the
     * field is whole, and nothing asks for it again: it has the focus already. The keyboard comes up from so many frames after that.
     */
    @Test
    fun aFieldTappedTwiceEndsOverItsKeyboard() {
        page()
        val row = HEIGHT / ROW
        onTap = {
            if (taps[it] == 1) {
                fields[it].requestFocus()
                scope.launch { places[it].bringIntoView(Rect(0f, 4f, 1f, 16f)) }
            }
        }
        val behind = mutableListOf<String>()
        for (second in 1..12) {
            for (start in listOf(0, 12)) {
                taps.fill(0)
                rule.runOnUiThread { height = HEIGHT }
                rule.runOnIdle { focus.clearFocus() }
                rule.runOnIdle { scope.launch { (state as ScrollState).scrollTo(CUT) } }
                rule.waitForIdle()
                rule.letADoubleTapPass()
                rule.mainClock.autoAdvance = false
                val at = Offset(100f, HEIGHT - CUT / 2f)
                rule.onNodeWithTag(PAGE).performTouchInput { down(at) }
                frames(3)
                rule.onNodeWithTag(PAGE).performTouchInput { up() }
                frames(second)
                rule.onNodeWithTag(PAGE).performTouchInput { down(at) }
                frames(3)
                rule.onNodeWithTag(PAGE).performTouchInput { up() }
                keyboardAsOnAPhone(List(start) { 0 } + SLOW_KEYBOARD + List(40) { 0 })
                rule.mainClock.autoAdvance = true
                rule.waitForIdle()
                assertEquals("Tapped twice", 2, taps[row])
                rule.onNodeWithTag("row.$row").assertIsFocused()
                if (!isInSight(row)) behind += "second $second, $start"
            }
        }
        assertEquals("Behind the keyboard, so many frames after each lift", emptyList<String>(), behind)
    }

    /**
     * What's under 48 dp is tapped a little beside where it's drawn, too. The page has moved by a few dp between the two, as where a line over
     * it has gone, and the second is beside it.
     */
    @Test
    fun bothTapsCountBesideWhatsSmall() {
        var tapped = 0
        rule.setContent {
            val scroll = rememberScrollState().also { state = it }
            MacroTheme {
                Column(
                    Modifier
                        .fillMaxWidth()
                        .height(HEIGHT.dp)
                        .testTag(PAGE)
                        .pageScroll(scroll),
                ) {
                    Spacer(Modifier.height(100.dp))
                    Box(
                        Modifier.size(100.dp, 32.dp).clickable {
                            tapped++
                            state.dispatchRawDelta(6f)
                        },
                    )
                    Spacer(Modifier.height((2 * HEIGHT).dp))
                }
            }
        }
        rule.waitForIdle()
        tapTwice(Offset(50f, 130f))
        assertEquals(2, tapped)
    }

    /** A mouse's press alone puts the caret in a field that has text, so its release is no use to take. The first click has the page move. */
    @Test
    fun aMousesSecondClickIsInNoOtherField() {
        rule.setContent {
            scope = rememberCoroutineScope()
            val scroll = rememberScrollState().also { state = it }
            MacroTheme {
                Column(
                    Modifier
                        .fillMaxWidth()
                        .height(HEIGHT.dp)
                        .testTag(PAGE)
                        .pageScroll(scroll),
                ) {
                    repeat(ROWS) { index ->
                        val place = Modifier.fillMaxWidth().height(ROW.dp).testTag("row.$index")
                        when (index) {
                            FIELD -> Box(place.clickable { scope.launch { far.bringIntoView() } })
                            else -> BasicTextField("$index", {}, place.bringIntoViewRequester(places[index]))
                        }
                    }
                }
            }
        }
        rule.letADoubleTapPass()
        rule.mainClock.autoAdvance = false
        val at = Offset(4f, top(FIELD) + ROW / 2)
        rule.onNodeWithTag(PAGE).performMouseInput {
            moveTo(at)
            press()
        }
        frames(3)
        rule.onNodeWithTag(PAGE).performMouseInput { release() }
        frames(5)
        val row = (0 until ROWS).single { at.y >= top(it) && at.y < top(it) + ROW }
        assertNotEquals("Another row is there", FIELD, row)
        rule.onNodeWithTag(PAGE).performMouseInput { press() }
        frames(3)
        rule.onNodeWithTag(PAGE).performMouseInput { release() }
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
        rule.onNodeWithTag("row.$row").assertIsNotFocused()
        // By itself a click there does put the caret in it.
        rule.letADoubleTapPass()
        rule.onNodeWithTag("row.$row").performScrollTo().performMouseInput { click(Offset(4f, ROW / 2f)) }
        rule.waitForIdle()
        rule.onNodeWithTag("row.$row").assertIsFocused()
    }

    /**
     * What's under a field can be asked for with it, and the keyboard is half way up when a double tap's time is over. The page follows the
     * field from then on, and nothing else: it goes on only once it's known how much room there is, and both fit in that.
     */
    @Test
    fun whatsUnderTheFieldComesOverTheKeyboardToo() {
        page()
        onTap = {
            fields[it].requestFocus()
            scope.launch { places[it + 1].bringIntoView() }
        }
        rule.letADoubleTapPass()
        rule.mainClock.autoAdvance = false
        rule.runOnIdle { scope.launch { far.bringIntoView() } }
        frames(4)
        val row = (0 until ROWS).last(::isInSight)
        rule.onNodeWithTag(PAGE).performTouchInput { down(Offset(100f, top(row) + ROW / 2)) }
        frames(3)
        rule.onNodeWithTag(PAGE).performTouchInput { up() }
        keyboardAsOnAPhone(List(10) { 0 } + SLOW_KEYBOARD + List(40) { 0 })
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
        rule.onNodeWithTag("row.$row").assertIsFocused()
        assertTrue("The field", isInSight(row))
        assertTrue("And what's under it", isInSight(row + 1))
    }

    /**
     * The page would go on to the far row, but the tap has asked for its own, as one on a field does. That's whole on the screen already, so
     * there's nowhere to go for it, and the two don't both fit.
     */
    @Test
    fun whatTheTapAskedForIsWhereItStays() {
        page()
        onTap = { scope.launch { places[it].bringIntoView() } }
        val (row, wasMoving) = tapOnTheWay(after = 8)
        assertEquals("Tapped", 1, taps[row])
        assertTrue("Row $row, which was tapped", isInSight(row))
        assertFalse("And not the far one", isInSight(FAR))
        assertFalse("It hasn't gone anywhere since", wasMoving)
    }

    /** A finger comes down on the other one in each frame of the way, and once before it has begun. */
    @Test
    fun aFingerOnAnotherPageDoesntEndTheWay() {
        twoPages()
        val lost = mutableListOf<Int>()
        for (after in -1..24) {
            rule.runOnIdle { scope.launch { (state as ScrollState).scrollTo(0) } }
            rule.waitForIdle()
            rule.mainClock.autoAdvance = false
            if (after < 0) rule.onNodeWithTag("dock").performTouchInput { down(center) }
            rule.runOnIdle { scope.launch { far.bringIntoView() } }
            if (after >= 0) {
                frames(after)
                rule.onNodeWithTag("dock").performTouchInput { down(center) }
            }
            frames(4)
            rule.onNodeWithTag("dock").performTouchInput { up() }
            rule.mainClock.autoAdvance = true
            rule.waitForIdle()
            if (!isInSight(FAR)) lost += after
        }
        assertEquals("So many frames on the way, and the far row never came", emptyList<Int>(), lost)
    }

    /** The keyboard comes up under a page while a finger is on another. */
    @Test
    fun aFieldIsBroughtOverTheKeyboardOnceAFingerElsewhereHasGone() {
        rule.setContent {
            scope = rememberCoroutineScope()
            val scroll = rememberScrollState().also { state = it }
            MacroTheme {
                Column {
                    Column(
                        Modifier
                            .fillMaxWidth()
                            .height(DOCK.dp)
                            .testTag("dock")
                            .pageScroll(),
                    ) {
                        Box(Modifier.fillMaxWidth().height((2 * DOCK).dp))
                    }
                    Column(
                        Modifier
                            .fillMaxWidth()
                            .height(height.dp)
                            .testTag(PAGE)
                            .pageScroll(scroll),
                    ) {
                        repeat(ROWS) { Row(it) }
                    }
                }
            }
        }
        rule.runOnIdle { field.requestFocus() }
        rule.waitForIdle()
        rule.mainClock.autoAdvance = false
        rule.onNodeWithTag("dock").performTouchInput { down(center) }
        KEYBOARD.forEach(::keyboard)
        rule.onNodeWithTag("dock").performTouchInput { up() }
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
        assertTrue("The field is over the keyboard", isInSight(FIELD))
    }

    /** Where the app moves a page by an animation of its own, a finger on another has nothing to do with it, and doesn't have it wait. */
    @Test
    fun aFingerOnAnotherPageLeavesAnAnimationAlone() {
        twoPages()
        rule.mainClock.autoAdvance = false
        rule.runOnIdle { scope.launch { (state as ScrollState).animateScrollTo(FAR * ROW) } }
        frames(5)
        rule.onNodeWithTag("dock").performTouchInput { down(center) }
        frames(60)
        assertEquals("With the finger still there", -(FAR * ROW).toFloat(), top(0))
        rule.onNodeWithTag("dock").performTouchInput { up() }
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
        assertEquals(-(FAR * ROW).toFloat(), top(0))
    }

    /** What had the finger is gone from under it, as when a list takes it for a drag of its own: it's no tap, and the page goes on. */
    @Test
    fun aTouchThatsCalledOffLetsThePageGoOn() {
        page()
        rule.mainClock.autoAdvance = false
        rule.runOnIdle { scope.launch { far.bringIntoView() } }
        frames(5)
        rule.onNodeWithTag(PAGE).performTouchInput { down(center) }
        frames(3)
        rule.onNodeWithTag(PAGE).performTouchInput { cancel() }
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
        assertTrue(isInSight(FAR))
        assertEquals(0, taps.sum())
    }

    /** It holds still until the last of them has gone. */
    @Test
    fun aSecondFingerHoldsThePageToo() {
        page()
        rule.mainClock.autoAdvance = false
        rule.runOnIdle { scope.launch { far.bringIntoView() } }
        frames(5)
        val held = top(0)
        rule.onNodeWithTag(PAGE).performTouchInput { down(0, center) }
        frames(3)
        rule.onNodeWithTag(PAGE).performTouchInput { down(1, center + Offset(0f, 2f * ROW)) }
        frames(3)
        rule.onNodeWithTag(PAGE).performTouchInput { up(0) }
        frames(30)
        assertEquals("One is still there", held, top(0))
        rule.onNodeWithTag(PAGE).performTouchInput { up(1) }
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
        assertTrue(isInSight(FAR))
    }

    /** The page is at its top, so what the finger does is the sheet's: the outer scroller hands it on, as Compose's own does. */
    @Test
    fun aDragFromThePageTakesItsSheetDown() {
        var dismissed = 0
        sheet { dismissed++ }
        rule.onNodeWithTag("row.1").performTouchInput {
            swipeDown(startY = center.y, endY = center.y + HEIGHT, durationMillis = 150)
        }
        rule.waitForIdle()
        assertEquals(1, dismissed)
    }

    /** What a person's own finger set going, it stops, and that's all it does. */
    @Test
    fun aTapOnAFlingOnlyStopsIt() {
        page()
        rule.mainClock.autoAdvance = false
        rule.onNodeWithTag(PAGE).performTouchInput {
            swipeUp(startY = bottom * 0.8f, endY = bottom * 0.3f, durationMillis = 80)
        }
        frames(4)
        val before = top(0)
        frames(1)
        assertNotEquals("It's flung", before, top(0))
        rule.onNodeWithTag(PAGE).performTouchInput { down(center) }
        frames(3)
        val stopped = top(0)
        rule.onNodeWithTag(PAGE).performTouchInput { up() }
        frames(30)
        assertEquals("It stays where it was stopped", stopped, top(0))
        assertEquals("Nothing was tapped", 0, taps.sum())
    }

    /** From then on it's the finger's: the page doesn't go on to where the app had it going. */
    @Test
    fun aDragOnTheWayHasThePage() {
        page()
        rule.mainClock.autoAdvance = false
        rule.runOnIdle { scope.launch { far.bringIntoView() } }
        frames(5)
        rule.onNodeWithTag(PAGE).performTouchInput { down(center) }
        frames(1)
        val held = top(0)
        rule.onNodeWithTag(PAGE).performTouchInput { moveBy(Offset(0f, viewConfiguration.touchSlop + 1f)) }
        frames(1)
        val taken = top(0)
        repeat(4) {
            rule.onNodeWithTag(PAGE).performTouchInput { moveBy(Offset(0f, 10f)) }
            frames(1)
        }
        assertEquals("It goes with the finger", taken + 40f, top(0), 1f)
        assertTrue("From where it was held", taken >= held)
        // Held still before it's let go of, so it isn't flung.
        frames(10)
        rule.onNodeWithTag(PAGE).performTouchInput { up() }
        val left = top(0)
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
        assertEquals("It stays where it's let go of", left, top(0), 1f)
        assertEquals(0, taps.sum())
    }

    /** The keyboard takes [by] from under the page. */
    private fun keyboard(by: Int) {
        rule.runOnUiThread { height -= by }
        frames(1)
    }

    /** In each frame of the keyboard's way up the field is over it, and the page is still when the keyboard is. */
    @Test
    fun theFieldFollowsTheKeyboard() {
        page()
        rule.runOnIdle { field.requestFocus() }
        rule.waitForIdle()
        rule.mainClock.autoAdvance = false
        for (by in KEYBOARD) {
            keyboard(by)
            assertTrue("The field is over the keyboard at $height", isInSight(FIELD))
        }
        val there = top(0)
        assertNotEquals("It had to be moved", 0f, there)
        repeat(40) {
            frames(1)
            assertEquals("Still, ${it + 1} frames after the keyboard", there, top(0))
        }
    }

    /** With motion off Compose's own way is there in one frame, and what's done here came on top of it. */
    @Test
    fun withMotionOffTheFieldIsOverTheKeyboardAndNoFurther() {
        motion.scaleFactor = 0f
        page()
        assertTheFieldEndsOnTheKeyboard()
    }

    /** One that's scrolled from its foot has the field go along with the keyboard by itself. */
    @Test
    fun aPageFromItsFootGoesNoFurtherEither() {
        page(fromItsFoot = true)
        rule.runOnIdle { scope.launch { (state as ScrollState).run { scrollTo(maxValue) } } }
        assertTheFieldEndsOnTheKeyboard()
    }

    private fun assertTheFieldEndsOnTheKeyboard() {
        rule.runOnIdle { field.requestFocus() }
        rule.waitForIdle()
        assertEquals("The field is the last that's whole", height.toFloat(), top(FIELD) + ROW, 1f)
        KEYBOARD.forEach {
            rule.runOnUiThread { height -= it }
            rule.waitForIdle()
            assertEquals("Its foot is on the keyboard's top at $height", height.toFloat(), top(FIELD) + ROW, 1f)
        }
    }

    /** The row under the finger is the one that's tapped, however far the keyboard has come meanwhile. Then the field is brought over it. */
    @Test
    fun aTapCountsWhileTheKeyboardComesUp() {
        page()
        rule.runOnIdle { field.requestFocus() }
        rule.waitForIdle()
        for (after in KEYBOARD.indices) {
            taps.fill(0)
            rule.runOnUiThread { height = HEIGHT }
            rule.runOnIdle { scope.launch { (state as ScrollState).scrollTo(0) } }
            rule.waitForIdle()
            rule.mainClock.autoAdvance = false
            KEYBOARD.take(after).forEach(::keyboard)
            // The one over the field: it's in sight for as long as the field is.
            val row = FIELD - 1
            val at = Offset(100f, top(row) + ROW / 2)
            rule.onNodeWithTag(PAGE).performTouchInput { down(at) }
            val held = top(0)
            KEYBOARD.drop(after).take(2).forEach(::keyboard)
            assertEquals("Held still under the finger", held, top(0))
            rule.onNodeWithTag(PAGE).performTouchInput { up() }
            KEYBOARD.drop(after + 2).forEach(::keyboard)
            rule.mainClock.autoAdvance = true
            rule.waitForIdle()
            assertEquals("A tap $after frames after the keyboard", 1, taps[row])
            assertEquals(1, taps.sum())
            assertTrue("The field is over the keyboard after all", isInSight(FIELD))
        }
    }

    /** One the person has scrolled away from stays where they left it. */
    @Test
    fun aFieldThatIsOutOfSightStaysThere() {
        page()
        rule.runOnIdle { field.requestFocus() }
        rule.runOnIdle { scope.launch { (state as ScrollState).scrollTo(1_000) } }
        rule.waitForIdle()
        val left = top(0)
        rule.mainClock.autoAdvance = false
        KEYBOARD.forEach(::keyboard)
        frames(30)
        assertEquals(left, top(0))
    }

    /** The state says so, and the logger puts the keyboard away by it. */
    private fun assertADragIsHeardOf(interactions: Flow<Interaction>) {
        var heard = 0
        rule.runOnIdle { scope.launch { interactions.collect { if (it is DragInteraction.Start) heard++ } } }
        rule.runOnIdle { scope.launch { far.bringIntoView() } }
        rule.waitForIdle()
        assertEquals("The app has moved it", 0, heard)
        rule.onNodeWithTag(PAGE).performTouchInput { swipeDown() }
        rule.runOnIdle { assertEquals("A finger has", 1, heard) }
    }

    @Test
    fun aDragOfAPageIsHeardOf() {
        page()
        assertADragIsHeardOf((state as ScrollState).interactionSource.interactions)
    }

    @Test
    fun aDragOfAListIsHeardOf() {
        list()
        assertADragIsHeardOf((state as LazyListState).interactionSource.interactions)
    }

    /** With a keyboard on a desk: a list has only the rows in sight, and Tab goes on to those that aren't there yet. */
    @Test
    fun tabGoesThroughAllOfAList() {
        lateinit var focus: FocusManager
        rule.setContent {
            focus = LocalFocusManager.current
            MacroTheme {
                PageList(Modifier.fillMaxWidth().height(height.dp).testTag(PAGE)) {
                    items(ROWS) {
                        Box(
                            Modifier
                                .fillMaxWidth()
                                .height(ROW.dp)
                                .testTag("row.$it")
                                .clickable {},
                        )
                    }
                }
            }
        }
        rule.waitForIdle()
        useTheKeys()
        rule.onNodeWithTag("row.0").requestFocus()
        val (down, up) = FocusDirection.Next to FocusDirection.Previous
        for ((to, row) in (1 until ROWS).map { down to it } + (ROWS - 2 downTo 0).map { up to it }) {
            rule.runOnIdle { focus.moveFocus(to) }
            rule.waitForIdle()
            rule.onNodeWithTag("row.$row").assertIsFocused()
            assertTrue("Row $row is in sight", isInSight(row))
        }
    }

    /** The first touch after the keys finds the list's own scroller at work, and has the other one from the next frame on: it isn't let go of. */
    @Test
    fun aFingerAfterTheKeysHasTheList() {
        list()
        useTheKeys()
        rule.waitForIdle()
        rule.onNodeWithTag(PAGE).performTouchInput { down(center) }
        byTouch()
        rule.waitForIdle()
        rule.onNodeWithTag(PAGE).performTouchInput { moveBy(Offset(0f, -viewConfiguration.touchSlop - 1f)) }
        rule.waitForIdle()
        val taken = top(0)
        repeat(5) { rule.onNodeWithTag(PAGE).performTouchInput { moveBy(Offset(0f, -10f)) } }
        rule.waitForIdle()
        assertEquals("It goes with the finger", taken - 50f, top(0), 1f)
        rule.onNodeWithTag(PAGE).performTouchInput { up() }
        rule.waitForIdle()
        assertEquals("And a drag is no tap", 0, taps.sum())
    }

    /** A screen reader scrolls it, and a list can be gone through by its items. */
    @Test
    fun aListIsScrolledWithoutAFinger() {
        list()
        rule.onNodeWithTag(PAGE).performSemanticsAction(SemanticsActions.ScrollBy) { val _ = it(0f, 200f) }
        rule.waitForIdle()
        assertEquals(-200f, top(0), 1f)
        rule.onNodeWithTag(PAGE).performScrollToIndex(0)
        assertEquals(0f, top(0))
    }

    private companion object {
        const val PAGE = "page"
        const val ROWS = 40
        const val ROW = 48
        const val HEIGHT = 480
        const val DOCK = 120

        /** What a page is scrolled by to have the row at its foot cut, with this much of it in sight. */
        const val CUT = 20

        /** The last that's whole in sight, and one a long way down. */
        const val FIELD = 9
        const val FAR = 30

        /** What the keyboard takes in each frame of its way up. */
        val KEYBOARD = listOf(4, 12, 24, 36, 44, 40, 30, 20, 12, 6, 3, 1)

        /** As long as Android's own takes. */
        val SLOW_KEYBOARD = listOf(2, 6, 12, 18, 24, 28, 28, 26, 22, 18, 14, 12, 9, 6, 4, 2, 1)
    }
}
