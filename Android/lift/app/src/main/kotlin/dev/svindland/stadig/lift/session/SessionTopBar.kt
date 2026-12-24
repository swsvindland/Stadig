package dev.svindland.stadig.lift.session

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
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
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.ProgressBarRangeInfo
import androidx.compose.ui.semantics.Role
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
import dev.svindland.stadig.design.ThinRuler
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.rulerFraction
import dev.svindland.stadig.design.rulerPercentValue
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.shared.ItemOptionsView
import dev.svindland.stadig.lift.shared.LiveText
import dev.svindland.stadig.lift.shared.LiveView
import dev.svindland.stadig.lift.shared.SessionActions
import dev.svindland.stadig.lift.shared.SessionRequest
import kotlinx.coroutines.delay
import dev.svindland.stadig.design.R as DesignR

/** From this font scale the clock and "exercise N of M" go one over the other, as iOS stacks them at accessibility sizes. */
private const val STACKED_FONT_SCALE = 1.5f

private const val MILLIS_A_SECOND = 1000L

/** The round button the bar's two ends are: a fingertip across. */
private val ICON_BUTTON = 48.dp

/**
 * Minimize, the session's name with its clock and place, and its menu, over a slim ruler for each exercise. [onSwap] opens the
 * swap for an exercise's item, [onFinishNow] the feedback sheet and [onDiscard] Discard's question.
 */
@Composable
fun SessionTopBar(
    live: LiveView,
    onMinimize: () -> Unit,
    send: (SessionRequest) -> Unit,
    onSwap: (String) -> Unit,
    onFinishNow: () -> Unit,
    onDiscard: () -> Unit,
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
            ItemsMenuButton(live.options, live.focus?.itemID, send, onSwap, onFinishNow, onDiscard)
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

/** A round button with a mark in it, [ICON_BUTTON] across, the grey the page's other circles are. */
@Composable
internal fun RoundButton(
    icon: Int,
    description: String,
    tag: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    Box(
        modifier
            .size(ICON_BUTTON)
            .clip(CircleShape)
            .background(Ink.surface.resolve())
            .testTag(tag)
            .clickable(role = Role.Button, onClick = onClick)
            .semantics { contentDescription = description },
        contentAlignment = Alignment.Center,
    ) {
        Image(
            painterResource(icon),
            contentDescription = null,
            colorFilter = ColorFilter.tint(Ink.text.resolve()),
            modifier = Modifier.size(24.dp),
        )
    }
}

/**
 * The session's menu, as iOS's: the items of the exercise that shows, by what Swift's [options] offer (swap it, add a set, do a
 * superset separately or as straight sets, skip it), then Finish now and Discard session, which are there whatever the exercise
 * is: the menu has them even once every set is done, when [options] and [itemId] are null.
 */
@Composable
private fun ItemsMenuButton(
    options: ItemOptionsView?,
    itemId: String?,
    send: (SessionRequest) -> Unit,
    onSwap: (String) -> Unit,
    onFinishNow: () -> Unit,
    onDiscard: () -> Unit,
) {
    var open by remember { mutableStateOf(false) }
    Box {
        RoundButton(
            icon = DesignR.drawable.ic_more,
            description = stringResource(R.string.session_options),
            tag = "session.options",
            onClick = { open = true },
        )
        DropdownMenu(expanded = open, onDismissRequest = { open = false }) {
            if (options != null && itemId != null && options.offersAnything()) {
                ItemMenuItems(
                    options,
                    itemId,
                    skipWords = R.string.session_skip_exercise,
                    send = send,
                    onSwap = onSwap,
                ) {
                    open =
                        false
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

/** Whether the exercise's own items show anything: weight steps and About are not on this page (or at all, on Android). */
internal fun ItemOptionsView.offersAnything(): Boolean = doNow || swap || addSet || split || straighten || skip

@Composable
internal fun MenuItem(
    words: Int,
    tag: String,
    destructive: Boolean = false,
    onClick: () -> Unit,
) {
    DropdownMenuItem(
        text = {
            BasicText(
                stringResource(words),
                style = TextStyle(fontSize = 16.sp, color = (if (destructive) Ink.bad else Ink.text).resolve()),
            )
        },
        onClick = onClick,
        modifier = Modifier.testTag(tag),
    )
}

/**
 * The items an exercise's menu offers by [options]: Do this now (a row's: the page has its own button for the one it shows), Swap exercise
 * (which opens the swap for [itemId] through [onSwap]), Add a set, Do separately, Straight sets instead and Skip. Each other
 * sends its action for [itemId]; all of them close the menu with [dismiss].
 */
@Composable
internal fun ItemMenuItems(
    options: ItemOptionsView,
    itemId: String,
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
    item(options.split, R.string.session_split, "session.splitSuperset", SessionActions.SPLIT)
    item(options.straighten, R.string.session_straighten, "session.straightSets", SessionActions.STRAIGHTEN)
    item(options.skip, skipWords, "session.skipExercise", SessionActions.SKIP_ITEM)
}
