package dev.svindland.stadig.design

import androidx.compose.foundation.LocalIndication
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.PressInteraction
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.semantics.Role
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.filterIsInstance
import kotlinx.coroutines.launch

/**
 * How long a held button waits before its next step, after [steps] of them: iOS's pace for
 * `buttonRepeatBehavior(.enabled)`, measured in the iOS 27 simulator (it isn't documented). Half a second to the first step
 * and between the first five, a tenth of a second up to twenty, half that from there.
 */
internal fun repeatWaitMillis(steps: Int): Long =
    when {
        steps < SLOW_STEPS -> SLOW_WAIT_MILLIS
        steps < QUICK_STEPS -> QUICK_WAIT_MILLIS
        else -> FAST_WAIT_MILLIS
    }

private const val SLOW_STEPS = 5
private const val QUICK_STEPS = 20
private const val SLOW_WAIT_MILLIS = 500L
private const val QUICK_WAIT_MILLIS = 100L
private const val FAST_WAIT_MILLIS = 50L

/** A press on a repeating button: the finger's state, and the loop that steps while it's down. */
private class Hold {
    var pressed = false

    /** Whether it has stepped already, so lifting the finger isn't one more. */
    var repeated = false
    var loop: Job? = null
}

/**
 * A button that repeats while it's held: a tap is one [onClick] as ever, a hold calls it again and again until the finger
 * lifts or slides off, or the button leaves the screen. A screen reader's activation has no press, so it is one call.
 *
 * The wait runs from the finger's own touch, since in a scrolling container the press is only told of a moment later, and a
 * step is taken only while the press stands. The click ends the hold itself: the release is told of after the click, and a
 * wait running out in between would step once more.
 */
@Composable
fun Modifier.repeatingClickable(onClick: () -> Unit): Modifier {
    // The newest, for a caller whose step reads the value the last step left.
    val click by rememberUpdatedState(onClick)
    val interactions = remember { MutableInteractionSource() }
    val hold = remember { Hold() }
    // Cancelled when the button leaves the screen, and the loop with it.
    val scope = rememberCoroutineScope()
    LaunchedEffect(interactions) {
        interactions.interactions.filterIsInstance<PressInteraction>().collect { interaction ->
            when (interaction) {
                is PressInteraction.Press -> {
                    hold.pressed = true
                }

                is PressInteraction.Release -> {
                    hold.pressed = false
                }

                // Slid off, or taken by a scroll. No click follows to end the hold.
                is PressInteraction.Cancel -> {
                    hold.pressed = false
                    hold.repeated = false
                    hold.loop?.cancel()
                }
            }
        }
    }
    return clickable(interactionSource = interactions, indication = LocalIndication.current, role = Role.Button) {
        hold.loop?.cancel()
        val stepped = hold.repeated
        hold.repeated = false
        if (!stepped) click()
    }.pointerInput(hold) {
        awaitEachGesture {
            awaitFirstDown(requireUnconsumed = false)
            hold.repeated = false
            hold.loop?.cancel()
            hold.loop =
                scope.launch {
                    var steps = 0
                    while (true) {
                        delay(repeatWaitMillis(steps))
                        // No press by now: a scroll took the finger, or it has lifted.
                        if (!hold.pressed) break
                        hold.repeated = true
                        click()
                        steps++
                    }
                }
        }
    }.standsHere()
}
