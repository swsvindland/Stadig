package dev.svindland.stadig.lift.exercise

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Eyebrow
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.NumeralText
import dev.svindland.stadig.design.Ruler
import dev.svindland.stadig.design.inkCard
import dev.svindland.stadig.design.nameAndHint
import dev.svindland.stadig.design.numberLocale
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.spokenAs
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.dayPatterns
import dev.svindland.stadig.lift.session.Measure
import dev.svindland.stadig.lift.session.largeText
import dev.svindland.stadig.lift.shared.EstimatePointView
import dev.svindland.stadig.lift.shared.EstimateScoreView
import dev.svindland.stadig.lift.shared.EstimateView
import dev.svindland.stadig.lift.shared.ExerciseScreen
import dev.svindland.stadig.lift.shared.ExerciseText
import dev.svindland.stadig.lift.sources.SourcesLink
import dev.svindland.stadig.lift.shared.R as SharedR

/**
 * The estimated one-rep max as the page's big number, how it has moved in a sentence, its line, and the score on the levels' ruler,
 * over what they all rest on.
 */
@Composable
internal fun EstimateCard(
    exercise: ExerciseScreen,
    estimate: EstimateView,
    modifier: Modifier = Modifier,
) {
    Column(
        modifier
            .fillMaxWidth()
            .inkCard()
            .padding(16.dp)
            .testTag("library.estimate"),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        if (estimate.beside && !largeText()) {
            Row(
                Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.Bottom,
                horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                Amount(estimate)
                Column(
                    Modifier.weight(1f).padding(bottom = 4.dp),
                    horizontalAlignment = Alignment.End,
                    verticalArrangement = Arrangement.spacedBy(2.dp),
                ) { Moved(estimate, TextAlign.End) }
            }
        } else {
            Amount(estimate)
            if (estimate.sentence != null || estimate.ratio != null) {
                Column(verticalArrangement = Arrangement.spacedBy(2.dp)) { Moved(estimate, TextAlign.Start) }
            }
        }
        // One session is a point, and no line.
        if (estimate.line.size >= 2) {
            EstimateLine(exercise, estimate)
            Scale(estimate)
        }
        estimate.score?.let {
            Hairline(Modifier.padding(vertical = 2.dp))
            Score(it)
        }
        SourcesLink("library")
    }
}

/** "102 kg", whole: an estimate isn't good to a tenth, and the page's number reads at a glance. A screen reader is told the tenth. */
@Composable
private fun Amount(estimate: EstimateView) {
    val strings = strings()
    val number = ExerciseText.estimate(estimate, numberLocale())
    val unit = ExerciseText.estimateUnit(estimate, strings)
    val said = ExerciseText.estimateSpoken(estimate, strings, numberLocale())
    val spoken = Modifier.testTag("library.amount").spokenAs(said)
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Eyebrow(stringResource(SharedR.string.exercise_estimate))
        if (largeText()) {
            // The unit goes under a number that leaves it no room.
            FlowRow(spoken, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                NumeralText(number, AMOUNT.sp, Modifier.alignByBaseline(), weight = FontWeight.ExtraBold)
                BasicText(
                    unit,
                    modifier = Modifier.alignByBaseline(),
                    style = TextStyle(fontSize = 17.sp, fontWeight = FontWeight.SemiBold, color = Ink.text2.resolve()),
                )
            }
        } else {
            Box(spoken) { Measure(number, unit, AMOUNT, FontWeight.ExtraBold) }
        }
    }
}

private const val AMOUNT = 68

/** "Up 10 kg in 7 days", in the colour of how that reads, and "1.27 × bodyweight" under it. */
@Composable
private fun ColumnScope.Moved(
    estimate: EstimateView,
    align: TextAlign,
) {
    val colour =
        when (estimate.tone) {
            "good" -> Ink.good
            "caution" -> Ink.ok
            else -> Ink.text2
        }.resolve()
    estimate.sentence?.let {
        BasicText(
            it,
            modifier = Modifier.testTag("library.sentence"),
            style =
                TextStyle(
                    fontSize = 17.sp,
                    lineHeight = 22.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = colour,
                    textAlign = align,
                ),
        )
    }
    estimate.ratio?.let {
        BasicText(
            ExerciseText.ratio(it, strings(), numberLocale()),
            modifier = Modifier.testTag("library.ratio"),
            style = TextStyle(fontSize = 12.sp, lineHeight = 16.sp, color = Ink.text2.resolve(), textAlign = align),
        )
    }
}

/** The estimate over time: the line over a soft fill on three hairlines, the last point marked. */
@Composable
private fun EstimateLine(
    exercise: ExerciseScreen,
    estimate: EstimateView,
) {
    val accent = LocalAccent.current.resolve()
    val hairline = Ink.hairline.resolve()
    val name = ExerciseText.lineSpoken(exercise, strings())
    val spoken = estimate.sentence?.let { nameAndHint(name, it) } ?: name
    val points = estimate.line
    Canvas(
        Modifier
            .fillMaxWidth()
            .height(96.dp)
            .testTag("library.line")
            .semantics { contentDescription = spoken },
    ) {
        for (height in listOf(0f, 0.5f, 1f)) {
            drawLine(hairline, Offset(0f, size.height * height), Offset(size.width, size.height * height), 1.dp.toPx())
        }

        fun place(point: EstimatePointView) =
            Offset(point.x.toFloat() * size.width, (1 - point.y.toFloat()) * size.height)
        val line = Path()
        points.forEachIndexed { index, point ->
            val at = place(point)
            if (index == 0) line.moveTo(at.x, at.y) else line.lineTo(at.x, at.y)
        }
        val under =
            Path().apply {
                addPath(line)
                lineTo(place(points.last()).x, size.height)
                lineTo(place(points.first()).x, size.height)
                close()
            }
        drawPath(under, Brush.verticalGradient(listOf(accent.copy(alpha = 0.22f), accent.copy(alpha = 0.03f))))
        drawPath(line, accent, style = Stroke(2.5.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
        drawCircle(accent, radius = LAST_POINT.toPx() / 2, center = place(points.last()))
    }
}

/** The mark on the line's last point: iOS's symbol of 70 square points. */
private val LAST_POINT = 9.4.dp

/** The first day, the middle one and the last, under the line. The sentence says it all to a screen reader. */
@Composable
private fun Scale(estimate: EstimateView) {
    val days = ExerciseText.scale(estimate, strings(), dayPatterns(), textLocale())
    ScaleLabels(days, Modifier.testTag("library.scale")) { index ->
        when (index) {
            0 -> Alignment.CenterStart
            days.lastIndex -> Alignment.CenterEnd
            else -> Alignment.Center
        }
    }
}

/** "Score 53 · Novice", how far the next level is, and the ruler in fifths. */
@Composable
private fun Score(score: EstimateScoreView) {
    val strings = strings()
    val level: @Composable (Modifier) -> Unit = { modifier ->
        FlowRow(modifier, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
            BasicText(
                ExerciseText.score(score, strings),
                style = TextStyle(fontSize = 17.sp, fontWeight = FontWeight.SemiBold, color = Ink.text.resolve()),
            )
            BasicText(
                ExerciseText.level(score, strings),
                style = TextStyle(fontSize = 17.sp, fontWeight = FontWeight.Medium, color = Ink.text3.resolve()),
            )
        }
    }
    val next: @Composable () -> Unit = {
        ExerciseText.nextLevel(score, strings)?.let {
            BasicText(it, style = TextStyle(fontSize = 12.sp, lineHeight = 16.sp, color = Ink.text2.resolve()))
        }
    }
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        val row = Modifier.fillMaxWidth().testTag("library.score").semantics(mergeDescendants = true) {}
        if (largeText()) {
            Column(row, verticalArrangement = Arrangement.spacedBy(2.dp)) {
                level(Modifier)
                next()
            }
        } else {
            Row(
                row,
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                level(Modifier.weight(1f))
                next()
            }
        }
        // The score and its level are said over it, and the names under it are for the eye.
        Box(Modifier.clearAndSetSemantics {}) {
            Ruler(score.fraction.toFloat(), LocalAccent.current.resolve(), height = 14.dp, divisions = LEVELS.size)
        }
        // Each name is set against the tick that ends its fifth.
        ScaleLabels(LEVELS.map { stringResource(it) }, Modifier.testTag("library.levels")) { Alignment.CenterEnd }
    }
}

/** iOS's short names, for a ruler this narrow. */
private val LEVELS =
    listOf(
        R.string.exercise_level_beginner,
        R.string.exercise_level_novice,
        R.string.exercise_level_intermediate,
        R.string.exercise_level_advanced,
        R.string.exercise_level_elite,
    )

/**
 * Small capitals under a scale, each in an equal part of the width and set in it by [alignment]. They're all one size, which grows
 * with the text size to [LARGEST_LABEL] and gives way to the longest, so that none is cut. A screen reader passes over them.
 */
@Composable
private fun ScaleLabels(
    labels: List<String>,
    modifier: Modifier = Modifier,
    alignment: (index: Int) -> Alignment,
) {
    val measurer = rememberTextMeasurer()
    val density = LocalDensity.current
    val style = TextStyle(fontWeight = FontWeight.SemiBold, letterSpacing = 0.06.em, color = Ink.text3.resolve())
    val words = labels.map { it.uppercase() }
    BoxWithConstraints(modifier.fillMaxWidth().clearAndSetSemantics {}) {
        // Less than its part, so that two long ones side by side stay two.
        val room = constraints.maxWidth / words.size * LABEL_ROOM
        val size =
            remember(words, room, density) {
                with(density) {
                    val wanted = minOf(LABEL.sp.toDp(), LARGEST_LABEL)
                    val widest = words.maxOf { measurer.measure(it, style.copy(fontSize = wanted.toSp())).size.width }
                    (if (widest <= room) wanted else wanted * (room / widest)).toSp()
                }
            }
        Row(Modifier.fillMaxWidth()) {
            words.forEachIndexed { index, word ->
                Box(Modifier.weight(1f), contentAlignment = alignment(index)) {
                    BasicText(word, maxLines = 1, softWrap = false, style = style.copy(fontSize = size))
                }
            }
        }
    }
}

private const val LABEL = 10
private const val LABEL_ROOM = 0.92f
private val LARGEST_LABEL = 16.dp
