package dev.svindland.stadig.lift.progress

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.ChangeChip
import dev.svindland.stadig.design.ChangeDirection
import dev.svindland.stadig.design.Eyebrow
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.LevelLabel
import dev.svindland.stadig.design.LevelRuler
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.NumeralText
import dev.svindland.stadig.design.Ruler
import dev.svindland.stadig.design.inkCard
import dev.svindland.stadig.design.numberLocale
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.spokenAs
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.lift.plan.Caption
import dev.svindland.stadig.lift.plan.CardText
import dev.svindland.stadig.lift.shared.LiftScoreView
import dev.svindland.stadig.lift.shared.NextLevelView
import dev.svindland.stadig.lift.shared.ProgressText
import dev.svindland.stadig.lift.shared.ScoreText
import dev.svindland.stadig.lift.shared.StatLineView
import dev.svindland.stadig.lift.shared.StrengthView
import dev.svindland.stadig.lift.sources.SourcesLink
import dev.svindland.stadig.lift.today.stacksForLargeText
import dev.svindland.stadig.lift.shared.R as SharedR

/** Strength: the score large on a ruler marked with the levels, how it has moved, and how far to the next level. */
@Composable
internal fun StrengthCard(strength: StrengthView) {
    Column(
        Modifier
            .fillMaxWidth()
            .testTag("progress.strength")
            .inkCard()
            .padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        val fraction = strength.line.fraction
        if (strength.line.score != null && fraction != null) {
            Hero(strength)
            val levels = levels()
            val reached = levels.indexOfFirst { it.name == strength.level }
            LevelRuler(fraction.toFloat(), levels, reached.takeIf { it >= 0 })
            strength.next?.let { NextLevel(it) }
        } else {
            Eyebrow(stringResource(SharedR.string.progress_strength))
            CardText(stringResource(SharedR.string.progress_strength_empty))
        }
        SourcesLink("progress.strength")
    }
}

/** The levels in order, as Swift names them. */
@Composable
private fun levels(): List<LevelLabel> =
    listOf(
        LevelLabel(stringResource(SharedR.string.progress_level_beginner)),
        LevelLabel(stringResource(SharedR.string.progress_level_novice)),
        LevelLabel(
            stringResource(SharedR.string.progress_level_intermediate),
            stringResource(SharedR.string.progress_level_intermediate_short),
        ),
        LevelLabel(stringResource(SharedR.string.progress_level_advanced)),
        LevelLabel(stringResource(SharedR.string.progress_level_elite)),
    )

/** The score with its level, and how it has moved at the end of the line, or under them where they fill it. */
@Composable
private fun Hero(strength: StrengthView) {
    FlowRow(
        Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalArrangement = Arrangement.spacedBy(8.dp),
        itemVerticalAlignment = Alignment.Bottom,
    ) {
        Column(Modifier.padding(end = 8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Eyebrow(stringResource(SharedR.string.progress_strength))
            FlowRow(
                Modifier.testTag("progress.strengthScore").semantics(mergeDescendants = true) {},
                horizontalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                NumeralText(
                    ScoreText.score(strength.line.score, strings()),
                    HERO.sp,
                    Modifier.alignByBaseline(),
                    weight = FontWeight.ExtraBold,
                )
                strength.level?.let {
                    BasicText(
                        it,
                        modifier = Modifier.alignByBaseline(),
                        style = TextStyle(fontSize = 20.sp, fontWeight = FontWeight.Bold, color = Ink.text.resolve()),
                    )
                }
            }
        }
        StrengthMoved(strength.line)
    }
}

private const val HERO = 76

/** The chip: how far Strength has moved, or where it's heading before there's anything to measure from. */
@Composable
private fun StrengthMoved(line: StatLineView) {
    val strings = strings()
    val locale = textLocale()
    val chip = Modifier.padding(bottom = 6.dp).testTag("progress.strengthChange")
    val change = line.change
    if (change != null) {
        val spoken = ScoreText.changeSpoken(change, strings, locale)
        ChangeChip(ScoreText.chip(change, strings, locale), spoken, change.direction, chip)
    } else {
        ScoreText.trendChip(line.trend, strings, locale)?.let { ChangeChip(it, it, heading(line.trend), chip) }
    }
}

private fun heading(trend: String) =
    when (trend) {
        "ahead", "onPace" -> ChangeDirection.Up
        "regressing" -> ChangeDirection.Down
        else -> ChangeDirection.Steady
    }

/** "3 points to Intermediate. Overhead press gets you there fastest." */
@Composable
private fun NextLevel(next: NextLevelView) {
    val strings = strings()
    val strong = SpanStyle(fontWeight = FontWeight.SemiBold, color = Ink.text.resolve())
    val words =
        buildAnnotatedString {
            withStyle(strong) { append(ProgressText.nextLevel(next, strings)) }
            ProgressText.fastest(next, strings)?.let { append(" $it") }
        }
    BasicText(
        words,
        modifier = Modifier.testTag("progress.nextLevel"),
        style =
            TextStyle(
                fontSize = 16.sp,
                lineHeight = 21.sp,
                fontWeight = FontWeight.Medium,
                color = Ink.text2.resolve(),
            ),
    )
}

/** Every lift on the same ruler, strongest first, so the weakest, flagged, ends those that are scored. */
@Composable
internal fun LiftsCard(
    lifts: List<LiftScoreView>,
    onLift: (exerciseID: String) -> Unit,
) {
    Column(
        Modifier.fillMaxWidth().inkCard().padding(start = 16.dp, top = 14.dp, end = 16.dp, bottom = 10.dp),
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        TitleAndNote(
            stringResource(SharedR.string.progress_lifts),
            stringResource(SharedR.string.progress_lifts_detail),
        )
        Column {
            for (lift in lifts) {
                val opens = lift.exerciseID.takeIf { lift.score != null }
                if (opens == null) UnscoredLift(lift) else ScoredLift(lift) { onLift(opens) }
            }
        }
    }
}

/** One that's scored opens its exercise. */
@Composable
private fun ScoredLift(
    lift: LiftScoreView,
    onOpen: () -> Unit,
) {
    val strings = strings()
    val row =
        Modifier
            .fillMaxWidth()
            .testTag("progress.lift")
            .clickable(role = Role.Button, onClick = onOpen)
            .spokenAs(ProgressText.lift(lift, strings, numberLocale()))
            .heightIn(min = 48.dp)
    val name: @Composable (Modifier) -> Unit = { modifier ->
        Column(modifier) {
            BasicText(
                lift.label,
                style =
                    TextStyle(
                        fontSize = 15.sp,
                        lineHeight = 20.sp,
                        fontWeight = FontWeight.SemiBold,
                        color = Ink.text.resolve(),
                    ),
            )
            if (lift.weakest) {
                BasicText(
                    stringResource(SharedR.string.progress_weakest),
                    style =
                        TextStyle(
                            fontSize = 12.sp,
                            lineHeight = 16.sp,
                            fontWeight = FontWeight.SemiBold,
                            color = Ink.words(Ink.ok).resolve(),
                        ),
                )
            }
        }
    }
    val gauge: @Composable (Modifier) -> Unit = { modifier ->
        Row(
            modifier,
            horizontalArrangement = Arrangement.spacedBy(12.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            val color = if (lift.weakest) Ink.ok.resolve() else LocalAccent.current.resolve()
            Ruler((lift.fraction ?: 0.0).toFloat(), color, Modifier.weight(1f))
            Box(Modifier.widthIn(min = grown(30.sp)), contentAlignment = Alignment.CenterEnd) {
                NumeralText(
                    ScoreText.score(lift.score, strings),
                    base = 20.sp,
                    color = (if (lift.weakest) Ink.ok else Ink.text).resolve(),
                )
            }
        }
    }
    if (stacksForLargeText()) {
        Column(row.padding(vertical = 4.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            name(Modifier)
            gauge(Modifier.fillMaxWidth())
        }
    } else {
        Row(
            row,
            horizontalArrangement = Arrangement.spacedBy(12.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            name(Modifier.width(grown(112.sp)))
            gauge(Modifier.weight(1f))
        }
    }
}

/** One that isn't yet has nothing to open. */
@Composable
private fun UnscoredLift(lift: LiftScoreView) {
    FlowRow(
        Modifier
            .fillMaxWidth()
            .heightIn(min = 33.dp)
            .testTag("progress.unscoredLift")
            .spokenAs(ProgressText.lift(lift, strings(), numberLocale())),
        horizontalArrangement = Arrangement.SpaceBetween,
        itemVerticalAlignment = Alignment.CenterVertically,
    ) {
        CardText(lift.label, Modifier.padding(end = 12.dp))
        Caption(stringResource(SharedR.string.progress_not_scored))
    }
}

/** A column as wide as [width] of text is now. */
@Composable
private fun grown(width: TextUnit) = with(LocalDensity.current) { width.toDp() }
