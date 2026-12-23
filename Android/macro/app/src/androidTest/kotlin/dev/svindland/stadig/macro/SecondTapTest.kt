package dev.svindland.stadig.macro

import android.os.SystemClock
import android.view.MotionEvent
import android.view.View
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.test.core.app.ActivityScenario
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.design.ignoringSecondTap
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith

/**
 * `ignoringSecondTap` when the main thread is too busy to handle a touch as it's made: what counts is when the finger came down.
 * In a window of its own by the phone's clock, with touches stamped as the system stamps them, since a Compose test's clock
 * stands still while the main thread is held up.
 */
@RunWith(AndroidJUnit4::class)
class SecondTapTest {
    private lateinit var scenario: ActivityScenario<ComponentActivity>
    private lateinit var window: View
    private var step by mutableIntStateOf(0)
    private var presses = 0

    /** The step on the page, and when it got there. */
    @Volatile private var shown = -1 to 0L

    @Before
    fun aButtonOverTheWholePage() {
        scenario = ActivityScenario.launch(ComponentActivity::class.java)
        scenario.onActivity { activity ->
            window = activity.window.decorView
            activity.setContent {
                val now = step
                Box(Modifier.fillMaxSize().ignoringSecondTap(now).clickable { presses++ })
                SideEffect { shown = now to SystemClock.uptimeMillis() }
            }
        }
        waitFor(step = 0)
    }

    @After
    fun close() = scenario.close()

    @Test
    fun aTapMadeInGoodTimeIsTakenAfterAStall() {
        onMain { step = 1 }
        val arrived = waitFor(step = 1)
        // Held up until after the tap was made, and handling it is the next thing done.
        onMain {
            sleepUntil(arrived + LONG_AFTER + 50)
            tap(at = arrived + LONG_AFTER)
        }
        assertEquals(1, presses)
    }

    @Test
    fun aDoubleTapsSecondHalfIsDroppedAfterAStall() {
        val before = SystemClock.uptimeMillis()
        onMain { step = 1 }
        val arrived = waitFor(step = 1)
        // Held up until a double tap's time has long gone, and all that came due meanwhile goes first.
        onMain { sleepUntil(arrived + LONG_AFTER) }
        onMain { tap(at = before + 100) }
        assertEquals(0, presses)
        // The button is only passing over that one.
        onMain { tap(at = SystemClock.uptimeMillis()) }
        assertEquals(1, presses)
    }

    /** Waits for [step] to be on the page, and gives when it got there. */
    private fun waitFor(step: Int): Long {
        val end = SystemClock.uptimeMillis() + 30_000
        while (shown.first != step) {
            assertTrue("Step $step never showed", SystemClock.uptimeMillis() < end)
            SystemClock.sleep(10)
        }
        return shown.second
    }

    private fun sleepUntil(time: Long) = SystemClock.sleep((time - SystemClock.uptimeMillis()).coerceAtLeast(0))

    /** A finger down and up in the middle of the page, by the system's clock [at] that time, handled now. */
    private fun tap(at: Long) {
        for ((action, time) in listOf(MotionEvent.ACTION_DOWN to at, MotionEvent.ACTION_UP to at + 10)) {
            val touch = MotionEvent.obtain(at, time, action, window.width / 2f, window.height / 2f, 0)
            window.dispatchTouchEvent(touch)
            touch.recycle()
        }
    }

    private fun onMain(body: () -> Unit) = InstrumentationRegistry.getInstrumentation().runOnMainSync(body)

    private companion object {
        /** Longer after a step's arrival than a double tap has for its second half (300 ms). */
        const val LONG_AFTER = 400L
    }
}
