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
import androidx.compose.ui.unit.dp
import kotlin.math.roundToInt

private val RULER_HEIGHT = 14.dp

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
 * bar (Stadig.swift's `Ruler`). [fraction] is 0 to 1; [divisions] of 0 or 1 draws no ticks.
 */
@Composable
fun Ruler(
    fraction: Float,
    color: Color,
    modifier: Modifier = Modifier,
    divisions: Int = 10,
) {
    val shown = animateFloatAsState(rulerFraction(fraction), tween(400), label = "ruler").value
    val track = Ink.track.resolve()
    val tick = Ink.tick.resolve()
    val whole = rulerPercentValue(fraction)
    val percent = pluralStringResource(R.plurals.ruler_percent, whole, whole)
    Canvas(
        modifier =
            modifier
                .fillMaxWidth()
                .height(RULER_HEIGHT)
                .semantics { stateDescription = percent },
    ) {
        val height = size.height
        val radius = CornerRadius(minOf(7.dp.toPx(), height * 0.3f))
        drawRoundRect(track, size = size, cornerRadius = radius)
        if (shown > 0f) {
            val fill = maxOf(height * 0.5f, size.width * shown)
            drawRoundRect(color, size = Size(fill, height), cornerRadius = radius)
        }
        if (divisions > 1 && height >= 8.dp.toPx()) {
            val stroke = 1.5f.dp.toPx()
            for (x in rulerTickPositions(size.width, divisions)) {
                drawRect(tick, topLeft = Offset(x - stroke / 2, 0f), size = Size(stroke, height))
            }
        }
    }
}
