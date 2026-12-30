package dev.svindland.stadig.lift.today

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.BackBar
import dev.svindland.stadig.design.Eyebrow
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.NumeralText
import dev.svindland.stadig.design.Ruler
import dev.svindland.stadig.design.inkCard
import dev.svindland.stadig.design.numberLocale
import dev.svindland.stadig.design.rememberFitTogether
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.plan.PlanColumn
import dev.svindland.stadig.lift.shared.DayText
import dev.svindland.stadig.lift.shared.HealthSteps
import dev.svindland.stadig.lift.shared.StepsText
import dev.svindland.stadig.lift.shared.StepsView
import dev.svindland.stadig.lift.shared.TodayViewModel
import dev.svindland.stadig.lift.shared.isReached
import dev.svindland.stadig.lift.shared.share
import dev.svindland.stadig.lift.sources.SourcesLink
import dev.svindland.stadig.lift.shared.R as SharedR

/**
 * The steps behind Today's row: today's against the aim, the last seven days, and why the aim is what it is. It reads Today for itself
 * through [model]. Once Today says why there's no aim, there's nothing here, and it goes [onBack] by itself. Until it says either, as in
 * the moment before Health Connect has been read at a launch, it stays.
 */
@Composable
fun StepsPage(
    model: TodayViewModel,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val state by model.state.collectAsStateWithLifecycle()
    val screen = state.screen
    val over = screen != null && screen.steps == null && screen.stepsWaiting != null
    LaunchedEffect(over) { if (over) onBack() }
    val problem = state.problem != null
    val back: @Composable () -> Unit = { BackBar("today.stepsBack", onBack) }
    PlanColumn("today.stepsPage", problem, answered = problem || screen != null, back, modifier) {
        PageHeading(stringResource(R.string.today_title), stringResource(SharedR.string.steps))
        if (problem) TodayProblem(model::retry)
        screen?.steps?.let {
            StepsCard(it)
            SourcesLink("today.steps", Modifier.padding(horizontal = 4.dp))
        }
    }
}

/** It's judged by the week's average, so one quiet day doesn't matter. To a screen reader it's one thing, and the bars are for the eye. */
@Composable
internal fun StepsCard(steps: StepsView) {
    val strings = strings()
    val numbers = numberLocale()
    Column(
        Modifier
            .fillMaxWidth()
            .testTag("today.stepsCard")
            .inkCard()
            .semantics(mergeDescendants = true) {}
            .padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Apart {
            Eyebrow(stringResource(SharedR.string.steps), Modifier.padding(end = 12.dp))
            Said(StepsText.aim(steps, strings, numbers))
        }
        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
            // At larger text the count is a line of its own, however short what's left is.
            Apart(LocalDensity.current.fontScale < TWO_LINES_FROM) {
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    NumeralText(StepsText.count(steps.today, numbers), 28.sp, Modifier.alignByBaseline())
                    Said(stringResource(SharedR.string.steps_today), Modifier.alignByBaseline().padding(end = 12.dp))
                }
                val ink = if (steps.isReached) Ink.words(Ink.good) else Ink.text2
                Said(StepsText.left(steps, strings, numbers), ink = ink.resolve())
            }
            // The words over it say how far along.
            Ruler(steps.share, LocalAccent.current.resolve(), Modifier.clearAndSetSemantics {}, height = 10.dp)
        }
        Days(steps)
        val ink =
            when (steps.onTrack) {
                true -> Ink.words(Ink.good)
                false -> Ink.words(Ink.ok)
                null -> Ink.text2
            }
        Said(StepsText.week(steps, strings, numbers), ink = ink.resolve())
        StepsText.heading(steps, strings, numbers)?.let { Said(it, ink = Ink.text.resolve()) }
        BasicText(
            steps.reason,
            style = TextStyle(fontSize = 13.sp, lineHeight = 18.sp, color = Ink.text2.resolve()),
        )
    }
}

/** Two things at either end of a line, or under one another where they don't fit or aren't to be [together]. */
@Composable
private fun Apart(
    together: Boolean = true,
    content: @Composable () -> Unit,
) = FlowRow(
    Modifier.fillMaxWidth(),
    horizontalArrangement = Arrangement.SpaceBetween,
    itemVerticalAlignment = Alignment.CenterVertically,
    maxItemsInEachRow = if (together) 2 else 1,
) { content() }

@Composable
private fun Said(
    text: String,
    modifier: Modifier = Modifier,
    ink: Color = Ink.text2.resolve(),
) = BasicText(
    text,
    modifier,
    style = TextStyle(fontSize = 15.sp, lineHeight = 20.sp, fontFeatureSettings = "tnum", color = ink),
)

/** The last seven whole days as bars, those that reached the aim in the accent, under a dashed line at the aim. */
@Composable
private fun Days(steps: StepsView) {
    val top = maxOf(steps.aim.toLong(), steps.week.maxOfOrNull(HealthSteps::count) ?: 0L, 1L).toFloat()
    val line = Ink.text2.resolve()
    Column(Modifier.fillMaxWidth().clearAndSetSemantics {}, verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row(
            Modifier
                .fillMaxWidth()
                .height(BARS)
                .drawWithContent {
                    drawContent()
                    val stroke = 1.5.dp.toPx()
                    // Whole where the aim is the top.
                    val y = (size.height * (1 - steps.aim / top)).coerceAtLeast(stroke / 2)
                    drawLine(
                        line,
                        Offset(0f, y),
                        Offset(size.width, y),
                        strokeWidth = stroke,
                        pathEffect = PathEffect.dashPathEffect(floatArrayOf(4.dp.toPx(), 3.dp.toPx())),
                    )
                },
            horizontalArrangement = Arrangement.spacedBy(GAP),
            verticalAlignment = Alignment.Bottom,
        ) {
            for (day in steps.week) {
                val ink = if (day.count >= steps.aim) LocalAccent.current else Ink.track
                Box(
                    Modifier
                        .weight(1f)
                        .fillMaxHeight(day.count.coerceAtLeast(0) / top)
                        .clip(RoundedCornerShape(4.dp))
                        .background(ink.resolve()),
                )
            }
        }
        val locale = textLocale()
        val names = steps.week.map { DayText.weekday(it.day, locale) }
        // Seven of them share the card's width at any text size.
        val fit = rememberFitTogether(names, DAY)
        Row(horizontalArrangement = Arrangement.spacedBy(GAP)) {
            for (name in names) {
                BasicText(
                    name,
                    Modifier.weight(1f),
                    style = DAY.copy(textAlign = TextAlign.Center, color = Ink.text3.resolve()),
                    maxLines = 1,
                    autoSize = fit,
                )
            }
        }
    }
}

private const val TWO_LINES_FROM = 1.3f
private val BARS = 64.dp
private val GAP = 8.dp
private val DAY = TextStyle(fontSize = 12.sp)
