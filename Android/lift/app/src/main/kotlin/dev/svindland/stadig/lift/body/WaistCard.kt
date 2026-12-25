package dev.svindland.stadig.lift.body

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.ScaleLabels
import dev.svindland.stadig.design.TrendLine
import dev.svindland.stadig.design.TrendMark
import dev.svindland.stadig.design.TrendPoint
import dev.svindland.stadig.design.inkCard
import dev.svindland.stadig.design.numberLocale
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.lift.dayPatterns
import dev.svindland.stadig.lift.plan.Caption
import dev.svindland.stadig.lift.plan.CardTitle
import dev.svindland.stadig.lift.session.Measure
import dev.svindland.stadig.lift.shared.BodyText
import dev.svindland.stadig.lift.shared.DayText
import dev.svindland.stadig.lift.shared.WaistTrendView
import dev.svindland.stadig.lift.shared.formatNumber
import java.time.LocalDate
import java.time.temporal.ChronoUnit
import dev.svindland.stadig.lift.shared.R as SharedR

/** The waist over the weeks: the latest large, its line from the first check-in, and a sentence on how fast it's moving. */
@Composable
internal fun WaistCard(
    trend: WaistTrendView,
    unit: String,
) {
    val strings = strings()
    val locale = numberLocale()
    Column(
        Modifier
            .fillMaxWidth()
            .inkCard()
            .padding(16.dp)
            .testTag("body.waist"),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        FlowRow(
            Modifier.fillMaxWidth().semantics(mergeDescendants = true) {},
            horizontalArrangement = Arrangement.SpaceBetween,
        ) {
            FlowRow(Modifier.alignByBaseline(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                CardTitle(stringResource(SharedR.string.body_waist), Modifier.alignByBaseline())
                Caption(BodyText.weeks(trend.weeks, strings), Modifier.alignByBaseline())
            }
            val latest = formatNumber(trend.points.last().value, 1, locale)
            val symbol = stringResource(BodyText.lengthSymbol(unit))
            Measure(latest, symbol, LATEST, FontWeight.Bold, Modifier.alignByBaseline())
        }
        // Swift sends no marks where the readings make no scale to draw them on. The number and the sentence say it all the same.
        if (trend.marks.isNotEmpty()) Line(trend, unit)
        Sentence(trend, unit)
    }
}

private const val LATEST = 30

@Composable
private fun Line(
    trend: WaistTrendView,
    unit: String,
) {
    val strings = strings()
    val locale = numberLocale()
    val points = remember(trend) { trend.places() }
    val marks =
        remember(trend, locale) {
            trend.marks.zip(
                BodyText.marks(trend.marks, locale),
            ) { mark, written -> TrendMark(trend.height(mark), written) }
        }
    TrendLine(
        points,
        name = stringResource(SharedR.string.body_waist_over, BodyText.weeks(trend.weeks, strings)),
        modifier = Modifier.testTag("body.waistLine"),
        value = BodyText.waistFromTo(trend, unit, strings, locale),
        marks = marks,
        startDot = true,
    ) {
        val patterns = dayPatterns()
        val first = DayText.dayAndMonth(trend.points.first().day, patterns, textLocale())
        val last = DayText.dayAndMonth(trend.points.last().day, patterns, textLocale())
        val today = stringResource(SharedR.string.body_waist_ends_today)
        // Clear of the last dot, which is at the foot of the line when the waist is at its smallest.
        ScaleLabels(listOf(first, if (trend.endsToday) today else last), Modifier.padding(top = 8.dp)) { it.toFloat() }
    }
}

/** Where each reading is: by its day along the line, and by its size between the ends of the scale. */
private fun WaistTrendView.places(): List<TrendPoint> {
    val days = points.map { LocalDate.parse(it.day) }
    val all = ChronoUnit.DAYS.between(days.first(), days.last()).coerceAtLeast(1)
    return points.zip(days) { point, day ->
        TrendPoint(ChronoUnit.DAYS.between(days.first(), day).toFloat() / all, height(point.value))
    }
}

private fun WaistTrendView.height(value: Double): Float =
    if (high > low) ((value - low) / (high - low)).toFloat() else 0.5f

/** "Down 3.5 cm in 12 weeks, about 0.3 a week." */
@Composable
private fun Sentence(
    trend: WaistTrendView,
    unit: String,
) {
    val strings = strings()
    val locale = numberLocale()
    val strong = SpanStyle(fontWeight = FontWeight.SemiBold, color = Ink.text.resolve())
    BasicText(
        buildAnnotatedString {
            withStyle(strong) { append(BodyText.waistMoved(trend, unit, strings, locale)) }
            BodyText.waistRate(trend, strings, locale)?.let { append(" $it") }
        },
        modifier = Modifier.padding(top = 2.dp).testTag("body.waistSentence"),
        style = TextStyle(fontSize = 15.sp, lineHeight = 20.sp, color = Ink.text2.resolve()),
    )
}
