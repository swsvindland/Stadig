package dev.svindland.stadig.macro.log

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.dayNumber
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.spokenAs
import dev.svindland.stadig.macro.longDate
import dev.svindland.stadig.macro.shared.LogText
import dev.svindland.stadig.macro.shared.MacroLogStrip
import dev.svindland.stadig.macro.shared.MacroStripDay
import java.time.LocalDate
import java.time.format.TextStyle as DayStyle

private val DAY_SHAPE = RoundedCornerShape(12.dp)

/** Half the gap between two days, which is each one's to press too. */
private val HALF_GAP = 2.dp

/** The most a day's letter and date grow: past it they would outgrow their seventh of the width, and a reader hears the day in full. */
private const val LARGEST_DAY_SCALE = 1.35f

/**
 * Five days back, today and tomorrow: a tap each, with a dot on a day with food. The day [shown] is on a card with a line around it;
 * today's date is in the accent when another day is.
 */
@Composable
internal fun WeekStrip(
    strip: MacroLogStrip,
    shown: String,
    format: LogFormat,
    onChoose: (String) -> Unit,
    modifier: Modifier = Modifier,
) {
    Row(modifier.fillMaxWidth()) {
        for (day in strip.days) {
            StripDay(day, day.day == shown, day.day == strip.today, format, { onChoose(day.day) }, Modifier.weight(1f))
        }
    }
}

@Composable
private fun StripDay(
    day: MacroStripDay,
    shown: Boolean,
    today: Boolean,
    format: LogFormat,
    onChoose: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val date = remember(day.day) { LocalDate.parse(day.day) }
    val spoken =
        remember(day, format) { LogText.spokenDay(longDate(day.day, format.words), day.logged, format.strings) }
    val card =
        if (shown) {
            Modifier.background(Ink.surface.resolve(), DAY_SHAPE).border(1.5.dp, Ink.text.resolve(), DAY_SHAPE)
        } else {
            Modifier
        }
    val number =
        when {
            shown -> Ink.text
            today -> Ink.words(LocalAccent.current)
            else -> Ink.text2
        }
    Column(
        modifier
            .testTag("log.day")
            .selectable(selected = shown, role = Role.Button, onClick = onChoose)
            .spokenAs(spoken)
            .padding(horizontal = HALF_GAP)
            .then(card)
            .padding(vertical = 6.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(5.dp),
    ) {
        Line(
            date.dayOfWeek.getDisplayName(DayStyle.NARROW, format.words),
            11f,
            FontWeight.SemiBold,
            Ink.text3.resolve(),
        )
        Line(dayNumber(date, format.words), 15f, FontWeight.Bold, number.resolve())
        val dot = if (day.logged) LocalAccent.current.resolve() else Color.Transparent
        Box(Modifier.size(8.dp).background(dot, CircleShape))
    }
}

/** One of a day's two lines. */
@Composable
private fun Line(
    text: String,
    size: Float,
    weight: FontWeight,
    color: Color,
) {
    val density = LocalDensity.current
    val scaled = with(density) { (size * minOf(fontScale, LARGEST_DAY_SCALE)).dp.toSp() }
    BasicText(
        text,
        style = TextStyle(fontSize = scaled, fontWeight = weight, fontFeatureSettings = "tnum", color = color),
        maxLines = 1,
    )
}
