package dev.svindland.stadig.lift.session

import android.os.SystemClock
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Announcement
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.InkSecondaryButton
import dev.svindland.stadig.design.NumeralText
import dev.svindland.stadig.design.Said
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.shared.LiveText
import dev.svindland.stadig.lift.shared.MobilityTestView
import dev.svindland.stadig.lift.shared.REST_GRACE_MILLIS
import kotlinx.coroutines.delay

private const val HOLD_CLOCK_SP = 40

/** Where a hold is: to start, running or held. Its rows are other rows in each, and what's under them moves. */
internal val MobilityTestView.holdStep: Any
    get() = holdStartedMillis to (heldSeconds != null)

/** What was held is set smaller than the clock was. */
private const val HELD_SHARE = 0.7f

/** The phone's two clocks: the one that says what time it is, which can be set, and the one that only runs on. */
internal class Clocks(
    val wall: () -> Long = System::currentTimeMillis,
    val steady: () -> Long = SystemClock::elapsedRealtime,
)

/**
 * A mobility hold's clock and its button, as iOS's `HoldControls`: Start, then the time counting up with Stop under it, then what was
 * held, with Again. The clock runs from the start Swift was given, so a page made again, or a minute in the background, finds it where
 * it is. It stops by itself when it has run as long as Swift says it can, and says so with a haptic, since nobody in a deep squat is
 * reading the screen.
 *
 * It's for one [test] wherever that is shown: its buttons are "[tag].start", ".stop" and ".again", and with [prominent] off Start and
 * Stop are plain, for a page whose filled button is another. With [stopsItself] off it only counts: a session's hold goes on while another
 * page is over its clock, so its ViewModel stops it and the root says so.
 */
@Composable
internal fun HoldControls(
    test: MobilityTestView,
    tag: String,
    onStart: () -> Unit,
    onStop: () -> Unit,
    clockSp: Int = HOLD_CLOCK_SP,
    prominent: Boolean = true,
    stopsItself: Boolean = true,
    clocks: Clocks = remember { Clocks() },
) {
    val held = test.heldSeconds
    val started = test.holdStartedMillis
    val end = test.holdEndsAtMillis
    // Set when the clock runs out, until the answer to its Stop says what was held.
    var ranOut by rememberSaveable { mutableStateOf(false) }
    var announcement by remember { mutableStateOf(Announcement("", 0)) }
    val haptics = LocalHapticFeedback.current
    val allThatCounts = held?.let { pluralStringResource(R.plurals.hold_all_that_counts, it, it) }
    LaunchedEffect(allThatCounts, ranOut) {
        if (ranOut && allThatCounts != null) {
            haptics.performHapticFeedback(HapticFeedbackType.Confirm)
            announcement = announcement.say(allThatCounts)
            ranOut = false
        }
    }
    Box {
        when {
            held != null -> {
                Held(held, clockSp * HELD_SHARE, tag, onAgain = onStart)
            }

            started != null && end != null -> {
                key(started) {
                    Running(
                        started,
                        end,
                        clockSp,
                        tag,
                        prominent,
                        stopsItself,
                        clocks,
                        onStop = onStop,
                        onEnd = {
                            ranOut = true
                            onStop()
                        },
                    )
                }
            }

            else -> {
                HoldButton(stringResource(R.string.hold_start), "$tag.start", prominent, onStart)
            }
        }
        Said(announcement, tag = "$tag.announcement")
    }
}

/**
 * The time counting up and Stop. If it [stopsItself], [onEnd] is told once the clock has run out, at once for one that did while nobody was
 * looking; after a Stop by hand it's only that Stop asked for again, in case the first was lost.
 *
 * It counts on the steady clock from where the phone's stood when it came up, so a phone whose time is set back meanwhile doesn't
 * leave them holding on. One that began later than now was set back before that, and is given its time from now.
 */
@Composable
private fun Running(
    started: Long,
    end: Long,
    clockSp: Int,
    tag: String,
    prominent: Boolean,
    stopsItself: Boolean,
    clocks: Clocks,
    onStop: () -> Unit,
    onEnd: () -> Unit,
) {
    val ahead = rememberSaveable { maxOf(clocks.wall(), started) - clocks.steady() }
    var stopped by rememberSaveable { mutableStateOf(false) }
    val now by tickingNow(alignedTo = started, until = end, clock = { clocks.steady() + ahead })
    val over = now >= end
    LaunchedEffect(over) {
        if (!over || !stopsItself) return@LaunchedEffect
        // Swift counts whole seconds by the phone's clock, which can be a moment behind this one: asked at once, it could count 59.
        delay(REST_GRACE_MILLIS)
        if (stopped) onStop() else onEnd()
    }
    val clock = LiveText.elapsed(secondsSince(started, now.coerceAtMost(end)))
    val spoken = stringResource(R.string.logger_timer_elapsed)
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        NumeralText(
            clock,
            base = clockSp.sp,
            weight = FontWeight.ExtraBold,
            modifier =
                Modifier
                    .align(Alignment.CenterHorizontally)
                    .testTag("$tag.clock")
                    .semantics { contentDescription = "$spoken $clock" },
        )
        HoldButton(stringResource(R.string.hold_stop), "$tag.stop", prominent, onClick = {
            stopped = true
            onStop()
        })
    }
}

/** "35 s held", and taking the hold again. */
@Composable
private fun Held(
    seconds: Int,
    figureSp: Float,
    tag: String,
    onAgain: () -> Unit,
) {
    Row(
        Modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        RunsText(
            listOf(
                LiveText.Run(seconds.toString(), figure = true),
                LiveText.Run(" " + stringResource(R.string.hold_held_unit), figure = false),
            ),
            figureSp = figureSp,
            modifier = Modifier.weight(1f).testTag("$tag.held"),
        )
        InkSecondaryButton(
            stringResource(R.string.hold_again),
            testTag = "$tag.again",
            onClick = onAgain,
            modifier = Modifier.width(IntrinsicSize.Max),
            description = stringResource(R.string.hold_again_spoken),
        )
    }
}

@Composable
private fun HoldButton(
    text: String,
    testTag: String,
    prominent: Boolean,
    onClick: () -> Unit,
) {
    if (prominent) {
        InkButton(text, enabled = true, testTag = testTag, onClick = onClick)
    } else {
        InkSecondaryButton(text, testTag = testTag, onClick = onClick)
    }
}
