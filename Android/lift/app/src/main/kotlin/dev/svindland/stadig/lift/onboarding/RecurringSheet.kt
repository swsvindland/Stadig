package dev.svindland.stadig.lift.onboarding

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.InkSecondaryButton
import dev.svindland.stadig.design.InkSegmented
import dev.svindland.stadig.design.WeekdayChips
import dev.svindland.stadig.design.inkCard
import dev.svindland.stadig.design.rememberSheetClosing
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.spokenAs
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.shared.Bounds
import dev.svindland.stadig.lift.shared.OnboardingScreen
import dev.svindland.stadig.lift.shared.OnboardingText
import dev.svindland.stadig.lift.shared.RecurringAnswer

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
    ModalBottomSheet(
        onDismissRequest = { closing.dismissed(onDismiss) },
        sheetState = closing.state,
        containerColor = Ink.ground.resolve(),
    ) {
        Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) {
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
                    ActivityPicker(screen, item.activity, activityLabel) { edit { a -> a.copy(activity = it) } }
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
                        Stepper(
                            text = pluralStringResource(R.plurals.recurring_minutes, item.minutes, item.minutes),
                            bounds = screen.activityMinutes,
                            value = item.minutes,
                            tagPrefix = "recurring.minutes",
                            lowerLabel = stringResource(R.string.recurring_minutes_fewer),
                            higherLabel = stringResource(R.string.recurring_minutes_more),
                            onChange = { edit { a -> a.copy(minutes = it) } },
                        )
                        Stepper(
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

/** The activity: a row that opens a menu of every one Swift lists. */
@Composable
private fun ActivityPicker(
    screen: OnboardingScreen,
    picked: String,
    label: String,
    onPick: (String) -> Unit,
) {
    var open by remember { mutableStateOf(false) }
    Box(Modifier.fillMaxWidth()) {
        Row(
            Modifier
                .fillMaxWidth()
                .inkCard()
                .heightIn(min = 56.dp)
                .testTag("recurring.activity")
                .clickable(role = Role.DropdownList) { open = true }
                .padding(horizontal = 16.dp, vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.SpaceBetween,
        ) {
            BasicText(
                stringResource(R.string.recurring_activity),
                style = TextStyle(fontSize = 17.sp, color = Ink.text.resolve()),
            )
            BasicText(
                "$label ⌄",
                modifier = Modifier.padding(start = 12.dp),
                style =
                    TextStyle(
                        fontSize = 17.sp,
                        color =
                            dev.svindland.stadig.design.LocalAccent.current
                                .resolve(),
                        textAlign = TextAlign.End,
                    ),
            )
        }
        DropdownMenu(expanded = open, onDismissRequest = { open = false }, containerColor = Ink.surface.resolve()) {
            for (option in screen.activities) {
                DropdownMenuItem(
                    text = {
                        BasicText(
                            option.label,
                            style =
                                TextStyle(
                                    fontSize = 17.sp,
                                    fontWeight = if (option.id == picked) FontWeight.Bold else FontWeight.Normal,
                                    color = Ink.text.resolve(),
                                ),
                        )
                    },
                    onClick = {
                        onPick(option.id)
                        open = false
                    },
                    modifier = Modifier.testTag("recurring.activity${OnboardingText.identifierSuffix(option.id)}"),
                )
            }
        }
    }
}

/**
 * A value and a pair of buttons that move it a step within [bounds], Swift's range and step; each is dimmed at its end.
 * Stepping is view logic, like a slider's: Swift snaps and clamps what is saved.
 */
@Composable
private fun Stepper(
    text: String,
    bounds: Bounds,
    value: Int,
    tagPrefix: String,
    lowerLabel: String,
    higherLabel: String,
    onChange: (Int) -> Unit,
) {
    Row(
        Modifier.fillMaxWidth().heightIn(min = 52.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        BasicText(
            text,
            modifier = Modifier.weight(1f).semantics { liveRegion = LiveRegionMode.Polite },
            style = TextStyle(fontSize = 17.sp, color = Ink.text.resolve()),
        )
        StepButton("−", lowerLabel, text, "$tagPrefix.down", value > bounds.lower) {
            onChange(
                maxOf(
                    bounds.lower,
                    value - bounds.step,
                ),
            )
        }
        StepButton("+", higherLabel, text, "$tagPrefix.up", value < bounds.upper) {
            onChange(
                minOf(
                    bounds.upper,
                    value + bounds.step,
                ),
            )
        }
    }
}

@Composable
private fun StepButton(
    symbol: String,
    description: String,
    current: String,
    testTag: String,
    enabled: Boolean,
    onClick: () -> Unit,
) {
    Box(
        Modifier
            .size(48.dp)
            .alpha(if (enabled) 1f else 0.4f)
            .clip(CircleShape)
            .background(Ink.raised.resolve())
            .testTag(testTag)
            .clickable(enabled = enabled, role = Role.Button, onClick = onClick)
            .spokenAs(description) { stateDescription = current },
        contentAlignment = Alignment.Center,
    ) {
        BasicText(
            symbol,
            style =
                TextStyle(
                    fontSize = 24.sp,
                    fontWeight = FontWeight.Medium,
                    color = Ink.text.resolve(),
                    textAlign = TextAlign.Center,
                ),
        )
    }
}
