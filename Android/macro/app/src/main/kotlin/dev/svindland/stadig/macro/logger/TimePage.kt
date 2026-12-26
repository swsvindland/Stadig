package dev.svindland.stadig.macro.logger

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.TimePicker
import androidx.compose.material3.TimePickerLayoutType
import androidx.compose.material3.TimePickerState
import androidx.compose.material3.rememberTimePickerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.design.InkSmallButton
import dev.svindland.stadig.design.SheetHeading
import dev.svindland.stadig.design.clockColors
import dev.svindland.stadig.design.clockHas24Hours
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.shared.LoggerText
import dev.svindland.stadig.macro.shared.MacroLoggerScreen
import java.time.Instant
import java.time.ZoneId

/** The clock of [TimePage], on [millis] as it comes up: it stays where it's been put as that goes by. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun rememberLoggerClock(millis: Long): TimePickerState {
    val at = remember { Instant.ofEpochMilli(millis).atZone(ZoneId.systemDefault()) }
    return rememberTimePickerState(at.hour, at.minute, clockHas24Hours())
}

/**
 * Any time of the day on screen, on a clock. Over it the times this person usually eats at, today's up to now, a tap each: lunch at 12:30
 * without winding the clock back from nine in the evening.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun TimePage(
    screen: MacroLoggerScreen,
    clock: TimePickerState,
    format: LoggerFormat,
    onTime: (Long) -> Unit,
) = Column(
    Modifier.verticalScroll(rememberScrollState()).padding(horizontal = 16.dp).padding(bottom = 12.dp),
    verticalArrangement = Arrangement.spacedBy(12.dp),
) {
    SheetHeading(stringResource(R.string.logger_logging), LoggerText.eatenAt(screen.day, format.strings, format.clock))
    if (screen.usualTimes.isNotEmpty()) {
        FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            for (millis in screen.usualTimes) {
                InkSmallButton(format.clock.time(millis), "timePicker.usual", onClick = { onTime(millis) })
            }
        }
    }
    Box(Modifier.fillMaxWidth(), Alignment.Center) {
        // Upright whichever way the phone is: the sheet is no wider for that.
        TimePicker(
            clock,
            Modifier.testTag("timePicker.clock"),
            colors = clockColors(),
            layoutType = TimePickerLayoutType.Vertical,
        )
    }
}
