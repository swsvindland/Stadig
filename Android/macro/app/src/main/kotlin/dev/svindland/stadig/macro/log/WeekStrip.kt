package dev.svindland.stadig.macro.log

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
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
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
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

/** The line around the day shown, and the least there is between it and the date. */
private val LINE = 1.5.dp
private val AIR = 1.5.dp

private val LETTER = TextStyle(fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
private val NUMBER = TextStyle(fontSize = 15.sp, fontWeight = FontWeight.Bold, fontFeatureSettings = "tnum")

/**
 * Five days back, today and tomorrow: a tap each, with a dot on a day with food. The day [shown] is on a card with a line around it;
 * today's date is in the accent when another day is.
 *
 * Its text grows with the font, as on iOS, for as long as the widest date is whole in its share of the width. Past that all of it
 * stays that size, and the day is over it in full.
 */
@Composable
internal fun WeekStrip(
    strip: MacroLogStrip,
    shown: String,
    format: LogFormat,
    onChoose: (String) -> Unit,
    modifier: Modifier = Modifier,
) {
    BoxWithConstraints(modifier.fillMaxWidth()) {
        val room = maxWidth / strip.days.size - (HALF_GAP + LINE + AIR) * 2
        val scale = scaleIn(room, strip, format)
        Row {
            for (day in strip.days) {
                StripDay(
                    day,
                    day.day == shown,
                    day.day == strip.today,
                    scale,
                    format,
                    { onChoose(day.day) },
                    Modifier.weight(1f),
                )
            }
        }
    }
}

private fun letter(
    day: MacroStripDay,
    format: LogFormat,
) = LocalDate.parse(day.day).dayOfWeek.getDisplayName(DayStyle.NARROW, format.words)

private fun number(
    day: MacroStripDay,
    format: LogFormat,
) = dayNumber(LocalDate.parse(day.day), format.words)

/** How much of its size each text of [strip] has for the widest to be whole in [room]. */
@Composable
private fun scaleIn(
    room: Dp,
    strip: MacroLogStrip,
    format: LogFormat,
): Float {
    val measurer = rememberTextMeasurer()
    val density = LocalDensity.current
    return remember(room, strip.days.map { it.day }, format, measurer, density) {
        val widest =
            strip.days.maxOf {
                maxOf(
                    measurer.measure(letter(it, format), LETTER).size.width,
                    measurer.measure(number(it, format), NUMBER).size.width,
                )
            }
        minOf(1f, with(density) { room.toPx() } / widest)
    }
}

@Composable
private fun StripDay(
    day: MacroStripDay,
    shown: Boolean,
    today: Boolean,
    scale: Float,
    format: LogFormat,
    onChoose: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val spoken =
        remember(day, format) { LogText.spokenDay(longDate(day.day, format.words), day.logged, format.strings) }
    val card =
        if (shown) {
            Modifier.background(Ink.surface.resolve(), DAY_SHAPE).border(LINE, Ink.text.resolve(), DAY_SHAPE)
        } else {
            Modifier
        }
    val color =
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
        Line(remember(day.day, format) { letter(day, format) }, LETTER, scale, Ink.text3.resolve())
        Line(remember(day.day, format) { number(day, format) }, NUMBER, scale, color.resolve())
        val dot = if (day.logged) LocalAccent.current.resolve() else Color.Transparent
        Box(Modifier.size(8.dp).background(dot, CircleShape))
    }
}

/** One of a day's two lines. */
@Composable
private fun Line(
    text: String,
    style: TextStyle,
    scale: Float,
    color: Color,
) {
    // By what it is on the screen: a phone's large sizes don't grow small text and large text alike.
    val size = with(LocalDensity.current) { (style.fontSize.toPx() * scale).toSp() }
    BasicText(text, style = style.copy(fontSize = size, color = color), maxLines = 1)
}
