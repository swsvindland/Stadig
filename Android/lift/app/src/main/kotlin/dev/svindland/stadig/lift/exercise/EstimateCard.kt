package dev.svindland.stadig.lift.exercise

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Eyebrow
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.NumeralText
import dev.svindland.stadig.design.ScaleLabels
import dev.svindland.stadig.design.SmallLevelRuler
import dev.svindland.stadig.design.TrendLine
import dev.svindland.stadig.design.TrendPoint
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

/** The estimate over time: the line over a soft fill, the last point marked. */
@Composable
private fun EstimateLine(
    exercise: ExerciseScreen,
    estimate: EstimateView,
) {
    val name = ExerciseText.lineSpoken(exercise, strings())
    TrendLine(
        estimate.line.map { TrendPoint(it.x.toFloat(), it.y.toFloat()) },
        name = estimate.sentence?.let { nameAndHint(name, it) } ?: name,
        modifier = Modifier.testTag("library.line"),
        filled = true,
    )
}

/** The first day, the middle one and the last, under the line. The sentence says it all to a screen reader. */
@Composable
private fun Scale(estimate: EstimateView) {
    val days = ExerciseText.scale(estimate, strings(), dayPatterns(), textLocale())
    ScaleLabels(days, Modifier.testTag("library.scale")) { index ->
        when (index) {
            0 -> 0f
            days.lastIndex -> 1f
            else -> 0.5f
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
        // The score and its level are said over it.
        val levels = LEVELS.map { stringResource(it) }
        SmallLevelRuler(score.fraction.toFloat(), levels, Modifier.testTag("library.levels"))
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
