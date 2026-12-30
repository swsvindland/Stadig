package dev.svindland.stadig.macro.progress

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.numberLocale
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.dayPatterns
import dev.svindland.stadig.macro.plan.CardTitle
import dev.svindland.stadig.macro.plan.LineOrStack
import dev.svindland.stadig.macro.plan.PlanCard
import dev.svindland.stadig.macro.plan.captionStyle
import dev.svindland.stadig.macro.shared.MacroCaloriesCard
import dev.svindland.stadig.macro.shared.ProgressText

private val BARS = 60.dp

/** What's between two bars, as a part of the room each day has. */
private const val GAP = 0.2f
private val BAR_CORNER = 3.dp
private val LEAST_BAR = 1.dp
private val LINE = 1.5.dp

/**
 * The last four weeks of calories as bars, days logged in part on the track's grey, against the target (a solid line) and maintenance
 * (dashed). A day with nothing logged is left blank.
 */
@Composable
internal fun CaloriesCard(card: MacroCaloriesCard) {
    val strings = strings()
    val locale = numberLocale()
    PlanCard(10.dp, Modifier.testTag("progress.calories")) {
        LineOrStack {
            CardTitle(stringResource(R.string.progress_calories))
            BasicText(
                ProgressText.calories(card, strings, dayPatterns(), textLocale()),
                style = captionStyle().copy(color = Ink.text3.resolve()),
            )
        }
        Bars(card, ProgressText.bars(card, strings))
        LineOrStack(gap = 8.dp, lineGap = 4.dp) {
            LineMark(ProgressText.maintenance(card, strings, locale), dashed = true)
            ProgressText.target(card, strings, locale)?.let { LineMark(it, dashed = false) }
        }
    }
}

@Composable
private fun Bars(
    card: MacroCaloriesCard,
    spoken: String,
) {
    val full = LocalAccent.current.resolve()
    val partial = Ink.track.resolve()
    val maintenance = Ink.text3.resolve()
    val target = Ink.text.resolve()
    Canvas(
        Modifier
            .fillMaxWidth()
            .height(BARS)
            .testTag("progress.calories.chart")
            .semantics { contentDescription = spoken },
    ) {
        val room = size.width / card.days.size
        val width = room * (1 - GAP)
        card.days.forEachIndexed { index, day ->
            val height = barHeight(day.share ?: return@forEachIndexed, size.height, LEAST_BAR.toPx())
            // Time goes from left to right on every phone.
            bar(room * index + (room - width) / 2, width, height, if (day.full) full else partial)
        }
        across(card.maintenanceY, maintenance, PathEffect.dashPathEffect(floatArrayOf(4.dp.toPx(), 3.dp.toPx())))
        card.targetY?.let { across(it, target) }
    }
}

/** How tall a day's bar is, [share] of the [room]. A day with food on it has one that can be seen. */
internal fun barHeight(
    share: Double,
    room: Float,
    least: Float,
): Float = (share.toFloat() * room).coerceIn(least, maxOf(least, room))

/** A bar on the chart's foot, round at its top. */
private fun DrawScope.bar(
    left: Float,
    width: Float,
    height: Float,
    color: Color,
) {
    val round = CornerRadius(minOf(BAR_CORNER.toPx(), width / 2, height))
    val shape =
        RoundRect(
            left,
            size.height - height,
            left + width,
            size.height,
            topLeftCornerRadius = round,
            topRightCornerRadius = round,
        )
    drawPath(Path().apply { addRoundRect(shape) }, color)
}

/** A line across the bars [share] of the way up, whole at the chart's own top and foot too. */
private fun DrawScope.across(
    share: Double,
    color: Color,
    dashes: PathEffect? = null,
) {
    val half = LINE.toPx() / 2
    val y = (size.height * (1 - share.toFloat())).coerceIn(half, size.height - half)
    drawLine(color, Offset(0f, y), Offset(size.width, y), LINE.toPx(), pathEffect = dashes)
}

/** What one of the two lines is, after a piece of it. */
@Composable
private fun LineMark(
    words: String,
    dashed: Boolean,
) = Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
    val color = (if (dashed) Ink.text3 else Ink.text).resolve()
    Canvas(Modifier.size(14.dp, 2.dp)) {
        val dashes = if (dashed) PathEffect.dashPathEffect(floatArrayOf(3.dp.toPx(), 2.dp.toPx())) else null
        drawLine(color, Offset(0f, center.y), Offset(size.width, center.y), LINE.toPx(), pathEffect = dashes)
    }
    BasicText(words, style = captionStyle().copy(fontFeatureSettings = "tnum", color = Ink.text3.resolve()))
}
