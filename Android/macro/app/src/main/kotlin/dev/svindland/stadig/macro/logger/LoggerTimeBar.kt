package dev.svindland.stadig.macro.logger

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.spokenAs
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.shared.LoggerText
import dev.svindland.stadig.macro.shared.MacroLoggerScreen
import dev.svindland.stadig.macro.shared.MacroLoggerTimes

private val CHIP = RoundedCornerShape(17.dp)

/**
 * When what's added was eaten. Today that's now or a little while ago, on another day one of the times the person usually eats at, or
 * that day's name where there are none; and the clock, for any other time. The clock stays in sight beside chips that scroll: it's where
 * a time picked on it shows.
 */
@Composable
internal fun LoggerTimeBar(
    screen: MacroLoggerScreen,
    format: LoggerFormat,
    onNow: () -> Unit,
    onAgo: (Int) -> Unit,
    onTime: (Long) -> Unit,
    onClock: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val time = screen.time
    Row(
        modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        val times = if (screen.recent.isEmpty()) screen.usualTimes else emptyList()
        Row(
            Modifier.weight(1f).horizontalScroll(rememberScrollState()),
            horizontalArrangement = Arrangement.spacedBy(6.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            if (screen.recent.isNotEmpty()) {
                val now = stringResource(R.string.logger_now_chip)
                InkChip(now, on = time.kind == MacroLoggerTimes.NOW, tag = "logger.now", onClick = onNow)
                for (minutes in screen.recent) {
                    val on = time.kind == MacroLoggerTimes.AGO && time.minutes == minutes
                    val label = LoggerText.ago(minutes, format.strings, format.numbers)
                    InkChip(label, on, "logger.ago.$minutes") { onAgo(minutes) }
                }
            } else if (times.isEmpty()) {
                DayName(format.weekday(screen.day))
            }
            for (millis in times) {
                InkChip(
                    format.clock.time(millis),
                    on = !screen.clockShows && time.millis == millis,
                    "logger.usualTime",
                ) {
                    onTime(millis)
                }
            }
        }
        val shown = if (screen.clockShows) LoggerText.onTheClock(time, format.strings, format.clock) else null
        InkChip(
            shown,
            on = shown != null,
            "logger.pickTime",
            R.drawable.ic_clock,
            stringResource(R.string.logger_pick_time),
            onClock,
        )
    }
}

@Composable
private fun DayName(name: String) =
    BasicText(
        name,
        Modifier.padding(start = 4.dp),
        style =
            TextStyle(
                fontSize = 15.sp,
                lineHeight = 20.sp,
                fontWeight = FontWeight.SemiBold,
                color = Ink.text.resolve(),
            ),
    )

/** A choice as the design's chip: the raised grey, or the text's own colour when it's the one ([on]), which a reader is told too. */
@Composable
internal fun InkChip(
    label: String?,
    on: Boolean,
    tag: String,
    icon: Int? = null,
    spoken: String? = null,
    onClick: () -> Unit,
) {
    val color = if (on) Ink.ground else Ink.text2
    val words = if (spoken == null || label == null) spoken ?: label.orEmpty() else "$spoken, $label"
    Box(
        Modifier
            .heightIn(min = 48.dp)
            .testTag(tag)
            .clickable(role = Role.Button, onClick = onClick)
            .spokenAs(words) { selected = on },
        contentAlignment = Alignment.Center,
    ) {
        Row(
            Modifier
                .heightIn(min = 34.dp)
                .background((if (on) Ink.text else Ink.raised).resolve(), CHIP)
                .padding(horizontal = if (label == null) 8.dp else 12.dp, vertical = 4.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(5.dp),
        ) {
            if (icon != null) {
                Image(
                    painterResource(icon),
                    null,
                    Modifier.size(18.dp),
                    colorFilter = ColorFilter.tint(color.resolve()),
                )
            }
            if (label != null) {
                BasicText(
                    label,
                    style =
                        TextStyle(
                            fontSize = 13.sp,
                            lineHeight = 18.sp,
                            fontWeight = FontWeight.SemiBold,
                            color = color.resolve(),
                        ),
                )
            }
        }
    }
}
