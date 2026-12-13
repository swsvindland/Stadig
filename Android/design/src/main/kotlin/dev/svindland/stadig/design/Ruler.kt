package dev.svindland.stadig.design

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import kotlin.math.roundToInt

private val RULER_HEIGHT = 14.dp
internal val THIN_RULER_HEIGHT = 6.dp
private val MARKER_WIDTH = 2.dp
private val MARKER_OVERHANG = 6.dp
private val MIN_TICK_HEIGHT = 8.dp

/** Whether a ruler this tall with this many divisions is ticked; thin ones (under 8.dp) never are, as on iOS. */
fun rulerDrawsTicks(
    divisions: Int,
    height: Dp,
): Boolean = divisions > 1 && height >= MIN_TICK_HEIGHT

/** The marker's left edge on a ruler `width` wide: centred on its (clamped) fraction. A NaN reads as 0, as Swift's min and max do. */
fun rulerMarkerLeft(
    width: Float,
    marker: Float,
    markerWidth: Float,
): Float = width * rulerFraction(marker) - markerWidth / 2

/** 0 to 1; anything else is clamped, and a value that isn't a number is 0, as on iOS. */
fun rulerFraction(value: Float): Float = if (value.isFinite()) value.coerceIn(0f, 1f) else 0f

/** The ruler's value in whole percent, for the screen reader. */
fun rulerPercentValue(fraction: Float): Int = (rulerFraction(fraction) * 100).roundToInt()

/**
 * Where the ticks go on a ruler `width` wide: one at each division but the ends, each on a whole pixel,
 * as iOS draws them (`index / divisions` of the width, rounded).
 */
fun rulerTickPositions(
    width: Float,
    divisions: Int,
): List<Float> = (1 until divisions).map { (width * it / divisions).roundToInt().toFloat() }

/**
 * The one gauge: a fill on a track, ticked every tenth so it reads as an instrument, not a progress
 * bar (Stadig.swift's `Ruler`). [fraction] is 0 to 1; [divisions] of 0 or 1 draws no ticks. [marker], 0 to 1,
 * draws a target line that stands a little proud of the track.
 */
@Composable
fun Ruler(
    fraction: Float,
    color: Color,
    modifier: Modifier = Modifier,
    height: Dp = RULER_HEIGHT,
    divisions: Int = 10,
    marker: Float? = null,
) {
    val shown = animateFloatAsState(rulerFraction(fraction), tween(400), label = "ruler").value
    val track = Ink.track.resolve()
    val tick = Ink.tick.resolve()
    val markerColor = Ink.text.resolve()
    val whole = rulerPercentValue(fraction)
    val percent = pluralStringResource(R.plurals.ruler_percent, whole, whole)
    Canvas(
        modifier =
            modifier
                .fillMaxWidth()
                .height(height)
                .semantics { stateDescription = percent },
    ) {
        val trackHeight = size.height
        val radius = CornerRadius(minOf(7.dp.toPx(), trackHeight * 0.3f))
        drawRoundRect(track, size = size, cornerRadius = radius)
        if (shown > 0f) {
            val fill = maxOf(trackHeight * 0.5f, size.width * shown)
            drawRoundRect(color, size = Size(fill, trackHeight), cornerRadius = radius)
        }
        if (rulerDrawsTicks(divisions, height)) {
            val stroke = 1.5f.dp.toPx()
            for (x in rulerTickPositions(size.width, divisions)) {
                drawRect(tick, topLeft = Offset(x - stroke / 2, 0f), size = Size(stroke, trackHeight))
            }
        }
        if (marker != null) {
            val markerWidth = MARKER_WIDTH.toPx()
            val overhang = MARKER_OVERHANG.toPx()
            drawRect(
                markerColor,
                topLeft = Offset(rulerMarkerLeft(size.width, marker, markerWidth), -overhang / 2),
                size = Size(markerWidth, trackHeight + overhang),
            )
        }
    }
}

/** iOS's `Ruler.thin`: a slim ruler for a secondary number, 6.dp and no ticks. */
@Composable
fun ThinRuler(
    fraction: Float,
    color: Color,
    modifier: Modifier = Modifier,
) = Ruler(fraction, color, modifier, height = THIN_RULER_HEIGHT, divisions = 0)
