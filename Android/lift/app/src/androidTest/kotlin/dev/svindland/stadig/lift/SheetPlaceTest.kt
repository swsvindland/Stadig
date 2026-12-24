package dev.svindland.stadig.lift

import android.view.WindowInsets
import androidx.activity.ComponentActivity
import androidx.activity.OnBackPressedDispatcher
import androidx.activity.compose.LocalOnBackPressedDispatcherOwner
import androidx.activity.compose.setContent
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.MotionDurationScale
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.layout.findRootCoordinates
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.hasAnyDescendant
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.isRoot
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.unit.dp
import androidx.test.core.app.ActivityScenario
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.PageSheet
import dev.svindland.stadig.design.StadigTheme
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test

/**
 * Where a sheet comes to rest when what's in it grows or shrinks as it moves, as it does when an answer comes while it opens: with its foot
 * at the foot of the window. A change in the last frame of the motion left it where it belonged before, for good.
 *
 * Each test makes its change in the middle of the motion and in every frame around its last.
 */
class SheetPlaceTest {
    /** How long motion takes: 0 is what "Remove animations" makes it. */
    private class Motion : MotionDurationScale {
        override var scaleFactor = 1f
    }

    private val motion = Motion()

    @get:Rule
    val rule = createEmptyComposeRule(motion)

    private lateinit var scenario: ActivityScenario<ComponentActivity>
    private var open by mutableStateOf(false)
    private var body by mutableIntStateOf(SHORT)
    private var foot by mutableIntStateOf(FOOT)
    private var typing by mutableStateOf(false)

    /** How often the sheet has said that it's gone, and whether any of it was seen after that. */
    private var closed by mutableIntStateOf(0)
    private var cameBack = false

    /** The sheet's window's own. A key would wait for the window to have the focus, and that comes by the phone's clock. */
    private var back: OnBackPressedDispatcher? = null

    @Before
    fun host() {
        scenario = ActivityScenario.launch(ComponentActivity::class.java)
        scenario.onActivity { it.setContent { StadigTheme(accent = Ink.lift) { if (open) Sheet() } } }
    }

    @After
    fun close() = scenario.close()

    @Composable
    private fun Sheet() {
        val gone: () -> Unit = { closed++ }
        // Whose sheet it is may take a while to let go of it.
        LaunchedEffect(closed > 0) {
            if (closed == 0) return@LaunchedEffect
            repeat(A_WHILE) { withFrameNanos {} }
            open = false
        }
        PageSheet("sheet", "Cancel", "sheet.cancel", onBar = gone, onDismiss = gone, foot = {
            Box(Modifier.testTag("foot").fillMaxWidth().height(foot.dp))
        }) {
            back = LocalOnBackPressedDispatcherOwner.current?.onBackPressedDispatcher
            val seen =
                Modifier.onGloballyPositioned {
                    if (closed > 0 && it.positionInRoot().y < it.findRootCoordinates().size.height) cameBack = true
                }
            Box(seen.fillMaxWidth().height(body.dp))
            if (typing) {
                val focus = remember { FocusRequester() }
                LaunchedEffect(Unit) { focus.requestFocus() }
                BasicTextField(
                    "",
                    {},
                    Modifier
                        .testTag("field")
                        .focusRequester(focus)
                        .fillMaxWidth()
                        .height(48.dp),
                )
            }
        }
    }

    private fun goBack() = rule.runOnUiThread { checkNotNull(back).onBackPressed() }

    private fun isThere() = rule.onAllNodesWithTag("sheet").fetchSemanticsNodes().isNotEmpty()

    private fun top() =
        rule
            .onNodeWithTag("sheet")
            .fetchSemanticsNode()
            .positionInRoot.y

    /** How far the sheet's foot ends over the window's: less than nothing for one that's under the edge. */
    private fun under(): Float {
        val window = rule.onNode(isRoot() and hasAnyDescendant(hasTestTag("sheet"))).fetchSemanticsNode()
        val foot = rule.onNodeWithTag("foot").fetchSemanticsNode()
        return window.size.height - foot.positionInRoot.y - foot.size.height
    }

    private fun frames(count: Int) = repeat(count) { rule.mainClock.advanceTimeByFrame() }

    /** Opens the sheet with [height] in it, and stops the clock [after] so many frames of its motion. */
    private fun openFor(
        after: Int,
        height: Int = SHORT,
    ) {
        rule.mainClock.autoAdvance = true
        rule.runOnIdle {
            open = false
            foot = FOOT
            closed = 0
            cameBack = false
        }
        rule.waitForIdle()
        rule.mainClock.autoAdvance = false
        rule.runOnUiThread {
            body = height
            open = true
        }
        frames(after)
    }

    private fun comeToRest() {
        rule.mainClock.advanceTimeBy(LONG_ENOUGH)
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
    }

    /** Where the sheet's foot belongs. */
    private fun rests(): Float {
        openFor(0)
        comeToRest()
        return under()
    }

    /** The middle of a motion, and each frame around its last, which comes a while after the one that moves anything to be seen. */
    private fun ofThisMotion(): List<Int> {
        var last = top()
        var end = 0
        for (frame in 1..MOST_FRAMES) {
            frames(1)
            val now = if (isThere()) top() else last
            if (now != last) end = frame
            last = now
        }
        assertTrue("It never stands still", end < MOST_FRAMES)
        return listOf(end / 2) + SETTLING.map { end + it }
    }

    private fun ofItsOpening(height: Int = SHORT): List<Int> {
        openFor(1, height)
        return ofThisMotion()
    }

    private fun assertRests(
        belongs: Float,
        said: String,
    ) {
        comeToRest()
        assertTrue("Gone, $said", isThere())
        assertEquals(said, belongs, under(), 1f)
        assertEquals("Told, $said", 0, closed)
    }

    private fun assertStaysClosed(said: String) {
        comeToRest()
        assertFalse("It's there, $said", isThere())
        assertFalse("It came back, $said", cameBack)
        assertEquals("Told, $said", 1, closed)
    }

    @Test
    fun aSheetThatGrowsStandsOnTheWindowsFoot() {
        val belongs = rests()
        for (frame in ofItsOpening()) {
            openFor(frame)
            rule.runOnUiThread { body = TALL }
            assertRests(belongs, "grown in frame $frame")
        }
    }

    @Test
    fun aSheetThatShrinksStandsOnTheWindowsFoot() {
        val belongs = rests()
        for (frame in ofItsOpening(TALL)) {
            openFor(frame, TALL)
            rule.runOnUiThread { body = SHORT }
            assertRests(belongs, "shrunk in frame $frame")
        }
    }

    /** As under a keyboard that's coming up: a little more in each frame. The foot grows in its place, so that it's by the test's clock. */
    @Test
    fun aSheetThatGrowsBitByBitStandsOnTheWindowsFoot() {
        val belongs = rests()
        for (frame in ofItsOpening()) {
            for (steps in listOf(1, STEPS)) {
                openFor(maxOf(0, frame - steps + 1))
                repeat(steps) {
                    rule.runOnUiThread { foot += KEYBOARD / steps }
                    frames(1)
                }
                assertRests(belongs, "$steps steps, the last in frame $frame")
            }
        }
    }

    /** The keyboard itself, which comes up by the phone's clock as the sheet opens. */
    @Test
    fun aSheetThatOpensWithItsFieldFocusedStandsOnTheKeyboard() {
        val belongs = rests()
        rule.runOnIdle { open = false }
        rule.waitForIdle()
        typing = true
        rule.runOnIdle { open = true }
        rule.waitForTheKeyboard(scenario, "foot")
        rule.waitForIdle()
        var keyboard = 0
        var bars = 0
        scenario.onActivity {
            val insets = it.window.decorView.rootWindowInsets
            keyboard = insets.getInsets(WindowInsets.Type.ime()).bottom
            bars = insets.getInsets(WindowInsets.Type.navigationBars()).bottom
        }
        assertEquals("The keyboard is $keyboard high", belongs + maxOf(0, keyboard - bars), under(), 1f)
    }

    /**
     * A finger takes the open sheet a little down and holds it there while it grows. Material takes a drag only once the sheet has come up,
     * and repeats the last bit of one as what's in the sheet changes its height, so that's a pixel here.
     */
    private fun hold() {
        openFor(0)
        comeToRest()
        rule.mainClock.autoAdvance = false
        rule.onNodeWithTag("sheet").performTouchInput {
            down(topCenter)
            moveBy(Offset(0f, viewConfiguration.touchSlop + 1))
            moveBy(Offset(0f, 30f))
            moveBy(Offset(0f, 1f))
        }
        frames(2)
        val held = top()
        for (more in 1..3) {
            rule.runOnUiThread { body += 1 }
            frames(4)
            assertEquals("Grown $more times under the finger, it moves", held + more, top(), 1f)
        }
    }

    private fun letGo() =
        rule.onNodeWithTag("sheet").performTouchInput {
            // Long enough at rest to be no fling.
            advanceEventTime(500)
            moveBy(Offset(0f, 0f))
            up()
        }

    private fun ofItsWayBack(): List<Int> {
        hold()
        letGo()
        return ofThisMotion()
    }

    private fun swipeAway() =
        rule.onNodeWithTag("sheet").performTouchInput {
            down(topCenter)
            repeat(4) { moveBy(Offset(0f, height / 4f)) }
            up()
        }

    @Test
    fun aSheetUnderAFingerIsLeftToItAndThenGoesToItsPlace() {
        val belongs = rests()
        for (frame in ofItsWayBack()) {
            hold()
            letGo()
            frames(frame)
            rule.runOnUiThread { body = TALL }
            assertRests(belongs, "let go of, and grown $frame frames later")
        }
    }

    @Test
    fun aSheetThatHasGrownIsStillSwipedAway() {
        for (frame in ofItsWayBack()) {
            for (later in 0..1) {
                hold()
                letGo()
                frames(frame)
                rule.runOnUiThread { body = TALL }
                frames(later)
                swipeAway()
                assertStaysClosed("swiped away $later frames after it grew, $frame frames after it was let go of")
            }
        }
    }

    /** What closes it comes a frame after it has grown, or in the same one. */
    private fun assertCloses(
        said: String,
        close: () -> Unit,
    ) {
        for (frame in ofItsOpening()) {
            for (later in 0..1) {
                openFor(frame)
                rule.runOnUiThread { body = TALL }
                frames(later)
                close()
                assertStaysClosed("$said $later frames after it grew in frame $frame")
            }
        }
    }

    @Test
    fun aSheetThatHasGrownIsStillClosedByItsWord() =
        assertCloses("cancelled") {
            rule.onNodeWithTag("sheet.cancel").performClick()
        }

    @Test
    fun aSheetThatHasGrownIsStillClosedByBack() = assertCloses("backed out of") { goBack() }

    @Test
    fun aSheetThatGrowsOnItsWayDownStaysClosed() {
        openFor(0)
        comeToRest()
        rule.mainClock.autoAdvance = false
        rule.onNodeWithTag("sheet.cancel").performClick()
        val frames = ofThisMotion()
        for (frame in frames) {
            openFor(0)
            comeToRest()
            rule.mainClock.autoAdvance = false
            rule.onNodeWithTag("sheet.cancel").performClick()
            frames(frame)
            rule.runOnUiThread { body = TALL }
            assertStaysClosed("grown $frame frames into its way down")
        }
    }

    /** All of it over again with animations off, where a motion is a frame long. */
    @Test
    fun withoutMotionItStandsOnTheWindowsFootToo() {
        motion.scaleFactor = 0f
        val belongs = rests()
        for (frame in 0..6) {
            openFor(frame)
            rule.runOnUiThread { body = TALL }
            assertRests(belongs, "grown in frame $frame")
            openFor(frame, TALL)
            rule.runOnUiThread { body = SHORT }
            assertRests(belongs, "shrunk in frame $frame")
        }
        for (frame in 2..6) {
            openFor(frame)
            rule.runOnUiThread { body = TALL }
            frames(1)
            goBack()
            assertStaysClosed("backed out of after frame $frame")
        }
    }

    private companion object {
        /** Heights, in dp: what's in the sheet as it opens and once the answer is there, its foot, and what a keyboard takes. */
        const val SHORT = 40
        const val TALL = 300
        const val FOOT = 40
        const val KEYBOARD = 240

        /** How many frames the keyboard takes to come up. */
        const val STEPS = 8

        /** For about how many frames a motion goes on by less than a pixel: 11 for a tall sheet, 15 for a short one. */
        val SETTLING = 10..16

        const val A_WHILE = 20
        const val MOST_FRAMES = 90
        const val LONG_ENOUGH = 1_200L
    }
}
