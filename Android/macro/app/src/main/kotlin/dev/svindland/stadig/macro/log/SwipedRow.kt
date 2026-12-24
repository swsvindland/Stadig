package dev.svindland.stadig.macro.log

import androidx.annotation.DrawableRes
import androidx.compose.animation.core.animate
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.BasicText
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.InkColor
import dev.svindland.stadig.design.resolve
import kotlin.math.abs
import kotlin.math.roundToInt
import kotlin.math.sign

/** How much of its width a row is swiped before letting go does something: more than a thumb drifts as the page is scrolled. */
internal const val SWIPED = 0.4f

/** How long a row takes to go aside, or back to its place. */
private const val SLIDE_MILLIS = 300

/** What a swipe one way does, and how that looks under the row as it goes aside: [words] and [icon] in the theme's `onPrimary`, on [color]. */
internal class SwipeAction(
    val words: String,
    @param:DrawableRes val icon: Int,
    val color: InkColor,
    val testTag: String,
    val onSwiped: () -> Unit,
)

/**
 * A row that's swiped aside to do something: [towardsStart], [towardsEnd], or either. A way with no action doesn't move. The row's
 * own [content] brings the ground it stands on, and says the actions to a reader, who has no swipe.
 *
 * One swipe does its action once, as the finger lets go, and nothing that comes later does it again. How far the finger is then from
 * where it began decides, at [SWIPED] of the width, and never how fast it went: a flick is what a thumb does as it scrolls. Then the
 * row slides back, where the next swipe can catch it and counts from nothing, or on out of the way for as long as it's [away], where
 * none can. A row that's first drawn when it's away already is out of the way from the start; one that's away without a swipe stays
 * where it is.
 *
 * An action that takes the row away says so in [away] from within [SwipeAction.onSwiped]: said later, the row is on its way back by
 * then, and there to be swiped again.
 */
@Composable
internal fun SwipedRow(
    towardsStart: SwipeAction?,
    towardsEnd: SwipeAction?,
    away: Boolean,
    modifier: Modifier = Modifier,
    content: @Composable BoxScope.() -> Unit,
) {
    // How far aside it is, in widths: below nothing towards the start. Not saved: what was undone would find itself swiped away.
    var aside by remember {
        val out = if (towardsStart != null) -1f else 1f
        mutableFloatStateOf(if (away) out else 0f)
    }
    // How far the finger is from where it began, in widths, whichever ways the row can go. Null when there's none on it.
    var travel by remember { mutableStateOf<Float?>(null) }
    // A flick can be all over between two frames, which then see nothing of [travel].
    var lettings by remember { mutableIntStateOf(0) }
    val side by remember { derivedStateOf { sign(aside) } }
    val rest = if (away) side else 0f

    val start by rememberUpdatedState(towardsStart)
    val end by rememberUpdatedState(towardsEnd)
    val gone by rememberUpdatedState(away)
    val direction by rememberUpdatedState(LocalLayoutDirection.current)
    LaunchedEffect(lettings, rest) {
        val slide = lettings
        if (travel == null && aside != rest) {
            animate(aside, rest, animationSpec = tween(SLIDE_MILLIS)) { value, _ ->
                // Caught, it's the finger's, also in the frame that hears of it only after this.
                if (travel == null && lettings == slide) aside = value
            }
        }
    }
    // What's in it can be narrower than its room, and what's aside is out of it: beside it the page has things of its own.
    Box(
        modifier
            .clipToBounds()
            // On all of its room and not on the row, which leaves part of that: a swipe made again begins where the first did.
            .pointerInput(Unit) {
                detectHorizontalDragGestures(
                    onDragStart = { if (!gone) travel = 0f },
                    onDragEnd = {
                        val went = travel ?: 0f
                        travel = null
                        lettings += 1
                        if (abs(went) >= SWIPED) (if (went < 0) start else end)?.onSwiped()
                    },
                    // Taken by something else, or by the system: nobody let go.
                    onDragCancel = {
                        travel = null
                        lettings += 1
                    },
                ) { _, moved ->
                    travel?.let {
                        val now = it + (if (direction == LayoutDirection.Ltr) moved else -moved) / size.width
                        travel = now
                        aside = now.coerceIn(if (start == null) 0f else -1f, if (end == null) 0f else 1f)
                    }
                }
            },
        propagateMinConstraints = true,
    ) {
        val under = if (side < 0) towardsStart else towardsEnd
        if (side != 0f && under != null) UnderTheRow(under, atTheEnd = side < 0, Modifier.matchParentSize())
        Box(
            Modifier
                .layout { measurable, constraints ->
                    val row = measurable.measure(constraints)
                    layout(row.width, row.height) { row.placeRelativeWithLayer((aside * row.width).roundToInt(), 0) }
                },
            propagateMinConstraints = true,
            content = content,
        )
    }
}

/** What a swipe does, seen where the row was. */
@Composable
private fun UnderTheRow(
    action: SwipeAction,
    atTheEnd: Boolean,
    modifier: Modifier = Modifier,
) {
    val on = MaterialTheme.colorScheme.onPrimary
    Row(
        modifier
            .background(action.color.resolve())
            .testTag(action.testTag)
            .clearAndSetSemantics {}
            .padding(horizontal = 16.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp, if (atTheEnd) Alignment.End else Alignment.Start),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Image(
            painterResource(action.icon),
            contentDescription = null,
            colorFilter = ColorFilter.tint(on),
            modifier = Modifier.size(20.dp),
        )
        BasicText(
            action.words,
            style = TextStyle(fontSize = 15.sp, fontWeight = FontWeight.SemiBold, color = on),
        )
    }
}
