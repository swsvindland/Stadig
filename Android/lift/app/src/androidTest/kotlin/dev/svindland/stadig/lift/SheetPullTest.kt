package dev.svindland.stadig.lift

import android.os.SystemClock
import android.view.InputDevice
import android.view.MotionEvent
import androidx.activity.ComponentActivity
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.input.InputMode
import androidx.compose.ui.input.InputModeManager
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.platform.LocalInputModeManager
import androidx.compose.ui.platform.ViewRootForTest
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasScrollAction
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performKeyInput
import androidx.compose.ui.test.performMouseInput
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.pressKey
import androidx.compose.ui.test.requestFocus
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.PageSheet
import dev.svindland.stadig.design.SheetContent
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.design.rememberSheetClosing
import dev.svindland.stadig.design.standsAtTheFoot
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test

/** What pulls a sheet down whose page is at its top: what's touching the screen, and nothing that scrolls the page without that. */
@OptIn(ExperimentalTestApi::class, ExperimentalMaterial3Api::class)
class SheetPullTest {
    @get:Rule(order = 0)
    val hardware = KeyboardRule()

    @get:Rule(order = 1)
    val rule = createAndroidComposeRule<ComponentActivity>()

    private var isUp by mutableStateOf(true)
    private lateinit var modes: InputModeManager
    private lateinit var scope: CoroutineScope
    private val pressed = mutableListOf<Int>()

    @Composable
    private fun Rows() {
        modes = LocalInputModeManager.current
        scope = rememberCoroutineScope()
        for (row in 0 until 20) {
            Box(
                Modifier
                    .testTag("row $row")
                    .fillMaxWidth()
                    .height(80.dp)
                    .clickable { pressed += row },
            )
        }
    }

    private fun show() {
        rule.setContent {
            StadigTheme(accent = Ink.macro) {
                if (isUp) {
                    PageSheet(
                        "sheet",
                        "Done",
                        "sheet.bar",
                        onBar = {},
                        onDismiss = { isUp = false },
                    ) { Rows() }
                }
            }
        }
        rule.waitForIdle()
    }

    /** A question's sheet, or a list's, which isn't a [PageSheet]. */
    private fun showAnother() {
        rule.setContent {
            StadigTheme(accent = Ink.macro) {
                val closing = rememberSheetClosing()
                if (isUp) {
                    ModalBottomSheet(
                        onDismissRequest = { closing.dismissed { isUp = false } },
                        modifier = Modifier.standsAtTheFoot(closing),
                        sheetState = closing.state,
                        sheetGesturesEnabled = closing.takesDrags,
                    ) {
                        SheetContent {
                            Column(Modifier.testTag("sheet").verticalScroll(rememberScrollState())) { Rows() }
                        }
                    }
                }
            }
        }
        rule.waitForIdle()
    }

    private fun page() = rule.onNode(hasScrollAction() and (hasAnyAncestor(hasTestTag("sheet")) or hasTestTag("sheet")))

    private fun scrolled(): Float =
        page()
            .fetchSemanticsNode()
            .config[SemanticsProperties.VerticalScrollAxisRange]
            .value()

    private fun top(): Float =
        rule
            .onNodeWithTag("sheet")
            .fetchSemanticsNode()
            .positionInWindow.y

    private fun isThere() = rule.onAllNodesWithTag("sheet").fetchSemanticsNodes().isNotEmpty()

    private fun px(dp: Int) = with(rule.density) { dp.dp.toPx() }

    /** As a screen reader has a page go on, or back, by as much as it's high. */
    private fun scrollBy(dp: Int) {
        page().performSemanticsAction(SemanticsActions.ScrollBy) { val _ = it(0f, px(dp)) }
        rule.waitForIdle()
    }

    private fun assertStaysWhile(whatScrollsIt: () -> Unit) {
        val before = top()
        scrollBy(100)
        assertEquals(px(100), scrolled(), 1f)
        whatScrollsIt()
        rule.waitForIdle()
        assertEquals("It's at its top", 0f, scrolled(), 0f)
        assertEquals("The sheet stays", before, top(), 0.5f)
    }

    @Test
    fun aReadersScrollLeavesItWhereItIs() {
        show()
        // A finger that has been there is gone.
        rule.onNodeWithTag("row 1").performClick()
        assertStaysWhile { scrollBy(-400) }
    }

    @Test
    fun soItDoesASheetOfAnotherKind() {
        showAnother()
        assertStaysWhile { scrollBy(-400) }
    }

    @Test
    fun aWheelLeavesItWhereItIs() {
        show()
        assertStaysWhile {
            page().performMouseInput {
                moveTo(center)
                repeat(10) { scroll(-3f) }
            }
        }
    }

    @Test
    fun theKeysLeaveItWhereItIs() {
        show()
        rule.runOnUiThread { modes.requestInputMode(InputMode.Keyboard) }
        rule.onNodeWithTag("row 2").requestFocus()
        assertStaysWhile { repeat(3) { rule.onNodeWithTag("row 2").performKeyInput { pressKey(Key.PageUp) } } }
        rule.onNodeWithTag("row 2").performKeyInput { repeat(2) { pressKey(Key.DirectionUp) } }
        rule.waitForIdle()
        rule.onNodeWithTag("row 0").assertIsFocused()
        assertEquals(0f, scrolled(), 0f)
    }

    /** Android's long screenshot asks for more of a page until it's told that nothing moved. */
    @Test
    fun atThePagesFootAScrollSaysThatNothingMoved() {
        show()
        scrollBy(2_000)
        scrollBy(-30)
        val before = top()
        assertEquals("What was left", px(30), wentBy(100), 1f)
        assertEquals("Nothing", 0f, wentBy(100), 0f)
        assertEquals("The sheet stays", before, top(), 0.5f)
    }

    /** What the page says it has gone on by, asked for [dp]. */
    private fun wentBy(dp: Int): Float {
        val scroll = page().fetchSemanticsNode().config[SemanticsActions.ScrollByOffset]
        var by: Offset? = null
        rule.runOnUiThread { val _ = scope.launch { by = scroll(Offset(0f, px(dp))) } }
        rule.waitUntil("It has an answer", 5_000) { by != null }
        return checkNotNull(by).y
    }

    /** A finger comes down on the page and goes [dp] down it, a few at a time, and rests there. The sheet goes half as far, Material's own too. */
    private fun drag(dp: Int) =
        page().performTouchInput {
            down(center.copy(y = 20.dp.toPx()))
            repeat(dp / 5) { moveBy(center.copy(x = 0f, y = 5.dp.toPx()), delayMillis = 16) }
            advanceEventTime(500)
            move()
        }

    private fun lift() {
        page().performTouchInput { up() }
        rule.waitForIdle()
    }

    /** Material closes it from 56 dp on. */
    @Test
    fun aFingerPullsItAndLetGoItsBackUpOrGone() {
        show()
        val before = top()
        drag(50)
        assertTrue("It's at ${top()}, from $before", top() > before + px(10))
        lift()
        assertEquals("It's back", before, top(), 0.5f)
        drag(160)
        assertTrue("It's at ${top()}, from $before", top() > before + px(56))
        lift()
        assertFalse(isThere())
    }

    /** Too short to close it by how far it went. */
    @Test
    fun aFlickClosesIt() {
        show()
        page().performTouchInput {
            down(center.copy(y = 20.dp.toPx()))
            repeat(3) { moveBy(center.copy(x = 0f, y = 15.dp.toPx()), delayMillis = 10) }
            up()
        }
        rule.waitForIdle()
        assertFalse(isThere())
    }

    /** Nothing takes the rest of it: a page that still seems to be moving has the next tap stop it, and do nothing else. */
    @Test
    fun aFlingIsOverAtThePagesTop() {
        show()
        scrollBy(300)
        rule.mainClock.autoAdvance = false
        page().performTouchInput {
            down(center.copy(y = 20.dp.toPx()))
            repeat(4) { moveBy(center.copy(x = 0f, y = 40.dp.toPx()), delayMillis = 10) }
            up()
        }
        repeat(300) { if (scrolled() > 0f) rule.mainClock.advanceTimeByFrame() }
        assertEquals("It's at its top", 0f, scrolled(), 0f)
        // What's left of the speed has the sheet go down a little and come back, as Material has it.
        rule.mainClock.advanceTimeBy(500)
        rule.onNodeWithTag("row 1").performClick()
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
        assertEquals(listOf(1), pressed)
        assertTrue(isThere())
    }

    @Test
    fun aDragThatBringsThePageToItsTopGoesOnWithTheSheet() {
        show()
        val before = top()
        scrollBy(100)
        drag(260)
        assertEquals(0f, scrolled(), 0f)
        assertTrue("It's at ${top()}, from $before", top() > before + px(56))
        lift()
        assertFalse(isThere())
    }

    /** They're handed on after the finger has lifted, where the two come at once. */
    @Test
    fun theLastOfADragIsForTheSheetToo() {
        show()
        val before = top()
        rule.mainClock.autoAdvance = false
        stroke(MotionEvent.TOOL_TYPE_FINGER, listOf(0, 30, 80), rests = false)
        rule.mainClock.advanceTimeByFrame()
        assertTrue("It's at ${top()}, from $before", top() > before + px(40))
    }

    @Test
    fun aPenPullsItAsAFingerDoes() {
        show()
        stroke(MotionEvent.TOOL_TYPE_STYLUS, (0..160 step 10).toList(), rests = true)
        rule.waitForIdle()
        assertFalse(isThere())
    }

    /** All of a stroke down the page at once, as far as each of [downs] in dp, as the phone sends one that it was too busy for. */
    private fun stroke(
        tool: Int,
        downs: List<Int>,
        rests: Boolean,
    ) {
        val node = page().fetchSemanticsNode()
        val from = node.positionInRoot
        val start = SystemClock.uptimeMillis()

        fun send(
            action: Int,
            at: Long,
            down: Int,
        ) {
            val pointer =
                MotionEvent.PointerProperties().also {
                    it.id = 0
                    it.toolType = tool
                }
            val place =
                MotionEvent.PointerCoords().also {
                    it.x = from.x + node.size.width / 2
                    it.y = from.y + px(20 + down)
                    it.pressure = 1f
                    it.size = 1f
                }
            val isAPen = tool == MotionEvent.TOOL_TYPE_STYLUS
            val source = if (isAPen) InputDevice.SOURCE_STYLUS else InputDevice.SOURCE_TOUCHSCREEN
            val event =
                MotionEvent.obtain(
                    start,
                    start + at,
                    action,
                    1,
                    arrayOf(pointer),
                    arrayOf(place),
                    0,
                    0,
                    1f,
                    1f,
                    0,
                    0,
                    source,
                    0,
                )
            (node.root as ViewRootForTest).view.dispatchTouchEvent(event)
            event.recycle()
        }
        val end = downs.lastIndex * 16L + if (rests) 500 else 0
        rule.runOnUiThread {
            for ((step, down) in downs.withIndex()) {
                send(if (step == 0) MotionEvent.ACTION_DOWN else MotionEvent.ACTION_MOVE, step * 16L, down)
            }
            if (rests) send(MotionEvent.ACTION_MOVE, end, downs.last())
            send(MotionEvent.ACTION_UP, end, downs.last())
        }
    }
}
