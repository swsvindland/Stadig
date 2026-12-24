package dev.svindland.stadig.lift.sheets

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.BasicAlertDialog
import androidx.compose.material3.DatePicker
import androidx.compose.material3.DatePickerDefaults
import androidx.compose.material3.DatePickerState
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.SelectableDates
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.listSaver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.DialogProperties
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.shared.DayText
import java.time.LocalDate
import java.util.Locale
import java.util.concurrent.TimeUnit
import dev.svindland.stadig.lift.shared.R as SharedR

/** What Material draws a calendar and a clock in, whatever the room. */
private val PICKER_WIDTH = 360.dp

/** A day as Swift writes it, "2026-12-16", as the calendar has it: midnight of it in UTC. */
private fun String.toCalendar(): Long = TimeUnit.DAYS.toMillis(LocalDate.parse(this).toEpochDay())

private fun Long.toDay(): LocalDate = LocalDate.ofEpochDay(Math.floorDiv(this, TimeUnit.DAYS.toMillis(1)))

/**
 * A day to pick: the row says it, and a tap opens the calendar. Days are as Swift writes them, "2026-12-16", and the calendar offers
 * those from [first] to [last].
 */
@Composable
internal fun DayRow(
    label: String,
    day: String,
    tag: String,
    first: String? = null,
    last: String? = null,
    onPick: (String) -> Unit,
) {
    var open by rememberSaveable { mutableStateOf(false) }
    ValueRow(label, DayText.date(day, textLocale()), tag) { open = true }
    if (open) {
        DayPicker(day, tag, first, last, onClose = { open = false }) {
            open = false
            onPick(it)
        }
    }
}

/** The calendar, on [day]'s month. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun DayPicker(
    day: String,
    tag: String,
    first: String?,
    last: String?,
    onClose: () -> Unit,
    onPick: (String) -> Unit,
) {
    val offered = Offered(first?.toCalendar(), last?.toCalendar())
    val locale = textLocale()
    val state =
        rememberSaveable(saver = calendarSaver(locale, offered)) {
            val picked = day.toCalendar()
            DatePickerState(locale, picked, picked, selectableDates = offered)
        }
    val picked = state.selectedDateMillis
    PickerDialog(
        "$tag.calendar",
        tag,
        onClose,
        onOk = { if (picked != null) onPick(picked.toDay().toString()) },
        enabled = picked != null,
    ) {
        // The month and its days, as iOS's: the row behind says which is picked, and a day is quicker tapped than typed.
        DatePicker(
            state,
            title = null,
            headline = null,
            showModeToggle = false,
            colors = DatePickerDefaults.colors(containerColor = Ink.surface.resolve()),
        )
    }
}

/** The days from [first] to [last], both offered; no end where there's none. */
@OptIn(ExperimentalMaterial3Api::class)
private data class Offered(
    val first: Long?,
    val last: Long?,
) : SelectableDates {
    override fun isSelectableDate(utcTimeMillis: Long) =
        (first == null || utcTimeMillis >= first) && (last == null || utcTimeMillis <= last)

    override fun isSelectableYear(year: Int) =
        (first == null || year >= first.toDay().year) && (last == null || year <= last.toDay().year)
}

/** Keeps the day picked and the month on show through a recreate. Material's own does too, and takes the device's language with it. */
@OptIn(ExperimentalMaterial3Api::class)
private fun calendarSaver(
    locale: Locale,
    offered: Offered,
) = listSaver<DatePickerState, Long?>(
    save = { listOf(it.selectedDateMillis, it.displayedMonthMillis) },
    restore = { (picked, month) -> DatePickerState(locale, picked, month, selectableDates = offered) },
)

/**
 * A calendar or a clock over a sheet, with Cancel and OK. Material draws either [PICKER_WIDTH] wide, and cuts it off where there's less
 * (a small phone, or a large display size): there it's drawn smaller, and whole. What is taller than the window scrolls over the buttons.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun PickerDialog(
    dialogTag: String,
    tag: String,
    onClose: () -> Unit,
    onOk: () -> Unit,
    enabled: Boolean = true,
    picker: @Composable () -> Unit,
) {
    BasicAlertDialog(onDismissRequest = onClose, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        BoxWithConstraints(Modifier.padding(8.dp), contentAlignment = Alignment.Center) {
            val density = LocalDensity.current
            val fit = minOf(1f, maxWidth / PICKER_WIDTH)
            CompositionLocalProvider(LocalDensity provides Density(density.density * fit, density.fontScale)) {
                Column(
                    Modifier
                        .width(PICKER_WIDTH)
                        .testTag(dialogTag)
                        .clip(RoundedCornerShape(28.dp))
                        .background(Ink.surface.resolve())
                        .padding(vertical = 8.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                ) {
                    Column(
                        Modifier.weight(1f, fill = false).verticalScroll(rememberScrollState()),
                        horizontalAlignment = Alignment.CenterHorizontally,
                    ) { picker() }
                    Row(
                        Modifier.fillMaxWidth().padding(horizontal = 12.dp),
                        horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.End),
                    ) {
                        TextButton(onClose, Modifier.testTag("$tag.cancel")) {
                            Text(stringResource(SharedR.string.sheet_cancel))
                        }
                        TextButton(onOk, Modifier.testTag("$tag.ok"), enabled = enabled) {
                            Text(stringResource(R.string.picker_ok))
                        }
                    }
                }
            }
        }
    }
}
