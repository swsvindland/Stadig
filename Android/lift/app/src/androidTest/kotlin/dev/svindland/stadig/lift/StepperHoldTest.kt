package dev.svindland.stadig.lift

import android.os.SystemClock
import android.view.InputDevice
import android.view.MotionEvent
import android.view.View
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.click
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTouchInput
import dev.svindland.stadig.design.InkStepper
import dev.svindland.stadig.design.InkStepperRow
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.StandardTestDispatcher
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test

/**
 * A held − or +, as iOS's `buttonRepeatBehavior` paces it: nothing for half a second, then a step every half second up to five,
 * every tenth of a second up to twenty, and twice that fast from there. The clock here is the test's, moved by hand.
 */
@OptIn(ExperimentalCoroutinesApi::class)
class StepperHoldTest {
    /** The test's own dispatcher, for its scheduler: it can bring a wait to its end without running what was waiting. */
    private val dispatcher = StandardTestDispatcher()

    @get:Rule
    val rule = createComposeRule(dispatcher)

    /** When each plus step came, on the test's clock. */
    private val ups = mutableListOf<Long>()
    private val up get() = ups.size
    private var down = 0
    private lateinit var view: View
    private var shown by mutableStateOf(true)

    /** [scrolling] puts the stepper in a scrolling column, as the session's dock is, where Compose holds a press back a moment. */
    private fun content(
        row: Boolean = false,
        scrolling: Boolean = false,
    ) {
        val minus: () -> Unit = { down++ }
        val plus: () -> Unit = { ups += rule.mainClock.currentTime }
        rule.mainClock.autoAdvance = false
        rule.setContent {
            view = LocalView.current
            if (!shown) return@setContent
            Column(if (scrolling) Modifier.verticalScroll(rememberScrollState()) else Modifier) {
                if (row) {
                    InkStepperRow("8", "Reps", onMinus = minus, onPlus = plus, onEntry = {}, tag = "s")
                } else {
                    InkStepper("8", "Reps", onMinus = minus, onPlus = plus, onEntry = {}, tag = "s")
                }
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

    @Test
    fun inAScrollingColumnTheFirstRepeatIsStillTimedFromTheFinger() {
        content(scrolling = true)
        val pressed = rule.mainClock.currentTime
        press("s.plus")
        advance(1_040)
        assertEquals("Two steps in a hold of just over a second", 2, up)
        assertEquals("The first step", 500.0, (ups.first() - pressed).toDouble(), FRAME_SLACK)
        release("s.plus")
        advance(2_000)
        assertEquals(2, up)
    }

    @Test
    fun inAScrollingColumnAQuickTapAfterAHoldCounts() {
        content(scrolling = true)
        press("s.plus")
        advance(700)
        release("s.plus")
        val held = up
        rule.onNodeWithTag("s.plus").performTouchInput { click() }
        advance(1_000)
        assertEquals(held + 1, up)
    }

    @Test
    fun aScreenReadersActivationAfterAHoldCounts() {
        content(scrolling = true)
        press("s.plus")
        advance(700)
        release("s.plus")
        val held = up
        rule.onNodeWithTag("s.plus").performSemanticsAction(SemanticsActions.OnClick)
        advance(1_000)
        assertEquals(held + 1, up)
    }

    /**
     * A finger that lifts just as a step falls due is one step, and so is the tap after it, whichever side of the step the
     * finger came up. `performTouchInput` lets the clock's due work run before it lifts, which hides the case that matters on
     * a phone: the wait has run out and the lift is handled before the loop is. So the lift goes to the view here, on the UI
     * thread, in the same turn that moves the clock, a millisecond further each time across the first step.
     */
    @Test
    fun aReleaseAsAStepFallsDueAddsNoSecondStepAndLosesNoTap() {
        content()
        sweep()
    }

    @Test
    fun aReleaseAsAStepFallsDueIsSafeInAScrollingColumnToo() {
        content(scrolling = true)
        sweep()
    }

    private fun sweep() {
        val at =
            rule
                .onNodeWithTag("s.plus")
                .fetchSemanticsNode()
                .boundsInRoot.center
        val wrong = mutableListOf<String>()
        for (held in 480L..620L) {
            ups.clear()
            val downTime = SystemClock.uptimeMillis()

            fun touch(
                action: Int,
                after: Long,
            ) {
                val event = MotionEvent.obtain(downTime, downTime + after, action, at.x, at.y, 0)
                event.source = InputDevice.SOURCE_TOUCHSCREEN
                view.dispatchTouchEvent(event)
                event.recycle()
            }
            rule.runOnUiThread { touch(MotionEvent.ACTION_DOWN, 0) }
            rule.runOnUiThread {
                // Unlike the rule's clock, this leaves what falls due at the very end of the wait still waiting.
                dispatcher.scheduler.advanceTimeBy(held)
                touch(MotionEvent.ACTION_UP, held)
            }
            advance(200)
            val released = up
            rule.onNodeWithTag("s.plus").performTouchInput { click() }
            advance(200)
            if (released != 1 || up != 2) wrong += "$held ms: +$released then +${up - released}"
        }
        assertEquals(emptyList<String>(), wrong)
    }

    private companion object {
        const val FRAME = 100L

        /** A press reaches the button within a couple of frames. */
        const val FRAME_SLACK = 40.0
    }
}
