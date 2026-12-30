package dev.svindland.stadig.lift.progress

import androidx.annotation.DrawableRes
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
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.Eyebrow
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.Mark
import dev.svindland.stadig.design.NumeralText
import dev.svindland.stadig.design.Ruler
import dev.svindland.stadig.design.inkCard
import dev.svindland.stadig.design.numberLocale
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.spokenAs
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.exercise.Capsule
import dev.svindland.stadig.lift.exercise.Fact
import dev.svindland.stadig.lift.plan.Caption
import dev.svindland.stadig.lift.plan.CardText
import dev.svindland.stadig.lift.shared.AgilityTestView
import dev.svindland.stadig.lift.shared.AgilityView
import dev.svindland.stadig.lift.shared.DisciplineView
import dev.svindland.stadig.lift.shared.EnduranceView
import dev.svindland.stadig.lift.shared.ExerciseFact
import dev.svindland.stadig.lift.shared.PageState
import dev.svindland.stadig.lift.shared.ProgressText
import dev.svindland.stadig.lift.shared.ScoreScreen
import dev.svindland.stadig.lift.shared.ScoreText
import dev.svindland.stadig.lift.shared.ScoreViewModel
import dev.svindland.stadig.lift.shared.formatNumber
import dev.svindland.stadig.lift.sources.SourcesLink
import dev.svindland.stadig.lift.shared.R as SharedR

/** One score's own page, over Your shape: Endurance, Agility or training Discipline in full. */
@Composable
internal fun ScorePage(
    model: ScoreViewModel,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val state by model.state.collectAsStateWithLifecycle()
    ScoreContent(state, onBack, model::retry, modifier)
}

@Composable
internal fun ScoreContent(
    state: PageState<ScoreScreen>,
    onBack: () -> Unit,
    onRetry: () -> Unit,
    modifier: Modifier = Modifier,
) {
    ProgressSubpage(
        "progress.scorePage",
        eyebrow = stringResource(SharedR.string.progress_shape),
        title = state.screen?.label,
        state = state,
        onBack = onBack,
        onRetry = onRetry,
        modifier = modifier,
    ) {
        val links = Modifier.padding(horizontal = 4.dp)
        state.screen?.endurance?.let {
            EnduranceCard(it)
            SourcesLink("progress.endurance", links)
        }
        state.screen?.agility?.let {
            AgilityCard(it)
            SourcesLink("progress.agility", links)
        }
        // Its rule is the plan's own, with no study behind it.
        state.screen?.discipline?.let { DisciplineCard(it) }
    }
}

/** A page's one card, under what it's called. */
@Composable
internal fun ScoreCard(
    tag: String,
    title: String,
    beside: @Composable () -> Unit = {},
    content: @Composable ColumnScope.() -> Unit,
) {
    Column(
        Modifier
            .fillMaxWidth()
            .testTag(tag)
            .inkCard()
            .padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        FlowRow(
            Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalArrangement = Arrangement.spacedBy(6.dp),
            itemVerticalAlignment = Alignment.CenterVertically,
        ) {
            Eyebrow(title, Modifier.padding(end = 12.dp).semantics { heading() })
            beside()
        }
        content()
    }
}

/**
 * Endurance: the score, what Health Connect has of the heart, the cardio in a week, how the heart settles, the latest test and what to do
 * when it lags.
 */
@Composable
private fun EnduranceCard(endurance: EnduranceView) {
    val strings = strings()
    ScoreCard("progress.endurance", stringResource(SharedR.string.endurance_title)) {
        val score = endurance.score
        val fraction = endurance.fraction
        if (score != null && fraction != null) {
            NumeralText(
                ScoreText.score(score, strings),
                44.sp,
                Modifier.spokenAs(stringResource(SharedR.string.endurance_score_spoken, score)),
                weight = FontWeight.ExtraBold,
            )
            LevelledRuler(fraction, needsWork = false, Modifier.padding(bottom = 4.dp))
        }
        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
            val vo2Max = endurance.vo2Max?.let { formatNumber(it, 1, numberLocale()) }
            ScoreFact(
                stringResource(SharedR.string.endurance_vo2_max),
                vo2Max ?: stringResource(SharedR.string.endurance_from_watch),
            )
            val resting = endurance.restingHeartRate?.let { stringResource(SharedR.string.endurance_bpm, it) }
            ScoreFact(
                stringResource(SharedR.string.endurance_resting),
                resting ?: stringResource(SharedR.string.endurance_none),
            )
            val minutes = stringResource(SharedR.string.endurance_minutes, endurance.cardioMinutes)
            ScoreFact(stringResource(SharedR.string.endurance_cardio), minutes)
            endurance.recoveryImproving?.let { improving ->
                val words =
                    if (improving) {
                        SharedR.string.endurance_recovery_improving
                    } else {
                        SharedR.string.endurance_recovery_holding
                    }
                ScoreFact(stringResource(SharedR.string.endurance_recovery), stringResource(words))
            }
            endurance.benchmark?.let {
                ScoreFact(it.label, ProgressText.benchmark(it, strings, numberLocale()))
            }
        }
        endurance.advice?.let { MarkedLine(R.drawable.ic_do_next, ProgressText.advice(it, strings), "progress.advice") }
    }
}

@Composable
private fun ScoreFact(
    title: String,
    value: String,
) = Fact(ExerciseFact(title, value), "progress.fact")

/** Agility: the area that holds it back, and a row for each mobility test taken. */
@Composable
private fun AgilityCard(agility: AgilityView) {
    ScoreCard(
        "progress.agility",
        stringResource(SharedR.string.agility_title),
        beside = {
            agility.limiter?.let {
                val ink = Ink.ok.resolve()
                Capsule(
                    stringResource(SharedR.string.agility_limiter, it),
                    ink,
                    ink.copy(alpha = WASH),
                    height = 22.dp,
                    padding = 8.dp,
                    Modifier.testTag("progress.limiter"),
                )
            }
        },
    ) {
        if (agility.tests.isEmpty()) CardText(stringResource(SharedR.string.agility_empty))
        for (test in agility.tests) Test(test)
        if (agility.tests.isNotEmpty()) {
            val days = agility.withinDays
            Caption(pluralStringResource(SharedR.plurals.agility_within, days, days), ink = Ink.text2.resolve())
        }
        ProgressText.physio(agility, strings())?.let { MarkedLine(R.drawable.ic_physio, it, "progress.physio") }
    }
}

private const val WASH = 0.14f

@Composable
private fun Test(test: AgilityTestView) {
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        FlowRow(
            Modifier.fillMaxWidth().testTag("progress.test").semantics(mergeDescendants = true) {},
            horizontalArrangement = Arrangement.SpaceBetween,
            itemVerticalAlignment = Alignment.CenterVertically,
        ) {
            BasicText(
                test.label,
                modifier = Modifier.padding(end = 12.dp),
                style = TextStyle(fontSize = 15.sp, lineHeight = 20.sp, color = Ink.text.resolve()),
            )
            Caption(test.words, ink = Ink.text2.resolve())
        }
        LevelledRuler(test.fraction, needsWork = test.limiter)
    }
}

/** A score on a ruler in fifths, which what's over it has said. The one that needs work is in the colour for that. */
@Composable
private fun LevelledRuler(
    fraction: Double,
    needsWork: Boolean,
    modifier: Modifier = Modifier,
) {
    Box(modifier.clearAndSetSemantics {}) {
        val color = if (needsWork) Ink.ok.resolve() else LocalAccent.current.resolve()
        Ruler(fraction.toFloat(), color, height = 10.dp, divisions = 5)
    }
}

/** Training discipline: how much of what was planned was done, against the zone to be in. */
@Composable
private fun DisciplineCard(discipline: DisciplineView) {
    val strings = strings()
    val locale = numberLocale()
    ScoreCard("progress.discipline", stringResource(SharedR.string.discipline_title)) {
        Column(
            Modifier
                .testTag("progress.disciplineGauge")
                .spokenAs(ProgressText.disciplineSpoken(discipline, strings, locale)),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            val color = if (discipline.below) Ink.ok.resolve() else LocalAccent.current.resolve()
            Ruler((discipline.fraction ?: 0.0).toFloat(), color, marker = discipline.zoneFrom / WHOLE)
            FlowRow(
                Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                itemVerticalAlignment = Alignment.CenterVertically,
            ) {
                Row(
                    Modifier.padding(end = 12.dp),
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    NumeralText(ProgressText.percent(discipline, strings, locale), 20.sp)
                    CardText(discipline.band ?: stringResource(SharedR.string.discipline_nothing_planned))
                }
                Eyebrow(stringResource(SharedR.string.discipline_zone, discipline.zoneFrom, discipline.zoneTo))
            }
        }
        BasicText(
            ProgressText.planned(discipline, strings),
            style = TextStyle(fontSize = 15.sp, lineHeight = 20.sp, color = Ink.text.resolve()),
        )
        CardText(discipline.note)
        Caption(stringResource(SharedR.string.discipline_note), ink = Ink.text2.resolve())
    }
}

private const val WHOLE = 100f

/** A sentence with a mark before it. */
@Composable
private fun MarkedLine(
    @DrawableRes mark: Int,
    text: String,
    tag: String,
) {
    Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        Mark(mark, Ink.text2.resolve(), 17.sp)
        BasicText(
            text,
            modifier = Modifier.testTag(tag),
            style = TextStyle(fontSize = 13.sp, lineHeight = 18.sp, color = Ink.text.resolve()),
        )
    }
}
