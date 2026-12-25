package dev.svindland.stadig.lift.onboarding

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.InkSecondaryButton
import dev.svindland.stadig.design.InkSegmented
import dev.svindland.stadig.design.MenuRow
import dev.svindland.stadig.design.PageSheet
import dev.svindland.stadig.design.SheetCard
import dev.svindland.stadig.design.SheetHeading
import dev.svindland.stadig.design.WeekdayChips
import dev.svindland.stadig.design.inkCard
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.activities.activityMark
import dev.svindland.stadig.lift.shared.OnboardingScreen
import dev.svindland.stadig.lift.shared.OnboardingText
import dev.svindland.stadig.lift.shared.RecurringAnswer
import dev.svindland.stadig.lift.sheets.StepperRow

/**
 * One recurring activity in a bottom sheet: which, on what days, at what time of day, for how long and how hard. It
 * edits its own copy of [start] and hands the result back on Save ([onSave]) or says to drop it ([onRemove], not for a
 * new one). The ranges are Swift's (`activityMinutes`, `intensity`) and Swift snaps whatever comes back. Save waits
 * for a day, as iOS's does.
 *
 * The buttons take the sheet down before they do anything: Save is where the step's Continue is, and the second tap of a double tap
 * would go on to the next step.
 */
@Composable
fun RecurringSheet(
    screen: OnboardingScreen,
    start: RecurringAnswer,
    isNew: Boolean,
    onSave: (RecurringAnswer) -> Unit,
    onRemove: () -> Unit,
    onDismiss: () -> Unit,
) {
    // Saved with the same parts as the step's open sheet, so a rotation or a font-size change keeps what was edited.
    var edited by rememberSaveable(stateSaver = EditingSaver) { mutableStateOf<RecurringAnswer?>(start) }
    val item = edited ?: start

    fun edit(change: (RecurringAnswer) -> RecurringAnswer) {
        edited = change(item)
    }
    val activityLabel = screen.activities.firstOrNull { it.id == item.activity }?.label ?: item.activity
    PageSheet(
        tag = "recurring.sheet",
        barLabel = stringResource(R.string.recurring_cancel),
        barTag = "recurring.cancel",
        onBar = onDismiss,
        onDismiss = onDismiss,
        foot = { close ->
            InkButton(
                stringResource(R.string.recurring_save),
                enabled = item.weekdays.isNotEmpty(),
                testTag = "recurring.save",
                onClick = { close { onSave(item) } },
            )
        },
    ) { close ->
        SheetHeading(
            eyebrow = stringResource(if (isNew) R.string.recurring_eyebrow_new else R.string.recurring_eyebrow),
            title = if (isNew) stringResource(R.string.recurring_title_new) else activityLabel,
            detail = stringResource(R.string.recurring_detail),
        )
        SheetCard(ofRows = true) {
            MenuRow(
                stringResource(R.string.recurring_activity),
                options = screen.activities.map { it.id to it.label },
                selected = item.activity,
                tag = "recurring.activity",
                optionTag = { "recurring.activity${OnboardingText.identifierSuffix(it)}" },
                mark = ::activityMark,
            ) { edit { a -> a.copy(activity = it) } }
        }
        Section(stringResource(R.string.recurring_days)) {
            val (short, full) = rememberWeekdayNames()
            WeekdayChips(
                labels = short,
                names = full,
                selected = item.weekdays.toSet(),
                testTagPrefix = "recurring.weekday",
                onToggle = { day ->
                    edit { a ->
                        a.copy(
                            weekdays = if (day in a.weekdays) a.weekdays - day else a.weekdays + day,
                        )
                    }
                },
            )
        }
        val time = stringResource(R.string.recurring_time_of_day)
        Section(time) {
            InkSegmented(
                options = screen.timesOfDay.map { it.id to it.label },
                selected = item.timeOfDay,
                testTagPrefix = "recurring.time",
                onSelect = { edit { a -> a.copy(timeOfDay = it) } },
                groupLabel = time,
            )
        }
        Column(
            Modifier.fillMaxWidth().inkCard().padding(horizontal = 16.dp, vertical = 8.dp),
            verticalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            StepperRow(
                text = pluralStringResource(R.plurals.recurring_minutes, item.minutes, item.minutes),
                bounds = screen.activityMinutes,
                value = item.minutes,
                tagPrefix = "recurring.minutes",
                lowerLabel = stringResource(R.string.recurring_minutes_fewer),
                higherLabel = stringResource(R.string.recurring_minutes_more),
                onChange = { edit { a -> a.copy(minutes = it) } },
            )
            StepperRow(
                text = stringResource(R.string.recurring_effort, item.intensity, screen.intensity.upper),
                bounds = screen.intensity,
                value = item.intensity,
                tagPrefix = "recurring.effort",
                lowerLabel = stringResource(R.string.recurring_effort_lower),
                higherLabel = stringResource(R.string.recurring_effort_higher),
                onChange = { edit { a -> a.copy(intensity = it) } },
            )
        }
        if (!isNew) {
            InkSecondaryButton(
                stringResource(R.string.recurring_remove),
                testTag = "recurring.remove",
                onClick = { close(onRemove) },
                destructive = true,
            )
        }
    }
}

@Composable
private fun Section(
    title: String,
    content: @Composable () -> Unit,
) {
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        BasicText(
            title.uppercase(),
            style =
                TextStyle(
                    fontSize = 12.sp,
                    fontWeight = FontWeight.SemiBold,
                    letterSpacing = 1.sp,
                    color = Ink.text3.resolve(),
                ),
        )
        content()
    }
}
