package dev.svindland.stadig.lift.onboarding

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Covers
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.InkSecondaryButton
import dev.svindland.stadig.design.InkSegmented
import dev.svindland.stadig.design.LocalCovers
import dev.svindland.stadig.design.WeekdayChips
import dev.svindland.stadig.design.ignoringSecondTap
import dev.svindland.stadig.design.inkCard
import dev.svindland.stadig.design.rememberSheetClosing
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.tellsOfEnter
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.activities.activityMark
import dev.svindland.stadig.lift.shared.OnboardingScreen
import dev.svindland.stadig.lift.shared.OnboardingText
import dev.svindland.stadig.lift.shared.RecurringAnswer
import dev.svindland.stadig.lift.sheets.MenuRow
import dev.svindland.stadig.lift.sheets.SheetCard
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
@OptIn(ExperimentalMaterial3Api::class)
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
    val closing = rememberSheetClosing()
    val covers = remember { Covers() }
    ModalBottomSheet(
        onDismissRequest = { closing.dismissed(onDismiss) },
        sheetState = closing.state,
        sheetGesturesEnabled = closing.takesGestures,
        containerColor = Ink.ground.resolve(),
    ) {
        Column(
            Modifier.fillMaxWidth().ignoringSecondTap(covers.gone, fromTheFirst = false).tellsOfEnter(),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Column(Modifier.widthIn(max = 620.dp).fillMaxWidth()) {
                Box(Modifier.padding(horizontal = 16.dp)) {
                    TextAction(
                        stringResource(R.string.recurring_cancel),
                        "recurring.cancel",
                    ) { closing.close(onDismiss) }
                }
                Column(
                    Modifier
                        .weight(1f, fill = false)
                        .verticalScroll(rememberScrollState())
                        .padding(horizontal = 16.dp, vertical = 8.dp),
                    verticalArrangement = Arrangement.spacedBy(16.dp),
                ) {
                    Heading(
                        eyebrow =
                            stringResource(
                                if (isNew) R.string.recurring_eyebrow_new else R.string.recurring_eyebrow,
                            ),
                        title = if (isNew) stringResource(R.string.recurring_title_new) else activityLabel,
                    )
                    CompositionLocalProvider(LocalCovers provides covers) {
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
                                        weekdays =
                                            if (day in
                                                a.weekdays
                                            ) {
                                                a.weekdays - day
                                            } else {
                                                a.weekdays + day
                                            },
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
                            onClick = { closing.close(onRemove) },
                            destructive = true,
                        )
                    }
                }
                Box(Modifier.padding(horizontal = 16.dp, vertical = 12.dp)) {
                    InkButton(
                        stringResource(R.string.recurring_save),
                        enabled = item.weekdays.isNotEmpty(),
                        testTag = "recurring.save",
                        onClick = { closing.close { onSave(item) } },
                    )
                }
            }
        }
    }
}

@Composable
private fun TextAction(
    text: String,
    testTag: String,
    onClick: () -> Unit,
) {
    Box(
        Modifier
            .heightIn(min = 48.dp)
            .testTag(testTag)
            .clickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = 4.dp),
        contentAlignment = Alignment.CenterStart,
    ) {
        BasicText(
            text,
            style =
                TextStyle(
                    fontSize = 17.sp,
                    fontWeight = FontWeight.SemiBold,
                    color =
                        dev.svindland.stadig.design.LocalAccent.current
                            .resolve(),
                ),
        )
    }
}

@Composable
private fun Heading(
    eyebrow: String,
    title: String,
) {
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        BasicText(
            eyebrow.uppercase(),
            style =
                TextStyle(
                    fontSize = 12.sp,
                    fontWeight = FontWeight.SemiBold,
                    letterSpacing = 1.sp,
                    color = Ink.text3.resolve(),
                ),
        )
        BasicText(
            title,
            modifier = Modifier.semantics { contentDescription = title },
            style =
                TextStyle(
                    fontSize = 30.sp,
                    lineHeight = 34.sp,
                    fontWeight = FontWeight.Bold,
                    color = Ink.text.resolve(),
                ),
        )
        Caption(stringResource(R.string.recurring_detail))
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
