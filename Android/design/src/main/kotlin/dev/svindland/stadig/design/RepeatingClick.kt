package dev.svindland.stadig.design

import androidx.compose.foundation.LocalIndication
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.PressInteraction
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.Role
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.filterIsInstance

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

/** Whether the press under way has stepped already, so lifting the finger isn't one more. */
private class Held {
    var repeated = false
}

/**
 * A button that repeats while it's held: a tap is one [onClick] as ever, a hold calls it again and again until the finger
 * lifts or slides off, or the button leaves the screen. A screen reader's activation has no press, so it is one call.
 */
@Composable
fun Modifier.repeatingClickable(onClick: () -> Unit): Modifier {
    // The newest, for a caller whose step reads the value the last step left.
    val click by rememberUpdatedState(onClick)
    val interactions = remember { MutableInteractionSource() }
    val held = remember { Held() }
    LaunchedEffect(interactions) {
        // Whatever follows a press (its release, its cancel) ends the loop the press started.
        interactions.interactions.filterIsInstance<PressInteraction>().collectLatest { interaction ->
            when (interaction) {
                is PressInteraction.Press -> {
                    held.repeated = false
                    var steps = 0
                    while (true) {
                        delay(repeatWaitMillis(steps))
                        held.repeated = true
                        click()
                        steps++
                    }
                }

                // No click follows a cancelled press to clear it.
                is PressInteraction.Cancel -> {
                    held.repeated = false
                }

                is PressInteraction.Release -> {}
            }
        }
    }
    return clickable(interactionSource = interactions, indication = LocalIndication.current, role = Role.Button) {
        if (!held.repeated) click()
        held.repeated = false
    }
}
