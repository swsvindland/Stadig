package dev.svindland.stadig.macro.log

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.material3.DatePicker
import androidx.compose.material3.DatePickerDefaults
import androidx.compose.material3.DatePickerState
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.saveable.listSaver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.PageSheet
import dev.svindland.stadig.design.inkCard
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.macro.PageHeading
import dev.svindland.stadig.macro.R
import kotlinx.coroutines.flow.first
import java.time.LocalDate
import java.util.Locale
import java.util.concurrent.TimeUnit

/** What Material draws a calendar in, whatever the room. */
private val CALENDAR_WIDTH = 360.dp

/** A day as Swift writes it, "2026-12-16", as the calendar has it: midnight of it in UTC. */
private fun String.toCalendar(): Long = TimeUnit.DAYS.toMillis(LocalDate.parse(this).toEpochDay())

private fun Long.toDay(): String = LocalDate.ofEpochDay(Math.floorDiv(this, TimeUnit.DAYS.toMillis(1))).toString()

/** Any day to go to, those ahead too, from the calendar of the month [day] is in. A pick closes it, and Cancel goes nowhere. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun DayChooser(
    day: String,
    onPick: (String) -> Unit,
    onClose: () -> Unit,
) {
    val locale = textLocale()
    PageSheet(
        tag = "log.dayChooser",
        barLabel = stringResource(R.string.log_cancel),
        barTag = "dayChooser.cancel",
        onBar = onClose,
        onDismiss = onClose,
        title = stringResource(R.string.log_choose_day),
    ) { close ->
        // Kept with what's picked in it: a pick is a day that isn't this one.
        var first by rememberSaveable { mutableLongStateOf(day.toCalendar()) }
        val state =
            rememberSaveable(saver = calendarSaver(locale)) { DatePickerState(locale, first, first) }
        // Open past midnight, [day] is another one. Until something is picked the calendar is of that, or the one before couldn't be.
        LaunchedEffect(day) {
            if (state.selectedDateMillis == first) {
                first = day.toCalendar()
                state.selectedDateMillis = first
            }
        }
        LaunchedEffect(state) {
            val picked = snapshotFlow { state.selectedDateMillis }.first { it != null && it != first }
            close { onPick(checkNotNull(picked).toDay()) }
        }
        PageHeading(
            stringResource(R.string.log_title),
            eyebrowTag = "dayChooser.eyebrow",
            stringResource(R.string.log_choose_day),
            Modifier.padding(horizontal = 4.dp),
        )
        Box(Modifier.fillMaxWidth().inkCard().padding(vertical = 8.dp), contentAlignment = Alignment.TopCenter) {
            Calendar(state)
        }
    }
}

/** Material draws a calendar [CALENDAR_WIDTH] wide and cuts it off where there's less: there it's drawn smaller, and whole. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun Calendar(state: DatePickerState) {
    BoxWithConstraints(contentAlignment = Alignment.TopCenter) {
        val density = LocalDensity.current
        val shrunk = minOf(1f, maxWidth / CALENDAR_WIDTH)
        CompositionLocalProvider(LocalDensity provides Density(density.density * shrunk, density.fontScale)) {
            DatePicker(
                state,
                Modifier.width(CALENDAR_WIDTH).testTag("log.datePicker"),
                // The page says what it's for, and a day is quicker tapped than typed.
                title = null,
                headline = null,
                showModeToggle = false,
                colors =
                    DatePickerDefaults.colors(
                        // The card's, whose round corners one of its own would cover.
                        containerColor = Color.Transparent,
                        selectedDayContainerColor = LocalAccent.current.resolve(),
                        selectedDayContentColor = MaterialTheme.colorScheme.onPrimary,
                        todayDateBorderColor = LocalAccent.current.resolve(),
                        todayContentColor = Ink.words(LocalAccent.current).resolve(),
                    ),
            )
        }
    }
}

/** Keeps the day picked and the month on show through a recreate. Material's own does too, and takes the device's language with it. */
@OptIn(ExperimentalMaterial3Api::class)
private fun calendarSaver(locale: Locale) =
    listSaver<DatePickerState, Long?>(
        save = { listOf(it.selectedDateMillis, it.displayedMonthMillis) },
        restore = { (picked, month) -> DatePickerState(locale, picked, month) },
    )
