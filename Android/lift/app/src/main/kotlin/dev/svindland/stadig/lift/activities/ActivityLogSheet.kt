package dev.svindland.stadig.lift.activities

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.text.BasicText
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.MenuRow
import dev.svindland.stadig.design.NoteField
import dev.svindland.stadig.design.NumeralText
import dev.svindland.stadig.design.SheetCard
import dev.svindland.stadig.design.SheetHeading
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.session.SectionEyebrow
import dev.svindland.stadig.lift.shared.ActivityScreen
import dev.svindland.stadig.lift.shared.ActivityText
import dev.svindland.stadig.lift.shared.TodaySheetsViewModel
import dev.svindland.stadig.lift.sheets.MomentRow
import dev.svindland.stadig.lift.sheets.SheetSave
import dev.svindland.stadig.lift.sheets.StepperRow
import dev.svindland.stadig.lift.sheets.TodaySheetPage
import dev.svindland.stadig.lift.sheets.isEnding
import dev.svindland.stadig.lift.today.asSuffix
import kotlin.math.roundToInt
import dev.svindland.stadig.lift.shared.R as SharedR

private const val TAG = "logActivity"

/**
 * An activity outside the gym, for now, for a regular class or for a week that's being asked about: iOS's `ActivityLogSheet`. What it is
 * and when, how long and how hard; for a martial art the class, its rounds and when the person was spent; and a note. The ranges, what it
 * counts toward and the word for the effort are Swift's.
 */
@Composable
internal fun ActivityLogSheet(sheets: TodaySheetsViewModel) {
    val state = sheets.activity.collectAsStateWithLifecycle().value ?: return
    TodaySheetPage(
        state,
        TAG,
        onClose = sheets::close,
        onDismissProblem = sheets::dismissProblem,
        foot = { SheetSave(TAG, enabled = !state.isEnding, onSave = sheets::saveActivity) },
    ) { screen ->
        SheetHeading(
            eyebrow = stringResource(SharedR.string.activity_eyebrow),
            title = stringResource(SharedR.string.activity_title),
            detail = ActivityText.counts(screen.credits, strings()),
        )
        SheetCard(ofRows = true) { WhatAndWhen(screen, sheets, enabled = !state.isEnding) }
        SheetCard { Effort(screen, sheets) }
        if (screen.martialArt) SheetCard { MartialArtsClass(screen, sheets) }
        SheetCard {
            NoteField(
                screen.draft.note,
                stringResource(SharedR.string.activity_note),
                "$TAG.note",
                enabled = !state.isEnding,
            ) { note -> sheets.editActivity { it.copy(note = note) } }
        }
    }
}

@Composable
private fun WhatAndWhen(
    screen: ActivityScreen,
    sheets: TodaySheetsViewModel,
    enabled: Boolean,
) {
    val draft = screen.draft
    val zone by sheets.zone.collectAsStateWithLifecycle()
    MenuRow(
        stringResource(SharedR.string.activity_type),
        options = screen.activities.map { it.id to it.label },
        selected = draft.type,
        tag = "$TAG.activity",
        optionTag = { "$TAG.activity" + it.asSuffix() },
        mark = ::activityMark,
    ) { type -> sheets.editActivity { it.copy(type = type) } }
    MomentRow(
        stringResource(SharedR.string.activity_when),
        draft.startMillis,
        latest = screen.latestStartMillis,
        zone = zone,
        tag = "$TAG.when",
        enabled = enabled,
    ) { start -> sheets.editActivity { it.copy(startMillis = start) } }
    StepperRow(
        ActivityText.minutes(draft.minutes, strings()),
        bounds = screen.minutes,
        value = draft.minutes,
        tagPrefix = "$TAG.minutes",
        lowerLabel = stringResource(R.string.recurring_minutes_fewer),
        higherLabel = stringResource(R.string.recurring_minutes_more),
    ) { minutes -> sheets.editActivity { it.copy(minutes = minutes) } }
}

/** "8 of 10" and the word for it, which a screen reader reads in one, over a slider that says its number. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun ColumnScope.Effort(
    screen: ActivityScreen,
    sheets: TodaySheetsViewModel,
) {
    val strings = strings()
    val effort = screen.draft.intensity
    val quiet = TextStyle(fontSize = 15.sp, color = Ink.text2.resolve())
    val title = stringResource(SharedR.string.activity_effort)
    val spoken = ActivityText.effortSpoken(effort, strings)
    val accent = LocalAccent.current.resolve()
    val track = Ink.track.resolve()
    SectionEyebrow(title)
    // The word goes under the number where the two don't fit beside each other.
    FlowRow(
        Modifier.fillMaxWidth().testTag("$TAG.effortWords").semantics(mergeDescendants = true) {},
        horizontalArrangement = Arrangement.SpaceBetween,
        itemVerticalAlignment = Alignment.CenterVertically,
    ) {
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            NumeralText(effort.toString(), base = 30.sp, modifier = Modifier.alignByBaseline())
            BasicText(stringResource(SharedR.string.activity_effort_of), Modifier.alignByBaseline(), style = quiet)
        }
        BasicText(ActivityText.effort(screen.effort, strings), style = quiet.copy(fontWeight = FontWeight.SemiBold))
    }
    val range = screen.intensity
    Slider(
        value = effort.toFloat(),
        onValueChange = { moved ->
            val picked = moved.roundToInt()
            // A drag says where it is many times on its way from one to the next.
            if (picked != effort) sheets.editActivity { it.copy(intensity = picked) }
        },
        modifier =
            Modifier.fillMaxWidth().testTag("$TAG.effort").semantics {
                contentDescription = title
                stateDescription = spoken
            },
        valueRange = range.lower.toFloat()..range.upper.toFloat(),
        steps = (range.upper - range.lower) / range.step - 1,
        colors =
            SliderDefaults.colors(
                thumbColor = accent,
                activeTrackColor = accent,
                inactiveTrackColor = track,
                activeTickColor = Color.Transparent,
                inactiveTickColor = Color.Transparent,
            ),
    )
}

/** What the class was, its sparring rounds, and once there are any, the one that spent them. */
@Composable
private fun MartialArtsClass(
    screen: ActivityScreen,
    sheets: TodaySheetsViewModel,
) {
    val strings = strings()
    val draft = screen.draft
    SectionEyebrow(stringResource(SharedR.string.activity_class))
    MenuRow(
        stringResource(SharedR.string.activity_class_type),
        options = screen.classTypes.map { it.id to it.label },
        selected = draft.classType,
        tag = "$TAG.classType",
        optionTag = { "$TAG.classType" + it.asSuffix() },
    ) { type -> sheets.editActivity { it.copy(classType = type) } }
    StepperRow(
        ActivityText.rounds(draft.rounds, strings),
        bounds = screen.rounds,
        value = draft.rounds,
        tagPrefix = "$TAG.rounds",
        lowerLabel = stringResource(R.string.rounds_fewer),
        higherLabel = stringResource(R.string.rounds_more),
    ) { rounds -> sheets.editActivity { it.copy(rounds = rounds) } }
    if (screen.gassedAfter.isNotEmpty()) {
        MenuRow<Int?>(
            stringResource(SharedR.string.activity_gassed),
            options = (listOf(null) + screen.gassedAfter).map { it to ActivityText.gassed(it, strings) },
            selected = draft.gassed,
            tag = "$TAG.gassed",
            optionTag = { "$TAG.gassed" + (it ?: "Never") },
        ) { round -> sheets.editActivity { it.copy(gassed = round) } }
    }
}
