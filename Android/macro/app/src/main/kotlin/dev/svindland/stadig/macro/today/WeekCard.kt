package dev.svindland.stadig.macro.today

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.text
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.STACKED_FONT_SCALE
import dev.svindland.stadig.design.dayNumber
import dev.svindland.stadig.design.inkCard
import dev.svindland.stadig.design.nameAndHint
import dev.svindland.stadig.design.numberLocale
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.spokenAs
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.macro.Measure
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.shared.MacroNumbers
import dev.svindland.stadig.macro.shared.MacroTimings
import dev.svindland.stadig.macro.shared.MacroTodayText
import dev.svindland.stadig.macro.shared.MacroTodayWeek
import dev.svindland.stadig.macro.shared.MacroWeekAverage
import dev.svindland.stadig.macro.shared.MacroWeekDay
import java.time.LocalDate
import java.time.format.TextStyle as DayStyle

private val CARD_INSET = 16.dp

/** Half the gap between two days. */
private val HALF_GAP = 4.dp

// A day's ruler, as iOS's `WeekDayRuler` draws it.
private val RULER_HEIGHT = 92.dp
private val RULER_RADIUS = 7.dp

/** The least of a day that has anything in it, so a small day still shows. */
private val SLIVER = 4.dp
private val LINE = 1.5.dp

/** How far a target's line stands out of its ruler at each side. */
private val LINE_OVERHANG = 3.dp

/** Food still to come is set back; what today has had so far is a little lighter than a day that's over. */
private const val AHEAD_ALPHA = 0.35f
private const val TODAY_ALPHA = 0.75f

/** The most a day's letter and date grow: past it they would outgrow their column, and a reader hears the day in full. */
private const val LARGEST_DAY_SCALE = 1.35f

/**
 * This week: each day as a standing ruler, Monday to Sunday, its calories against its own target (the line across it), today
 * outlined and food still to come set back, then the week's average day. A tap on a day opens it on the Log tab.
 */
@Composable
internal fun WeekCard(
    week: MacroTodayWeek,
    onOpenDay: (String) -> Unit,
    modifier: Modifier = Modifier,
) {
    val locale = numberLocale()
    val words = textLocale()
    val strings = strings()
    Column(
        modifier
            .fillMaxWidth()
            .testTag("today.thisWeek")
            .inkCard()
            .padding(vertical = CARD_INSET),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        val inset = Modifier.fillMaxWidth().padding(horizontal = CARD_INSET)
        Box(inset) {
            Title(stringResource(R.string.today_this_week), MacroTodayText.lineNote(week.line, strings, locale))
        }
        val hint = stringResource(R.string.today_week_day_hint)
        // Half the gap at each side of a day is its own to press too.
        Row(Modifier.fillMaxWidth().padding(horizontal = CARD_INSET - HALF_GAP)) {
            week.days.forEachIndexed { index, day ->
                val spoken =
                    remember(day, strings, words, locale) { MacroTodayText.day(day, strings, words, locale) }
                DayRuler(
                    day,
                    Modifier
                        .weight(1f)
                        .testTag("today.thisWeek.day.$index")
                        .clickable(role = Role.Button) { onOpenDay(day.day) }
                        .spokenAs(nameAndHint(spoken, hint))
                        .padding(horizontal = HALF_GAP),
                )
            }
        }
        week.average?.let {
            Box(inset.height(1.dp).background(Ink.hairline.resolve()))
            Box(inset) { Averages(it) }
        }
    }
}

/** The card's title with [detail] at its right, or whole under it where the two can't share a line. */
@Composable
private fun Title(
    title: String,
    detail: String?,
) {
    val name: @Composable (Modifier) -> Unit = {
        BasicText(
            title,
            modifier = it.semantics { heading() },
            style = TextStyle(fontSize = 16.sp, fontWeight = FontWeight.SemiBold, color = Ink.text.resolve()),
        )
    }
    if (detail == null) return name(Modifier)
    val note: @Composable (Modifier) -> Unit = {
        BasicText(
            detail,
            modifier = it,
            style = TextStyle(fontSize = 12.sp, lineHeight = 16.sp, color = Ink.text3.resolve()),
        )
    }
    if (LocalDensity.current.fontScale >= STACKED_FONT_SCALE) {
        Column {
            name(Modifier)
            note(Modifier)
        }
    } else {
        FlowRow(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            name(Modifier.padding(end = 8.dp).alignByBaseline())
            note(Modifier.alignByBaseline())
        }
    }
}

/** A day's ruler: what's eaten from the foot, what's still to come over it, the target's line, and the day's letter and date. */
@Composable
private fun DayRuler(
    day: MacroWeekDay,
    modifier: Modifier = Modifier,
) {
    val today = day.timing == MacroTimings.TODAY
    val accent = LocalAccent.current.resolve()
    val track = Ink.track.resolve()
    val line = Ink.text.resolve()
    Column(
        modifier,
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Canvas(Modifier.fillMaxWidth().height(RULER_HEIGHT)) {
            val radius = CornerRadius(RULER_RADIUS.toPx())
            val whole = Path().apply { addRoundRect(RoundRect(0f, 0f, size.width, size.height, radius)) }
            clipPath(whole) {
                drawRect(track)
                fill(day.totalShare, accent.copy(alpha = AHEAD_ALPHA), radius)
                fill(day.eatenShare, accent.copy(alpha = if (today) TODAY_ALPHA else 1f), radius)
            }
            val stroke = LINE.toPx()
            if (today) {
                drawRoundRect(
                    accent,
                    topLeft = Offset(stroke / 2, stroke / 2),
                    size = Size(size.width - stroke, size.height - stroke),
                    cornerRadius = CornerRadius(radius.x - stroke / 2),
                    style = Stroke(stroke),
                )
            }
            day.targetShare?.let { share ->
                val overhang = LINE_OVERHANG.toPx()
                drawRect(
                    line,
                    topLeft = Offset(-overhang, size.height * (1 - share.toFloat()) - stroke / 2),
                    size = Size(size.width + overhang * 2, stroke),
                )
            }
        }
        DayName(day.day, if (today) Ink.words(LocalAccent.current).resolve() else Ink.text3.resolve())
    }
}

/** [share] of the ruler from its foot, a sliver at the least; nothing for a share of none. */
private fun DrawScope.fill(
    share: Double,
    color: Color,
    radius: CornerRadius,
) {
    if (share <= 0) return
    val height = maxOf(SLIVER.toPx(), size.height * share.toFloat())
    drawRoundRect(color, Offset(0f, size.height - height), Size(size.width, height), radius)
}

/** A day's letter and its date. */
@Composable
private fun DayName(
    day: String,
    color: Color,
) {
    val words = textLocale()
    val date = remember(day) { LocalDate.parse(day) }
    val density = LocalDensity.current
    val scale = minOf(density.fontScale, LARGEST_DAY_SCALE)

    @Composable
    fun line(
        text: String,
        size: Float,
        weight: FontWeight,
    ) {
        val largest = with(density) { (size * scale).dp.toSp() }
        BasicText(
            text,
            style =
                TextStyle(fontSize = largest, fontWeight = weight, fontFeatureSettings = "tnum", color = color),
            maxLines = 1,
            autoSize = TextAutoSize.StepBased(minFontSize = largest * 0.7f, maxFontSize = largest),
        )
    }
    Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(1.dp)) {
        line(date.dayOfWeek.getDisplayName(DayStyle.NARROW, words), 11f, FontWeight.SemiBold)
        line(dayNumber(date, words), 13f, FontWeight.Bold)
    }
}

/** The week's average day: its calories, and protein against the same days' targets where there are some. */
@Composable
private fun Averages(average: MacroWeekAverage) {
    val locale = numberLocale()
    val strings = strings()
    val kcal: @Composable (Modifier) -> Unit = {
        Average(
            MacroNumbers.whole(average.kcal, locale),
            stringResource(R.string.today_week_kcal),
            MacroTodayText.averageNote(average, strings),
            it.testTag("today.thisWeek.kcal"),
        )
    }
    val protein: @Composable (Modifier) -> Unit = {
        average.proteinTarget?.let { target ->
            Average(
                MacroNumbers.whole(average.protein, locale),
                stringResource(R.string.today_week_protein),
                MacroTodayText.proteinNote(target, strings),
                it.testTag("today.thisWeek.protein"),
            )
        }
    }
    if (LocalDensity.current.fontScale >= STACKED_FONT_SCALE) {
        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            kcal(Modifier.fillMaxWidth())
            protein(Modifier.fillMaxWidth())
        }
    } else {
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            kcal(Modifier.weight(1f))
            protein(Modifier.weight(1f))
        }
    }
}

/** One average over what it's of, read as one. */
@Composable
private fun Average(
    value: String,
    unit: String,
    note: String,
    modifier: Modifier = Modifier,
) {
    Column(modifier.semantics(mergeDescendants = true) {}, verticalArrangement = Arrangement.spacedBy(3.dp)) {
        Measure(value, unit, base = 20f, weight = FontWeight.Bold)
        BasicText(note, style = TextStyle(fontSize = 12.sp, lineHeight = 16.sp, color = Ink.text3.resolve()))
    }
}
