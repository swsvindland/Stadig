package dev.svindland.stadig.design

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
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.BasicAlertDialog
import androidx.compose.material3.DatePicker
import androidx.compose.material3.DatePickerDefaults
import androidx.compose.material3.DatePickerState
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.SelectableDates
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TimePicker
import androidx.compose.material3.TimePickerColors
import androidx.compose.material3.TimePickerDefaults
import androidx.compose.material3.TimePickerLayoutType
import androidx.compose.material3.rememberTimePickerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.listSaver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.DialogProperties
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZonedDateTime
import java.time.temporal.ChronoUnit
import java.util.Locale
import java.util.concurrent.TimeUnit

/** What Material draws a calendar and a clock in, whatever the room. */
private val PICKER_WIDTH = 360.dp

/** A day as Swift writes it, "2026-12-16", as the calendar has it: midnight of it in UTC. */
private fun String.toCalendar(): Long = TimeUnit.DAYS.toMillis(LocalDate.parse(this).toEpochDay())

private fun Long.toDay(): LocalDate = LocalDate.ofEpochDay(Math.floorDiv(this, TimeUnit.DAYS.toMillis(1)))

/** What a picker's two buttons say, in the app's own words: Cancel and OK. */
data class PickerWords(
    val cancel: String,
    val ok: String,
)

/**
 * A day to pick: the row says it as the app writes it ([written]), and a tap opens the calendar. Days are as Swift writes them,
 * "2026-12-16", and the calendar offers those from [first] to [last], in [locale]'s language.
 */
@Composable
fun DayRow(
    label: String,
    day: String,
    written: String,
    tag: String,
    words: PickerWords,
    locale: Locale = textLocale(),
    first: String? = null,
    last: String? = null,
    enabled: Boolean = true,
    onPick: (String) -> Unit,
) {
    var open by rememberSaveable { mutableStateOf(false) }
    ValueRow(label, written, tag, enabled = enabled) { open = true }
    if (open) {
        DayPicker(label, day, tag, words, locale, first, last, onClose = { open = false }) {
            open = false
            onPick(it)
        }
    }
}

/** Where a [MomentRow] is: its calendar, and then its clock. */
private enum class MomentStep { Calendar, Clock }

/**
 * A moment to pick, up to [latest] if there's an end to it: the row says it as the app writes it ([written]), and a tap opens the calendar
 * and then the clock, in [zone]. Nothing changes until both are picked, and what is after [latest] is Swift's to bring back.
 */
@Composable
fun MomentRow(
    label: String,
    millis: Long,
    written: String,
    zone: ZoneId,
    tag: String,
    words: PickerWords,
    locale: Locale = textLocale(),
    latest: Long? = null,
    enabled: Boolean = true,
    onPick: (Long) -> Unit,
) = MomentUpTo({ latest }, label, millis, written, zone, tag, words, locale, enabled, onPick)

/** The same up to now, which is what [clock] says as the calendar opens: on a sheet that's open past midnight that's another day. */
@Composable
fun MomentRow(
    label: String,
    millis: Long,
    written: String,
    zone: ZoneId,
    tag: String,
    words: PickerWords,
    clock: () -> Long,
    locale: Locale = textLocale(),
    enabled: Boolean = true,
    onPick: (Long) -> Unit,
) = MomentUpTo(clock, label, millis, written, zone, tag, words, locale, enabled, onPick)

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun MomentUpTo(
    end: () -> Long?,
    label: String,
    millis: Long,
    written: String,
    zone: ZoneId,
    tag: String,
    words: PickerWords,
    locale: Locale,
    enabled: Boolean,
    onPick: (Long) -> Unit,
) {
    var step by rememberSaveable { mutableStateOf<MomentStep?>(null) }
    // What the calendar was left on, for the clock.
    var day by rememberSaveable { mutableStateOf("") }
    val now = remember(millis, zone) { Instant.ofEpochMilli(millis).atZone(zone) }
    ValueRow(label, written, tag, enabled = enabled) { step = MomentStep.Calendar }
    when (step) {
        MomentStep.Calendar -> {
            val last =
                remember(end, zone) {
                    end()?.let {
                        Instant
                            .ofEpochMilli(it)
                            .atZone(zone)
                            .toLocalDate()
                            .toString()
                    }
                }
            DayPicker(label, now.toLocalDate().toString(), tag, words, locale, last = last, onClose = { step = null }) {
                day = it
                step = MomentStep.Clock
            }
        }

        MomentStep.Clock -> {
            val clock = rememberTimePickerState(now.hour, now.minute, clockHas24Hours())
            PickerDialog(label, "$tag.clock", tag, words, onClose = { step = null }, onOk = {
                step = null
                onPick(momentAt(day, clock.hour, clock.minute, zone, was = millis))
            }) {
                // Upright whichever way the phone is: the dialog is as wide as this one.
                TimePicker(
                    clock,
                    Modifier.padding(top = 16.dp),
                    colors = clockColors(),
                    layoutType = TimePickerLayoutType.Vertical,
                )
            }
        }

        null -> {}
    }
}

/**
 * The moment a clock in [zone] showed that time on that [day]. One the clocks went past in spring is as much later. In the hour they show
 * twice in autumn it's in the one that [was] is in, and the very minute it was in is [was] itself: with its seconds, which the pickers
 * don't show, OK with nothing picked would be another time.
 */
internal fun momentAt(
    day: String,
    hour: Int,
    minute: Int,
    zone: ZoneId,
    was: Long,
): Long {
    val before = Instant.ofEpochMilli(was).atZone(zone)
    val picked = LocalDate.parse(day).atTime(hour, minute)
    if (picked == before.toLocalDateTime().truncatedTo(ChronoUnit.MINUTES)) return was
    return ZonedDateTime.ofLocal(picked, zone, before.offset).toInstant().toEpochMilli()
}

/** The clock in the page's own colours. Material fills what's picked with a violet and a pink the palette doesn't have. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun clockColors(): TimePickerColors {
    val accent = LocalAccent.current.resolve()
    val onAccent = MaterialTheme.colorScheme.onPrimary
    val raised = Ink.raised.resolve()
    val text = Ink.text.resolve()
    return TimePickerDefaults.colors(
        clockDialColor = raised,
        clockDialUnselectedContentColor = text,
        clockDialSelectedContentColor = onAccent,
        selectorColor = accent,
        periodSelectorBorderColor = Ink.hairline.resolve(),
        periodSelectorSelectedContainerColor = accent,
        periodSelectorSelectedContentColor = onAccent,
        periodSelectorUnselectedContentColor = text,
        timeSelectorSelectedContainerColor = accent,
        timeSelectorSelectedContentColor = onAccent,
        timeSelectorUnselectedContainerColor = raised,
        timeSelectorUnselectedContentColor = text,
    )
}

/** The calendar, on [day]'s month, under a [title] that says what the day is for. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun DayPicker(
    title: String,
    day: String,
    tag: String,
    words: PickerWords,
    locale: Locale = textLocale(),
    first: String? = null,
    last: String? = null,
    onClose: () -> Unit,
    onPick: (String) -> Unit,
) {
    val offered = remember { Offered() }
    offered.first = first?.toCalendar()
    offered.last = last?.toCalendar()
    val state =
        rememberSaveable(saver = calendarSaver(locale, offered)) {
            val picked = day.toCalendar()
            DatePickerState(locale, picked, picked, selectableDates = offered)
        }
    val picked = state.selectedDateMillis
    PickerDialog(
        title,
        "$tag.calendar",
        tag,
        words,
        onClose,
        onOk = { if (picked != null) onPick(picked.toDay().toString()) },
        enabled = picked != null,
    ) {
        // The month and its days, as iOS's: the row behind says which is picked, and a day is quicker tapped than typed.
        //
        // A day begins while it's open, and is offered. Material asks once whether each day is, so it's drawn anew; what's picked stays.
        key(first, last) {
            DatePicker(
                state,
                title = null,
                headline = null,
                showModeToggle = false,
                colors = DatePickerDefaults.colors(containerColor = Ink.surface.resolve()),
            )
        }
    }
}

/** The days from [first] to [last], both offered; no end where there's none. The calendar keeps it, and the days move under it. */
@OptIn(ExperimentalMaterial3Api::class)
private class Offered : SelectableDates {
    var first: Long? = null
    var last: Long? = null

    override fun isSelectableDate(utcTimeMillis: Long) =
        utcTimeMillis >= (first ?: Long.MIN_VALUE) && utcTimeMillis <= (last ?: Long.MAX_VALUE)

    override fun isSelectableYear(year: Int) =
        year >= (first?.toDay()?.year ?: Int.MIN_VALUE) && year <= (last?.toDay()?.year ?: Int.MAX_VALUE)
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
 * A calendar or a clock over a sheet, with [title] over it, which says what it's for, and Cancel and OK. Material draws either
 * [PICKER_WIDTH] wide, and cuts it off where there's less (a small phone, or a large display size): there it's drawn smaller, and whole.
 * What is taller than the window scrolls over the buttons.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun PickerDialog(
    title: String,
    dialogTag: String,
    tag: String,
    words: PickerWords,
    onClose: () -> Unit,
    onOk: () -> Unit,
    enabled: Boolean = true,
    picker: @Composable () -> Unit,
) {
    CoversThePage()
    BasicAlertDialog(onDismissRequest = onClose, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        BoxWithConstraints(Modifier.padding(8.dp), contentAlignment = Alignment.Center) {
            val density = LocalDensity.current
            val fit = minOf(1f, maxWidth / PICKER_WIDTH)
            CompositionLocalProvider(LocalDensity provides Density(density.density * fit, density.fontScale)) {
                Column(
                    Modifier
                        .width(PICKER_WIDTH)
                        .testTag(dialogTag)
                        // A moment's clock comes up where its calendar was, one OK over the other.
                        .ignoringSecondTap(dialogTag)
                        .tellsOfEnter()
                        .clip(RoundedCornerShape(28.dp))
                        .background(Ink.surface.resolve())
                        .padding(vertical = 8.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                ) {
                    Column(
                        Modifier.weight(1f, fill = false).verticalScroll(rememberScrollState()),
                        horizontalAlignment = Alignment.CenterHorizontally,
                    ) {
                        BasicText(
                            title,
                            Modifier
                                .fillMaxWidth()
                                .padding(start = 24.dp, top = 12.dp, end = 24.dp)
                                .semantics { heading() },
                            style =
                                TextStyle(
                                    fontSize = 17.sp,
                                    fontWeight = FontWeight.SemiBold,
                                    color = Ink.text.resolve(),
                                ),
                        )
                        picker()
                    }
                    Row(
                        Modifier.fillMaxWidth().padding(horizontal = 12.dp),
                        horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.End),
                    ) {
                        TextButton(onClose, Modifier.testTag("$tag.cancel")) {
                            Text(words.cancel)
                        }
                        TextButton(onOk, Modifier.testTag("$tag.ok"), enabled = enabled) {
                            Text(words.ok)
                        }
                    }
                }
            }
        }
    }
}
