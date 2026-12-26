package dev.svindland.stadig.lift.session

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.text.BasicText
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.runtime.Composable
import androidx.compose.runtime.State
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.ProgressBarRangeInfo
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.progressBarRangeInfo
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.MenuItem
import dev.svindland.stadig.design.RoundButton
import dev.svindland.stadig.design.STACKED_FONT_SCALE
import dev.svindland.stadig.design.ThinRuler
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.rulerFraction
import dev.svindland.stadig.design.rulerPercentValue
import dev.svindland.stadig.design.tellsOfEnter
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.shared.FocusView
import dev.svindland.stadig.lift.shared.ItemOptionsView
import dev.svindland.stadig.lift.shared.LiveText
import dev.svindland.stadig.lift.shared.LiveView
import dev.svindland.stadig.lift.shared.SessionActions
import dev.svindland.stadig.lift.shared.SessionRequest
import kotlinx.coroutines.delay
import dev.svindland.stadig.design.R as DesignR
import dev.svindland.stadig.lift.shared.R as SharedR

private const val MILLIS_A_SECOND = 1000L

/**
 * Minimize, the session's name with its clock and place, and its menu, over a slim ruler for each exercise. [onSwap] opens the
 * swap for an exercise's item, [onFinishNow] the feedback sheet, [onDiscard] Discard's question and [onExercise] the page of an
 * exercise.
 */
@Composable
fun SessionTopBar(
    live: LiveView,
    onMinimize: () -> Unit,
    send: (SessionRequest) -> Unit,
    onSwap: (String) -> Unit,
    onFinishNow: () -> Unit,
    onDiscard: () -> Unit,
    onExercise: (String) -> Unit,
    modifier: Modifier = Modifier,
) {
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            RoundButton(
                icon = DesignR.drawable.ic_chevron_down,
                description = stringResource(R.string.session_minimize),
                tag = "session.minimize",
                onClick = onMinimize,
            )
            Column(
                Modifier.weight(1f).padding(horizontal = 8.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(2.dp),
            ) {
                BasicText(
                    live.title,
                    modifier = Modifier.fillMaxWidth().testTag("session.title").semantics { heading() },
                    style =
                        TextStyle(
                            fontSize = 17.sp,
                            fontWeight = FontWeight.SemiBold,
                            color = Ink.text.resolve(),
                            textAlign = TextAlign.Center,
                        ),
                )
                ClockLine(live)
            }
            ItemsMenuButton(live.options, live.focus, send, onSwap, onFinishNow, onDiscard, onExercise)
        }
        SessionStrip(live)
    }
}

/** "12:34 · exercise 2 of 7": the clock beside the place, or one over the other where the text is large. */
@Composable
private fun ClockLine(live: LiveView) {
    val seconds by elapsedSeconds(live.startedMillis)
    val clock = LiveText.elapsed(seconds)
    val place = live.exercise?.let { stringResource(R.string.session_exercise_of, it, live.exercises) }
    val style =
        TextStyle(
            fontSize = 12.sp,
            fontFeatureSettings = "tnum",
            color = Ink.text2.resolve(),
            textAlign = TextAlign.Center,
        )
    if (LocalDensity.current.fontScale >= STACKED_FONT_SCALE) {
        Column(horizontalAlignment = Alignment.CenterHorizontally) {
            BasicText(clock, modifier = Modifier.testTag("session.clock"), style = style)
            if (place != null) BasicText(place, modifier = Modifier.testTag("session.place"), style = style)
        }
    } else {
        Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
            BasicText(clock, modifier = Modifier.testTag("session.clock"), style = style)
            if (place != null) {
                BasicText("·", style = style)
                BasicText(place, modifier = Modifier.testTag("session.place"), style = style)
            }
        }
    }
}

/**
 * Whole seconds since [startedMillis], moving on at each second's turn. Only the line that reads it is recomposed, so the
 * page behind it is left alone. A clock that is behind the start (a changed system clock) reads 0.
 */
@Composable
private fun elapsedSeconds(startedMillis: Long): State<Long> =
    produceState(initialValue = secondsSince(startedMillis, System.currentTimeMillis()), startedMillis) {
        while (true) {
            val now = System.currentTimeMillis()
            value = secondsSince(startedMillis, now)
            delay(MILLIS_A_SECOND - Math.floorMod(now - startedMillis, MILLIS_A_SECOND))
        }
    }

/**
 * One slim ruler for each exercise, filled as its sets are done, where you are in the session; past the count Swift
 * allows, one ruler for the whole session. A screen reader hears one progress bar.
 */
@Composable
private fun SessionStrip(live: LiveView) {
    val label = stringResource(R.string.session_progress)
    val fraction = rulerFraction(live.progress.toFloat())
    val percent = rulerPercentValue(fraction)
    val spoken = pluralStringResource(R.plurals.session_percent, percent, percent)
    val accent = LocalAccent.current.resolve()
    Row(
        Modifier
            .fillMaxWidth()
            .testTag("session.strip")
            .clearAndSetSemantics {
                contentDescription = label
                stateDescription = spoken
                progressBarRangeInfo = ProgressBarRangeInfo(fraction, 0f..1f)
            },
        horizontalArrangement = Arrangement.spacedBy(5.dp),
    ) {
        val strip = live.strip
        if (strip == null) {
            ThinRuler(fraction, accent)
        } else {
            for (ruler in strip) {
                Box(Modifier.weight(1f)) {
                    ThinRuler(rulerFraction(ruler.done.toFloat()), if (ruler.skipped) Ink.text3.resolve() else accent)
                }
            }
        }
    }
}

/**
 * The session's menu, as iOS's: about the exercise that shows, its items by what Swift's [options] offer (swap it, add a set, do a
 * superset separately or as straight sets, skip it), then Finish now and Discard session. Those two are all it has once every set
 * is done: the last exercise still shows, and [options] is null.
 */
@Composable
private fun ItemsMenuButton(
    options: ItemOptionsView?,
    focus: FocusView?,
    send: (SessionRequest) -> Unit,
    onSwap: (String) -> Unit,
    onFinishNow: () -> Unit,
    onDiscard: () -> Unit,
    onExercise: (String) -> Unit,
) {
    var open by remember { mutableStateOf(false) }
    Box {
        RoundButton(
            icon = DesignR.drawable.ic_more,
            description = stringResource(R.string.session_options),
            tag = "session.options",
            onClick = { open = true },
        )
        DropdownMenu(expanded = open, onDismissRequest = { open = false }, Modifier.tellsOfEnter()) {
            if (options != null && focus != null) {
                AboutItem {
                    open = false
                    onExercise(focus.exerciseID)
                }
                ItemMenuItems(
                    options,
                    focus.itemID,
                    focus.exerciseID,
                    skipWords = R.string.session_skip_exercise,
                    send = send,
                    onSwap = onSwap,
                ) {
                    open = false
                }
                HorizontalDivider(color = Ink.hairline.resolve())
            }
            MenuItem(R.string.session_finish_now, "session.finishNow") {
                open = false
                onFinishNow()
            }
            MenuItem(R.string.session_discard, "session.discard", destructive = true) {
                open = false
                onDiscard()
            }
        }
    }
}

/** About this exercise, which opens its page: the first item of the page's menu, and the last of a row's. */
@Composable
internal fun AboutItem(onClick: () -> Unit) =
    MenuItem(R.string.session_about, "session.aboutExercise", onClick = onClick)

/**
 * The items an exercise's menu offers by [options]: Do this now (a row's: the page has its own button for the one it shows), Swap exercise
 * (which opens the swap for [itemId] through [onSwap]), Add a set, Weight steps (how far the machine of [exerciseID] moves,
 * which [LocalWeightSteps] asks), Do separately, Straight sets instead and Skip. Each other
 * sends its action for [itemId]; all of them close the menu with [dismiss].
 */
@Composable
internal fun ItemMenuItems(
    options: ItemOptionsView,
    itemId: String,
    exerciseID: String,
    skipWords: Int,
    send: (SessionRequest) -> Unit,
    onSwap: (String) -> Unit,
    dismiss: () -> Unit,
) {
    @Composable
    fun item(
        offered: Boolean,
        words: Int,
        tag: String,
        action: String,
    ) {
        if (!offered) return
        DropdownMenuItem(
            text = {
                BasicText(
                    stringResource(words),
                    style = TextStyle(fontSize = 16.sp, color = Ink.text.resolve()),
                )
            },
            onClick = {
                dismiss()
                send(SessionRequest.of(action, itemID = itemId))
            },
            modifier = Modifier.testTag(tag),
        )
    }
    item(options.doNow, R.string.session_do_now, "session.itemDoNow", SessionActions.DO_NOW)
    if (options.swap) {
        MenuItem(R.string.session_swap, "session.swap") {
            dismiss()
            onSwap(itemId)
        }
    }
    item(options.addSet, R.string.session_add_set, "session.addSet", SessionActions.ADD_SET)
    if (options.weightSteps) {
        val ask = LocalWeightSteps.current
        MenuItem(SharedR.string.session_weight_steps, "session.weightSteps") {
            dismiss()
            ask(exerciseID)
        }
    }
    item(options.split, R.string.session_split, "session.splitSuperset", SessionActions.SPLIT)
    item(options.straighten, R.string.session_straighten, "session.straightSets", SessionActions.STRAIGHTEN)
    item(options.skip, skipWords, "session.skipExercise", SessionActions.SKIP_ITEM)
}
