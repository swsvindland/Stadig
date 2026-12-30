package dev.svindland.stadig.design

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

/**
 * One corner of a [ScoreFigure]: its [label], its [score] from 0 to 100, null while nothing measures it, and what it was some time ago
 * ([earlier]). The dot on it has the [color] of the app that measures it, or the text's where both do.
 */
data class FigureAxis(
    val label: String,
    val score: Int?,
    val earlier: Int? = null,
    val color: Color,
)

/** An edge of the figure, between two corners that are measured. It [jumps] where one between them isn't. */
internal data class FigureEdge(
    val from: Int,
    val to: Int,
    val jumps: Boolean = false,
)

/** A corner's place, [share] of the way out: the first is straight up and the rest go round clockwise from it. */
internal fun figurePoint(
    center: Offset,
    radius: Float,
    corner: Int,
    corners: Int,
    share: Float = 1f,
): Offset {
    val angle = -PI / 2 + 2 * PI * corner / corners
    return center + Offset((cos(angle) * radius * share).toFloat(), (sin(angle) * radius * share).toFloat())
}

/** How far out a score is. One that's off its scale is at the end of it. */
internal fun figureShare(score: Int): Float = score.coerceIn(0, 100) / 100f

/** The measured corners in turn: what the figure is filled through. One alone is no figure. */
internal fun figureCorners(scores: List<Int?>): List<Int> =
    scores.indices
        .filter { scores[it] != null }
        .takeIf { it.size > 1 }
        .orEmpty()

/** Each measured corner to the next one round, and from the last back to the first. */
internal fun figureEdges(scores: List<Int?>): List<FigureEdge> {
    val corners = figureCorners(scores)
    return corners.mapIndexed { index, from ->
        val to = corners[(index + 1) % corners.size]
        FigureEdge(from, to, jumps = (to - from + scores.size) % scores.size != 1)
    }
}

/** The ticks across a measured spoke, every ten between its ends, those on a ring longer: each one's share of the way out and half length. */
internal fun figureTicks(): List<Pair<Float, Dp>> =
    (10..90 step 10).map { it / 100f to if (it % 20 == 0) 2.6.dp else 1.6.dp }

/** How wide the figure is to its height, with room at its sides for the words of the corners there. */
private const val FIGURE_RATIO = 1.08f

/** What's left around it for a number and a name at each corner, and how far out from the corner their middle is. */
private val WORDS_ROOM = 46.dp
private val WORDS_REACH = 28.dp

/** What's left around one without them: half a dot, for a score at the end of its spoke. */
private val DOTS_ROOM = 4.dp

/** The most its own words grow: they stand in a fixed ring, and past this they run into it. */
private const val LARGEST_WORDS = 1.12f

internal fun figureWordsScale(fontScale: Float): Float = minOf(fontScale, LARGEST_WORDS)

/**
 * The six scores drawn as one figure (Stadig.swift's `ScoreShape`): a hexagon whose spokes are rulers, the first of [axes] at the top and
 * the rest clockwise from it. It grows where the work is done. A score nothing measures yet leaves its spoke dashed and the figure open
 * there, with a faint dashed edge over the gap. What the scores were some time ago is a dashed outline behind.
 *
 * Each corner has its number over its name. They stop growing at [LARGEST_WORDS], so what's in it has to be said beside it too, where text
 * grows. A screen reader hears one thing, all of the scores.
 *
 * Small, in a row that opens the large one, it's without its [words]: the row says the scores.
 */
@Composable
fun ScoreFigure(
    axes: List<FigureAxis>,
    modifier: Modifier = Modifier,
    words: Boolean = true,
) {
    val name = stringResource(R.string.figure_name)
    val said =
        axes
            .map { axis ->
                axis.score?.let { stringResource(R.string.figure_score, axis.label, it) }
                    ?: stringResource(R.string.figure_not_measured, axis.label)
            }.joinToString()
    val density = LocalDensity.current
    CompositionLocalProvider(LocalDensity provides Density(density.density, figureWordsScale(density.fontScale))) {
        val labels = if (words) axes.map { figureWords(it) } else emptyList()
        val colors =
            FigureColors(
                accent = LocalAccent.current.resolve(),
                hairline = Ink.hairline.resolve(),
                tick = Ink.text3.resolve(),
                earlier = Ink.text2.resolve(),
                ground = Ink.ground.resolve(),
            )
        Canvas(
            modifier.aspectRatio(FIGURE_RATIO).clearAndSetSemantics {
                contentDescription = name
                stateDescription = said
            },
        ) {
            val radius = maxOf(10.dp.toPx(), size.minDimension / 2 - (if (words) WORDS_ROOM else DOTS_ROOM).toPx())
            grid(axes, radius, colors)
            figure(axes, radius, colors)
            labels.forEachIndexed { corner, label ->
                label(label, figurePoint(center, radius + WORDS_REACH.toPx(), corner, axes.size))
            }
        }
    }
}

private class FigureColors(
    val accent: Color,
    val hairline: Color,
    val tick: Color,
    val earlier: Color,
    val ground: Color,
)

/** A corner's number and its name, as they're drawn. */
@Composable
private fun figureWords(axis: FigureAxis): Pair<TextLayoutResult, TextLayoutResult> {
    val measurer = rememberTextMeasurer()
    val number =
        numeralStyle(17.sp, FontWeight.ExtraBold)
            .copy(color = (if (axis.score == null) Ink.text3 else Ink.text).resolve())
    val name = eyebrowStyle().copy(color = Ink.text3.resolve())
    val density = LocalDensity.current
    return remember(measurer, axis, number, name, density) {
        measurer.measure(axis.score?.toString() ?: "–", number) to measurer.measure(axis.label.uppercase(), name)
    }
}

/** Rings every twenty, a spoke to each corner, and the ticks that make a ruler of a measured one. */
private fun DrawScope.grid(
    axes: List<FigureAxis>,
    radius: Float,
    colors: FigureColors,
) {
    val line = Stroke(1.dp.toPx())
    for (ring in 1..5) {
        val corners = axes.indices.map { figurePoint(center, radius, it, axes.size, ring / 5f) }
        drawPath(ringThrough(corners), colors.hairline, style = line)
    }
    val dashes = dashes(2.dp, 3.dp)
    axes.forEachIndexed { corner, axis ->
        val end = figurePoint(center, radius, corner, axes.size)
        drawLine(colors.hairline, center, end, 1.dp.toPx(), pathEffect = dashes.takeIf { axis.score == null })
        if (axis.score == null) return@forEachIndexed
        val along = (end - center) / radius
        val across = Offset(-along.y, along.x)
        for ((share, half) in figureTicks()) {
            val at = figurePoint(center, radius, corner, axes.size, share)
            drawLine(colors.tick, at - across * half.toPx(), at + across * half.toPx(), 0.8.dp.toPx())
        }
    }
}

/** The outline there was, the one there is, and a dot on each score. */
private fun DrawScope.figure(
    axes: List<FigureAxis>,
    radius: Float,
    colors: FigureColors,
) {
    fun place(
        corner: Int,
        score: Int,
    ) = figurePoint(center, radius, corner, axes.size, figureShare(score))

    fun through(scores: List<Int?>) =
        figureCorners(scores).mapNotNull { corner -> scores[corner]?.let { place(corner, it) } }
    val earlier = through(axes.map { it.earlier })
    if (earlier.isNotEmpty()) {
        drawPath(ringThrough(earlier), colors.earlier, style = Stroke(1.dp.toPx(), pathEffect = dashes(3.dp, 3.dp)))
    }
    val scores = axes.map { it.score }
    drawPath(ringThrough(through(scores)), colors.accent.copy(alpha = 0.16f))
    val solid = Path()
    val open = Path()
    for (edge in figureEdges(scores)) {
        val from = place(edge.from, scores[edge.from] ?: continue)
        val to = place(edge.to, scores[edge.to] ?: continue)
        with(if (edge.jumps) open else solid) {
            moveTo(from.x, from.y)
            lineTo(to.x, to.y)
        }
    }
    drawPath(solid, colors.accent, style = Stroke(2.2.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
    drawPath(
        open,
        colors.accent.copy(alpha = 0.6f),
        style = Stroke(1.2.dp.toPx(), cap = StrokeCap.Round, pathEffect = dashes(2.dp, 4.dp)),
    )
    axes.forEachIndexed { corner, axis ->
        val at = place(corner, axis.score ?: return@forEachIndexed)
        drawCircle(axis.color, 4.dp.toPx(), at)
        drawCircle(colors.ground, 4.dp.toPx(), at, style = Stroke(1.6.dp.toPx()))
    }
}

/** The two of them around [middle], and inside the canvas whatever the name's length. */
private fun DrawScope.label(
    words: Pair<TextLayoutResult, TextLayoutResult>,
    middle: Offset,
) {
    val (number, name) = words
    val gap = 1.dp.toPx()
    var top = middle.y - (number.size.height + gap + name.size.height) / 2
    for (text in listOf(number, name)) {
        val left = (middle.x - text.size.width / 2f).coerceIn(0f, maxOf(0f, size.width - text.size.width))
        drawText(text, topLeft = Offset(left, top))
        top += text.size.height + gap
    }
}

private fun ringThrough(points: List<Offset>) =
    Path().apply {
        points.forEachIndexed { index, at -> if (index == 0) moveTo(at.x, at.y) else lineTo(at.x, at.y) }
        if (points.isNotEmpty()) close()
    }

private fun DrawScope.dashes(
    on: Dp,
    off: Dp,
) = PathEffect.dashPathEffect(floatArrayOf(on.toPx(), off.toPx()))

/** Under a figure with an outline behind it: which of the two is now, and which as [month] began. */
@Composable
fun FigureLegend(
    month: String,
    modifier: Modifier = Modifier,
) {
    val said = stringResource(R.string.figure_legend, month)
    val accent = LocalAccent.current.resolve()
    val grey = Ink.text2.resolve()
    val style = TextStyle(fontSize = 12.sp, lineHeight = 16.sp, color = grey)
    Row(
        modifier.fillMaxWidth().clearAndSetSemantics { contentDescription = said },
        horizontalArrangement = Arrangement.spacedBy(16.dp, Alignment.CenterHorizontally),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        val together = Arrangement.spacedBy(6.dp)
        Row(horizontalArrangement = together, verticalAlignment = Alignment.CenterVertically) {
            Canvas(Modifier.size(KEY_WIDTH, KEY_HEIGHT)) {
                drawLine(accent, Offset(0f, center.y), Offset(size.width, center.y), 2.2.dp.toPx(), StrokeCap.Round)
            }
            BasicText(stringResource(R.string.figure_now), style = style)
        }
        Row(horizontalArrangement = together, verticalAlignment = Alignment.CenterVertically) {
            DashedKey(grey)
            BasicText(month, style = style)
        }
    }
}

/** A short dashed line beside its words, for what's drawn dashed in a figure. */
@Composable
fun DashedKey(color: Color) =
    Canvas(Modifier.size(KEY_WIDTH, KEY_HEIGHT)) {
        val dashes = dashes(3.dp, 3.dp)
        drawLine(color, Offset(0f, center.y), Offset(size.width, center.y), 1.5.dp.toPx(), pathEffect = dashes)
    }

private val KEY_WIDTH = 16.dp
private val KEY_HEIGHT = 3.dp
