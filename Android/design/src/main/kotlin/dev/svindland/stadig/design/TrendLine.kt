package dev.svindland.stadig.design

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.absolutePadding
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import kotlin.math.abs
import kotlin.math.sign

/** A point of a [TrendLine], both from 0 to 1: [x] along it from its first day, and [y] up from its foot. */
data class TrendPoint(
    val x: Float,
    val y: Float,
)

/** A hairline across a [TrendLine], [y] of the way up, with the number it stands for at its end, or none. */
data class TrendMark(
    val y: Float,
    val label: String = "",
)

/** The foot, the middle and the top, for a line whose numbers are said beside it. */
val PlainMarks = listOf(TrendMark(0f), TrendMark(0.5f), TrendMark(1f))

/** Where a point is on a plot of [size]. */
internal fun trendPlace(
    point: TrendPoint,
    size: Size,
): Offset = Offset(point.x * size.width, (1 - point.y) * size.height)

/** The top of a mark's number, [text] high and centred on its hairline. Near the plot's foot or top it moves just enough to be whole. */
internal fun trendMarkTop(
    y: Float,
    height: Float,
    text: Float,
): Float = ((1 - y) * height - text / 2).coerceIn(0f, maxOf(0f, height - text))

/** The line through [places], straight between them or bent as [trendSlopes] has it. */
private fun trendPath(
    places: List<Offset>,
    smooth: Boolean,
): Path {
    val line = Path()
    line.moveTo(places[0].x, places[0].y)
    if (!smooth) {
        for (at in places.drop(1)) line.lineTo(at.x, at.y)
        return line
    }
    val slopes = trendSlopes(places)
    for (index in 1..places.lastIndex) {
        val (from, to) = places[index - 1] to places[index]
        val third = (to.x - from.x) / 3
        line.cubicTo(
            from.x + third,
            from.y + third * slopes[index - 1],
            to.x - third,
            to.y - third * slopes[index],
            to.x,
            to.y,
        )
    }
    return line
}

/**
 * How steep a smooth line is at each of its [places], which go from left to right. It's level where the points turn, and elsewhere no
 * more than twice as steep as the flatter of the two pieces it joins, so between two points it's never above or below them both: a bump
 * there would be a weight nobody had.
 */
internal fun trendSlopes(places: List<Offset>): List<Float> {
    val pieces = places.zipWithNext { from, to -> if (to.x > from.x) (to.y - from.y) / (to.x - from.x) else 0f }
    if (pieces.size < 2) return places.map { pieces.firstOrNull() ?: 0f }
    val inner =
        (1..pieces.lastIndex).map { index ->
            val (before, after) = pieces[index - 1] to pieces[index]
            if (before * after <= 0f) return@map 0f
            val left = places[index].x - places[index - 1].x
            val right = places[index + 1].x - places[index].x
            val between = abs(before * right + after * left) / (left + right)
            sign(before) * minOf(2 * abs(before), 2 * abs(after), between)
        }
    // An end is as steep as leaves the piece's own slope for the whole of it.
    val first = (3 * pieces.first() - inner.first()) / 2
    val last = (3 * pieces.last() - inner.last()) / 2
    return listOf(first) + inner + last
}

private val LINE = 2.5.dp

/** A reading's dot across. */
private val READING = 5.dp
private val NUMBERS_GAP = 6.dp

/** The mark on a filled line's last point: iOS's symbol of 70 square points. */
private val FILLED_DOT = 4.7.dp

/**
 * How a number has moved over time (the exercise's estimate, the waist, the weight): a line through [points] over hairlines at [marks], whose
 * numbers have a place of their own at its right, with a dot on the last point. Where the points and the marks are is the engine's
 * to say, so that the scale is the same on every platform.
 *
 * - [filled] is a soft fill under the line.
 * - [startDot] is a hollow dot on the first point, for a line that's read as from there to here.
 * - [dots] are the readings the line is the trend of, small and grey under it.
 * - [smooth] bends the line from point to point, as iOS's trend does, and never past one ([trendSlopes]).
 * - [under] is what stands under it, as wide as the line is: [ScaleLabels] with its days.
 *
 * It reads from the left on every phone. [name] is what a screen reader calls it, and [value] what it says: "From 86 to 82.5 cm".
 */
@Composable
fun TrendLine(
    points: List<TrendPoint>,
    name: String,
    modifier: Modifier = Modifier,
    value: String? = null,
    height: Dp = 96.dp,
    marks: List<TrendMark> = PlainMarks,
    filled: Boolean = false,
    startDot: Boolean = false,
    dots: List<TrendPoint> = emptyList(),
    smooth: Boolean = false,
    under: @Composable () -> Unit = {},
) {
    val accent = LocalAccent.current.resolve()
    val hairline = Ink.hairline.resolve()
    val grey = Ink.text3.resolve()
    val surface = Ink.surface.resolve()
    val measurer = rememberTextMeasurer()
    val density = LocalDensity.current
    val style =
        TextStyle(
            fontSize = scaleWordsSize(),
            fontWeight = FontWeight.SemiBold,
            fontFeatureSettings = "tnum",
            color = grey,
        )
    val numbers = remember(marks, style, density) { marks.map { measurer.measure(it.label, style) } }
    val widest = numbers.maxOfOrNull { it.size.width } ?: 0
    val room = if (widest > 0) with(density) { widest.toDp() } + NUMBERS_GAP else 0.dp
    Column(
        // With what's under it: apart from that, TalkBack has the line before everything else on the page.
        modifier.fillMaxWidth().semantics(mergeDescendants = true) {
            contentDescription = name
            if (value != null) stateDescription = value
        },
    ) {
        Canvas(Modifier.fillMaxWidth().height(height)) {
            val plot = Size(size.width - room.toPx(), size.height)
            marks.forEachIndexed { index, mark ->
                val y = trendPlace(TrendPoint(0f, mark.y), plot).y
                drawLine(hairline, Offset(0f, y), Offset(plot.width, y), 1.dp.toPx())
                if (mark.label.isEmpty()) return@forEachIndexed
                val number = numbers[index]
                val top = trendMarkTop(mark.y, plot.height, number.size.height.toFloat())
                drawText(number, topLeft = Offset(size.width - number.size.width, top))
            }
            for (dot in dots) drawCircle(grey, READING.toPx() / 2, trendPlace(dot, plot))
            if (points.isEmpty()) return@Canvas
            val places = points.map { trendPlace(it, plot) }
            val (first, last) = places.first() to places.last()
            val line = trendPath(places, smooth)
            if (filled) {
                val area =
                    Path().apply {
                        addPath(line)
                        lineTo(last.x, plot.height)
                        lineTo(first.x, plot.height)
                        close()
                    }
                drawPath(area, Brush.verticalGradient(listOf(accent.copy(alpha = 0.22f), accent.copy(alpha = 0.03f))))
            }
            drawPath(line, accent, style = Stroke(LINE.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
            if (startDot && places.size > 1) {
                drawCircle(surface, 4.dp.toPx(), first)
                drawCircle(grey, 3.dp.toPx(), first, style = Stroke(2.dp.toPx()))
            }
            if (filled) {
                drawCircle(accent, FILLED_DOT.toPx(), last)
            } else {
                // Its ring is the card's, and lifts it off the line. On a fill it would be a hole.
                drawCircle(surface, 6.dp.toPx(), last)
                drawCircle(accent, 4.dp.toPx(), last)
            }
        }
        Box(Modifier.absolutePadding(right = room)) { under() }
    }
}
