package dev.svindland.stadig.lift

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.click
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTouchInput
import dev.svindland.stadig.design.InkStepper
import dev.svindland.stadig.design.InkStepperRow
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test

/**
 * A held − or +, as iOS's `buttonRepeatBehavior` paces it: nothing for half a second, then a step every half second up to five,
 * every tenth of a second up to twenty, and twice that fast from there. The clock here is the test's, moved by hand.
 */
class StepperHoldTest {
    @get:Rule
    val rule = createComposeRule()

    /** When each plus step came, on the test's clock. */
    private val ups = mutableListOf<Long>()
    private val up get() = ups.size
    private var down = 0
    private var shown by mutableStateOf(true)

    private fun content(row: Boolean = false) {
        rule.mainClock.autoAdvance = false
        rule.setContent {
            if (!shown) return@setContent
            if (row) {
                InkStepperRow("8", "Reps", onMinus = {
                    down++
                }, onPlus = { ups += rule.mainClock.currentTime }, onEntry = {}, tag = "s")
            } else {
                InkStepper(
                    "8",
                    "Reps",
                    onMinus = { down++ },
                    onPlus = { ups += rule.mainClock.currentTime },
                    onEntry = {},
                    tag = "s",
                )
            }
        }
        advance(FRAME)
    }

    private fun advance(millis: Long) = rule.mainClock.advanceTimeBy(millis)

    private fun press(tag: String) = rule.onNodeWithTag(tag).performTouchInput { down(center) }

    private fun release(tag: String) {
        rule.onNodeWithTag(tag).performTouchInput { up() }
        advance(FRAME)
    }

    @Test
    fun aTapIsOneStep() {
        content()
        rule.onNodeWithTag("s.plus").performTouchInput { click() }
        advance(2_000)
        assertEquals(1, up)
        rule.onNodeWithTag("s.minus").performTouchInput { click() }
        advance(2_000)
        assertEquals(1, down)
    }

    @Test
    fun holdingRepeatsFasterAsItGoesAndStopsOnRelease() {
        content()
        val pressed = rule.mainClock.currentTime
        press("s.plus")
        advance(400)
        assertEquals("Nothing before half a second", 0, up)
        advance(4_600)
        assertEquals("The first step", 500.0, (ups.first() - pressed).toDouble(), FRAME_SLACK)
        val gaps = ups.zipWithNext { a, b -> b - a }
        assertEquals("Every half second up to five", List(4) { 500L }, gaps.take(4))
        assertEquals("Then ten a second up to twenty", List(15) { 100L }, gaps.drop(4).take(15))
        assertEquals("Then twenty a second", setOf(50L), gaps.drop(19).toSet())
        release("s.plus")
        val released = up
        advance(3_000)
        assertEquals("Letting go stops it, and adds no step of its own", released, up)
        // The next tap is one step again.
        rule.onNodeWithTag("s.plus").performTouchInput { click() }
        advance(1_000)
        assertEquals(released + 1, up)
    }

    @Test
    fun theQuietRowsButtonsRepeatToo() {
        content(row = true)
        press("s.minus")
        advance(1_100)
        assertEquals(2, down)
        release("s.minus")
        advance(2_000)
        assertEquals(2, down)
    }

    @Test
    fun aScreenReadersActivationIsOneStepEvenAfterAHoldSlidOff() {
        content()
        press("s.plus")
        advance(600)
        assertEquals(1, up)
        // The finger slides off the button and lifts there: the press is cancelled.
        rule.onNodeWithTag("s.plus").performTouchInput {
            moveBy(Offset(0f, height * 4f))
            up()
        }
        advance(2_000)
        assertEquals(1, up)
        rule.onNodeWithTag("s.plus").performSemanticsAction(SemanticsActions.OnClick)
        advance(2_000)
        assertEquals(2, up)
    }

    @Test
    fun leavingTheScreenStopsIt() {
        content()
        press("s.plus")
        advance(600)
        assertEquals(1, up)
        rule.runOnIdle { shown = false }
        advance(3_000)
        assertEquals(1, up)
    }

    private companion object {
        const val FRAME = 100L

        /** A press reaches the button within a couple of frames. */
        const val FRAME_SLACK = 40.0
    }
}
