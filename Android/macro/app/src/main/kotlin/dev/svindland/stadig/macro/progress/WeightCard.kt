package dev.svindland.stadig.macro.progress

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkColor
import dev.svindland.stadig.design.InkSegmented
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.NumeralText
import dev.svindland.stadig.design.STACKED_FONT_SCALE
import dev.svindland.stadig.design.ScaleLabels
import dev.svindland.stadig.design.TrendLine
import dev.svindland.stadig.design.TrendMark
import dev.svindland.stadig.design.TrendPoint
import dev.svindland.stadig.design.numberLocale
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.spokenAs
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.macro.Measure
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.dayPatterns
import dev.svindland.stadig.macro.paceColor
import dev.svindland.stadig.macro.plan.CardTitle
import dev.svindland.stadig.macro.plan.PlanCard
import dev.svindland.stadig.macro.plan.bodyStyle
import dev.svindland.stadig.macro.plan.captionStyle
import dev.svindland.stadig.macro.shared.DayText
import dev.svindland.stadig.macro.shared.MacroNumbers
import dev.svindland.stadig.macro.shared.MacroPageState
import dev.svindland.stadig.macro.shared.MacroProgressScreen
import dev.svindland.stadig.macro.shared.MacroRange
import dev.svindland.stadig.macro.shared.MacroWeight
import dev.svindland.stadig.macro.shared.MacroWeightCard
import dev.svindland.stadig.macro.shared.MacroWeightChart
import dev.svindland.stadig.macro.shared.PlanText
import dev.svindland.stadig.macro.shared.ProgressText
import dev.svindland.stadig.macro.shared.choosesRange
import dev.svindland.stadig.macro.sources.SourcesLink

/** The trend's weight, the largest number on the page (iOS's `Measure`), and the week's change beside it. */
private const val HERO = 76f
private const val CHANGE = 20

private val CHART = 110.dp

/** The range beside the legend is no wider than this, as on iOS, and goes under it where it would be narrower than four fingertips. */
private val WIDEST_RANGE = 196.dp
private val NARROWEST_RANGE = 176.dp
private val LEGEND_GAP = 8.dp

/**
 * The trend's weight, how fast it moves and what that means for the phase, then the scale's readings as dots and the trend as a line: the
 * line is what's real. [range] is the one that's picked. The numbers can be of the one before it, and the card says so.
 */
@Composable
internal fun WeightCard(
    state: MacroPageState<MacroProgressScreen>,
    range: MacroRange,
    taps: ProgressTaps,
    modifier: Modifier = Modifier,
) {
    val screen = state.screen ?: return
    val card = screen.weight ?: return
    val strings = strings()
    PlanCard(12.dp, modifier.testTag("progress.weightCard")) {
        Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Hero(card)
            val words =
                card.sentence?.let {
                    ProgressText.sentence(it, strings, dayPatterns(), textLocale(), numberLocale())
                }
            if (words != null) {
                BasicText(
                    words,
                    modifier = Modifier.testTag("progress.sentence"),
                    style = bodyStyle().copy(color = Ink.text.resolve()),
                )
            }
        }
        val chart = card.chart
        if (chart != null) {
            Chart(screen, chart)
        } else {
            BasicText(
                stringResource(R.string.progress_weigh_in_each_morning),
                style = bodyStyle().copy(color = Ink.text2.resolve()),
            )
        }
        if (screen.choosesRange(range)) RangeAndLegend(range, taps.range, hasLegend = chart != null)
        ProgressText.stillShows(state, range, strings)?.let {
            BasicText(
                it,
                modifier = Modifier.testTag("progress.stillShows").semantics { liveRegion = LiveRegionMode.Polite },
                style = captionStyle().copy(color = Ink.text2.resolve()),
            )
        }
        ProgressText.misreads(card.misreads, strings)?.let {
            BasicText(it, style = captionStyle().copy(color = Ink.text3.resolve()))
        }
        SourcesLink("progress.weight", taps.sources)
    }
}

/** The weight with the week's change across from it, or under it where the text is large. */
@Composable
private fun Hero(card: MacroWeightCard) {
    val latest = card.latest
    val weight: @Composable (Modifier) -> Unit = {
        if (latest == null) {
            CardTitle(stringResource(R.string.progress_weight_trend), it)
        } else {
            Measure(
                MacroNumbers.marked(latest.text, numberLocale()),
                latest.unit,
                HERO,
                it.testTag("progress.trendWeight"),
            )
        }
    }
    val weekly = card.weekly
    if (weekly == null) {
        weight(Modifier)
    } else if (LocalDensity.current.fontScale >= STACKED_FONT_SCALE) {
        weight(Modifier)
        WeeklyChange(weekly, card.verdict, Alignment.Start)
    } else {
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            weight(Modifier.weight(1f).alignByBaseline())
            WeeklyChange(weekly, card.verdict, Alignment.End, Modifier.alignByBaseline())
        }
    }
}

/** "−0.40" in the pace's colour over "kg a week", read as one. The sentence under it says in words what the colour does. */
@Composable
private fun WeeklyChange(
    weekly: MacroWeight,
    verdict: String?,
    side: Alignment.Horizontal,
    modifier: Modifier = Modifier,
) = Column(
    modifier
        .testTag("progress.weeklyChange")
        .spokenAs(ProgressText.weekly(weekly, strings(), numberLocale())),
    horizontalAlignment = side,
    verticalArrangement = Arrangement.spacedBy(2.dp),
) {
    val color = verdict?.let { Ink.words(paceColor(it)) } ?: Ink.text
    NumeralText(PlanText.weekly(weekly, numberLocale()), CHANGE.sp, color = color.resolve())
    BasicText(ProgressText.aWeek(weekly, strings()), style = captionStyle().copy(color = Ink.text3.resolve()))
}

/** The scale's readings and the trend through them. A screen reader hears one sentence for all of it, over the range that's drawn. */
@Composable
private fun Chart(
    screen: MacroProgressScreen,
    chart: MacroWeightChart,
) {
    val locale = numberLocale()
    val points = remember(chart) { chart.points.map { TrendPoint(it.x.toFloat(), it.trend.toFloat()) } }
    val readings =
        remember(chart) {
            chart.points.mapNotNull { point -> point.scale?.let { TrendPoint(point.x.toFloat(), it.toFloat()) } }
        }
    val marks =
        remember(chart, locale) {
            chart.marks.map { TrendMark(it.y.toFloat(), MacroNumbers.marked(it.text, locale)) }
        }
    val patterns = dayPatterns()
    val words = textLocale()
    val days =
        listOf(
            DayText.dayAndMonth(chart.first, patterns, words),
            DayText.dayAndMonth(chart.middle, patterns, words),
            stringResource(R.string.progress_today),
        )
    TrendLine(
        points,
        name = ProgressText.chart(screen, strings(), locale) ?: stringResource(R.string.progress_weight_trend),
        Modifier.testTag("progress.chart"),
        height = CHART,
        marks = marks,
        dots = readings,
        smooth = true,
    ) {
        ScaleLabels(days, Modifier.padding(top = 6.dp)) { it / 2f }
    }
}

/**
 * What the dots and the line are, with the range beside it, or under it across the card. The picker is the same one wherever it goes and
 * whatever the chart does, so that the focus stays on what was picked.
 */
@Composable
private fun RangeAndLegend(
    range: MacroRange,
    onRange: (MacroRange) -> Unit,
    hasLegend: Boolean,
) {
    val stacks = !hasLegend || LocalDensity.current.fontScale >= STACKED_FONT_SCALE
    Layout(
        contents =
            listOf(
                { if (hasLegend) Legend() },
                { Ranges(range, onRange) },
            ),
        Modifier.fillMaxWidth(),
    ) { (legends, ranges), constraints ->
        val room = constraints.maxWidth
        val legend = legends.firstOrNull()?.measure(Constraints(maxWidth = room))
        val left = room - (legend?.width ?: 0) - LEGEND_GAP.roundToPx()
        val beside = !stacks && left >= NARROWEST_RANGE.roundToPx()
        val wide = if (beside) minOf(left, WIDEST_RANGE.roundToPx()) else room
        val picker = ranges.single().measure(Constraints.fixedWidth(wide))
        if (beside && legend != null) {
            val height = maxOf(legend.height, picker.height)
            layout(room, height) {
                legend.placeRelative(0, (height - legend.height) / 2)
                picker.placeRelative(room - picker.width, (height - picker.height) / 2)
            }
        } else {
            val top = if (legend == null) 0 else legend.height + LEGEND_GAP.roundToPx()
            layout(room, top + picker.height) {
                legend?.placeRelative(0, 0)
                picker.placeRelative(0, top)
            }
        }
    }
}

@Composable
private fun Ranges(
    range: MacroRange,
    onRange: (MacroRange) -> Unit,
) {
    val strings = strings()
    InkSegmented(
        options = MacroRange.entries.map { it.days to ProgressText.range(it, strings) },
        selected = range.days,
        testTagPrefix = "progress.range",
        onSelect = { picked -> onRange(MacroRange.entries.first { it.days == picked }) },
        modifier = Modifier.testTag("progress.range"),
        groupLabel = stringResource(R.string.progress_range),
        fitWords = true,
        spoken = { days -> ProgressText.rangeName(MacroRange.entries.first { it.days == days }, strings) },
    )
}

/** Not read: the chart's sentence says what there is to hear. */
@Composable
private fun Legend() =
    Row(
        Modifier.testTag("progress.legend").clearAndSetSemantics {},
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        LegendMark(stringResource(R.string.progress_scale), Ink.text3, 6, 6f)
        LegendMark(stringResource(R.string.progress_trend), LocalAccent.current, 14, 2.5f)
    }

@Composable
private fun LegendMark(
    words: String,
    color: InkColor,
    width: Int,
    height: Float,
) = Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
    Box(Modifier.size(width.dp, height.dp).background(color.resolve(), CircleShape))
    BasicText(words, style = captionStyle().copy(color = Ink.text3.resolve()))
}
