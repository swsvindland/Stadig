package dev.svindland.stadig.macro.amount

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.ProgressBarRangeInfo
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.progressBarRangeInfo
import androidx.compose.ui.semantics.setProgress
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.Ruler
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.rulerFraction
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.shared.MacroAmountRuler
import kotlin.math.roundToInt

private val THUMB_WIDTH = 8.dp

/** The ground's own colour round the thumb, which sets it off from the ruler. */
private val THUMB_EDGE = 3.dp

/** A fingertip tall, as the thumb is. */
private val HEIGHT = 48.dp

/**
 * The amount as a ruler to drag, from nothing to [MacroAmountRuler.most], with a thumb at the amount. Across sets it, and up and down is the
 * page's, to scroll. [onSet] gets the place, and Swift the step nearest it. [spoken] is the amount in words, for a screen reader, which
 * moves it a step at a time.
 */
@Composable
internal fun AmountRuler(
    ruler: MacroAmountRuler,
    spoken: String,
    onSet: (Double) -> Unit,
    modifier: Modifier = Modifier,
) {
    val name = stringResource(R.string.amount_name)
    val fraction = rulerFraction((ruler.value / ruler.most).toFloat())
    val shown by animateFloatAsState(fraction, tween(THUMB_MILLIS), label = "amount")
    val set by rememberUpdatedState(onSet)
    val most by rememberUpdatedState(ruler.most)
    val thumb = Ink.text.resolve()
    val edge = Ink.ground.resolve()
    Box(
        modifier
            .fillMaxWidth()
            .height(HEIGHT)
            .testTag("amount.ruler")
            .pointerInput(Unit) { detectTapGestures { set(rulerFraction(it.x / size.width) * most) } }
            .pointerInput(Unit) {
                detectHorizontalDragGestures { change, _ ->
                    change.consume()
                    set(rulerFraction(change.position.x / size.width) * most)
                }
            }.clearAndSetSemantics {
                contentDescription = name
                stateDescription = spoken
                // One press of a screen reader's is one of these places on from the amount itself, where the thumb stands at the end too: as
                // on iOS there's always a step more.
                val end = maxOf(ruler.most, ruler.value + ruler.step)
                val places = (end / ruler.step).roundToInt()
                progressBarRangeInfo =
                    ProgressBarRangeInfo(ruler.value.toFloat(), 0f..end.toFloat(), maxOf(0, places - 1))
                setProgress { place -> true.also { set(place.toDouble().coerceIn(0.0, end)) } }
            },
        contentAlignment = Alignment.CenterStart,
    ) {
        Ruler(fraction, LocalAccent.current.resolve(), height = 28.dp)
        Canvas(Modifier.fillMaxSize()) {
            val width = THUMB_WIDTH.toPx()
            val left = (size.width * shown - width / 2).coerceIn(0f, size.width - width)
            val round = CornerRadius(4.dp.toPx())
            val out = THUMB_EDGE.toPx()
            drawRoundRect(edge, Offset(left - out, 0f), Size(width + 2 * out, size.height), round)
            drawRoundRect(thumb, Offset(left, out), Size(width, size.height - 2 * out), round)
        }
    }
}

/** As long as the ruler's own fill takes, which it's at the end of. */
private const val THUMB_MILLIS = 400
