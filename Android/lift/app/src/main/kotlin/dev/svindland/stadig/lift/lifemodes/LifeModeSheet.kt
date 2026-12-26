package dev.svindland.stadig.lift.lifemodes

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.CardRow
import dev.svindland.stadig.design.Footnote
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkSecondaryButton
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.Mark
import dev.svindland.stadig.design.NoteField
import dev.svindland.stadig.design.OpensMark
import dev.svindland.stadig.design.PickChip
import dev.svindland.stadig.design.RowDetail
import dev.svindland.stadig.design.SheetCard
import dev.svindland.stadig.design.SheetHeading
import dev.svindland.stadig.design.SwitchRow
import dev.svindland.stadig.design.rememberLeavingAField
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.lift.plan.Caption
import dev.svindland.stadig.lift.plan.RowCard
import dev.svindland.stadig.lift.plan.RowName
import dev.svindland.stadig.lift.session.Choices
import dev.svindland.stadig.lift.session.SectionEyebrow
import dev.svindland.stadig.lift.shared.CrunchView
import dev.svindland.stadig.lift.shared.InjuryDraftView
import dev.svindland.stadig.lift.shared.JointOption
import dev.svindland.stadig.lift.shared.LifeModeScreen
import dev.svindland.stadig.lift.shared.LifeModeText
import dev.svindland.stadig.lift.shared.TodaySheetsViewModel
import dev.svindland.stadig.lift.sheets.DayRow
import dev.svindland.stadig.lift.sheets.SheetSave
import dev.svindland.stadig.lift.sheets.TodaySheetPage
import dev.svindland.stadig.lift.sheets.isEnding
import dev.svindland.stadig.lift.sources.SourcesLink
import dev.svindland.stadig.lift.today.asSuffix
import dev.svindland.stadig.lift.today.stacksForLargeText
import dev.svindland.stadig.design.R as DesignR
import dev.svindland.stadig.lift.shared.R as SharedR

private const val TAG = "lifeMode"

/** From this font scale "Free per session"'s five are rows: across a phone they no longer fit on a line. */
private const val FIVE_ACROSS_ROWS_SCALE = 1.2f

/**
 * A vacation, crunch mode, an injury or an illness, new or as it was saved: iOS's `LifeModeEditor`. When it is, what the kind asks, and
 * for one that's saved the ways to end it. What can be picked, saved and ended is Swift's. The exercises an injury sets aside are a sheet
 * over this one ([InjuryExercisesSheet]).
 */
@Composable
internal fun LifeModeSheet(sheets: TodaySheetsViewModel) {
    val state = sheets.lifeMode.collectAsStateWithLifecycle().value ?: return
    // The list over the form says what couldn't be sent, and a screen reader would hear it of both.
    val listed = sheets.injuryList.collectAsStateWithLifecycle().value != null
    TodaySheetPage(
        if (listed) state.copy(problem = null) else state,
        TAG,
        onClose = sheets::close,
        onDismissProblem = sheets::dismissProblem,
        foot = { SheetSave(TAG, enabled = it.canSave && !state.isEnding, onSave = sheets::saveLifeMode) },
    ) { screen ->
        val strings = strings()
        val draft = screen.draft
        SheetHeading(
            eyebrow = LifeModeText.eyebrow(screen, strings),
            title = screen.title,
            detail = LifeModeText.purpose(draft.kind, strings),
        )
        Dates(screen, sheets, enabled = !state.isEnding)
        if (draft.kind == "vacation") Vacation()
        draft.crunch?.let { Crunch(screen, it, sheets) }
        draft.injury?.let { InjuryForm(screen, it, sheets, enabled = !state.isEnding) }
        draft.illness?.let { Illness(screen, it, sheets) }
        if (!screen.isNew) {
            // One that hasn't started has nothing to end: Delete calls it off.
            if (screen.canEnd) {
                InkSecondaryButton(
                    LifeModeText.end(draft.kind, strings),
                    testTag = "$TAG.endNow",
                    onClick = sheets::endLifeMode,
                    enabled = !state.isEnding,
                )
            }
            InkSecondaryButton(
                stringResource(SharedR.string.life_mode_delete),
                testTag = "$TAG.delete",
                onClick = sheets::deleteLifeMode,
                enabled = !state.isEnding,
                destructive = true,
            )
        }
        InjuryExercisesSheet(sheets, state)
    }
}

/** From, "Until it's better" where the kind can be open-ended, and Until where it isn't. */
@Composable
private fun Dates(
    screen: LifeModeScreen,
    sheets: TodaySheetsViewModel,
    enabled: Boolean,
) {
    val draft = screen.draft
    val openEnded = screen.allowsOpenEnd && draft.openEnded
    SheetCard(ofRows = true) {
        DayRow(
            stringResource(SharedR.string.life_mode_from),
            draft.start,
            "$TAG.from",
            enabled = enabled,
            onPick = sheets::moveStart,
        )
        if (screen.allowsOpenEnd) {
            SwitchRow(stringResource(SharedR.string.life_mode_open_ended), openEnded, "$TAG.openEnded") { on ->
                sheets.editLifeMode { it.copy(openEnded = on) }
            }
        }
        if (!openEnded) {
            DayRow(
                stringResource(SharedR.string.life_mode_until),
                screen.until,
                "$TAG.until",
                first = draft.start,
                enabled = enabled,
                onPick = sheets::moveEnd,
            )
        }
    }
    if (draft.kind == "vacation") Footnote(stringResource(SharedR.string.life_mode_vacation_footer))
}

@Composable
private fun Vacation() =
    SheetCard {
        VacationLine(DesignR.drawable.ic_moon, stringResource(SharedR.string.life_mode_vacation_logging))
        VacationLine(DesignR.drawable.ic_seal_check, stringResource(SharedR.string.life_mode_vacation_discipline))
    }

@Composable
private fun VacationLine(
    icon: Int,
    words: String,
) = Row(
    Modifier.fillMaxWidth().heightIn(min = 32.dp),
    verticalAlignment = Alignment.CenterVertically,
    horizontalArrangement = Arrangement.spacedBy(12.dp),
) {
    Mark(icon, LocalAccent.current.resolve(), 22.sp)
    BasicText(
        words,
        Modifier.weight(1f),
        style = TextStyle(fontSize = 17.sp, lineHeight = 22.sp, color = Ink.text.resolve()),
    )
}

/** The dials: the time there is, what there is to train with, the food, and whether Discipline leaves it out. */
@Composable
private fun Crunch(
    screen: LifeModeScreen,
    dials: CrunchView,
    sheets: TodaySheetsViewModel,
) {
    val strings = strings()

    fun turn(change: (CrunchView) -> CrunchView) = sheets.editLifeMode { it.copy(crunch = it.crunch?.let(change)) }
    SheetCard {
        val title = stringResource(SharedR.string.life_mode_minutes)
        SectionEyebrow(title)
        Choices(
            options = screen.minutes.map { it to LifeModeText.minutes(it, strings) },
            selected = dials.minutes,
            tagPrefix = "$TAG.minutes",
            onSelect = { minutes -> turn { it.copy(minutes = minutes) } },
            rowsFromScale = FIVE_ACROSS_ROWS_SCALE,
            groupLabel = title,
        )
    }
    SheetCard {
        val title = stringResource(SharedR.string.life_mode_equipment)
        SectionEyebrow(title)
        // Two across, as iOS has them; at large text a name takes the width.
        val columns = if (stacksForLargeText()) 1 else 2
        Column(
            Modifier.selectableGroup().semantics { contentDescription = title },
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            for (row in screen.equipment.chunked(columns)) {
                Row(Modifier.height(IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    for (access in row) {
                        PickChip(
                            access.label,
                            on = access.id == dials.equipment,
                            tag = "$TAG.equipment" + access.id.asSuffix(),
                            modifier = Modifier.weight(1f).fillMaxHeight(),
                            role = Role.RadioButton,
                        ) { turn { it.copy(equipment = access.id) } }
                    }
                    repeat(columns - row.size) { Spacer(Modifier.weight(1f)) }
                }
            }
        }
    }
    SheetCard {
        val title = stringResource(SharedR.string.life_mode_food)
        SectionEyebrow(title)
        Choices(
            options = screen.food.map { it.id to it.label },
            selected = dials.food,
            tagPrefix = "$TAG.food",
            onSelect = { food -> turn { it.copy(food = food) } },
            groupLabel = title,
        )
    }
    SheetCard(ofRows = true) {
        SwitchRow(stringResource(SharedR.string.life_mode_exempt), dials.exempt, "$TAG.exempt") { on ->
            turn { it.copy(exempt = on) }
        }
    }
    Footnote(stringResource(SharedR.string.life_mode_crunch_footer))
}

/** Where it hurts and on which side, how badly and what happened, and what that sets aside. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun InjuryForm(
    screen: LifeModeScreen,
    injury: InjuryDraftView,
    sheets: TodaySheetsViewModel,
    enabled: Boolean,
) {
    SheetCard {
        SectionEyebrow(stringResource(SharedR.string.life_mode_parts))
        // The joints as "How was it?" asks after a session.
        FlowRow(
            Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            for (joint in screen.joints) {
                PickChip(
                    joint.label,
                    on = injury.parts.any { it.joint == joint.id },
                    tag = "$TAG.joint" + joint.id.asSuffix(),
                ) { sheets.tickJoint(joint.id) }
            }
        }
        for (part in injury.parts) {
            val joint = screen.joints.firstOrNull { it.id == part.joint }
            if (joint != null && joint.paired) Side(screen, joint, part.side) { sheets.pickSide(joint.id, it) }
        }
    }
    SheetCard {
        val title = stringResource(SharedR.string.life_mode_severity)
        SectionEyebrow(title)
        Choices(
            options = screen.severities.map { it.id to it.label },
            selected = injury.severity,
            tagPrefix = "$TAG.severity",
            onSelect = { severity -> sheets.editLifeMode { it.copy(injury = it.injury?.copy(severity = severity)) } },
            groupLabel = title,
        )
        NoteField(injury.note, stringResource(SharedR.string.life_mode_note), "$TAG.note", enabled) { note ->
            sheets.editLifeMode { it.copy(injury = it.injury?.copy(note = note)) }
        }
    }
    screen.setAside?.let { count ->
        val leaveField = rememberLeavingAField()
        RowCard(
            title = null,
            listOf({
                CardRow(
                    Modifier.testTag("$TAG.injuryExercises").clickable(role = Role.Button) {
                        // The note is let go of: the keyboard would come back over the form with it.
                        leaveField()
                        sheets.openInjuryList()
                    },
                ) {
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(1.dp)) {
                        RowName(LifeModeText.setAside(count, strings()))
                        Caption(stringResource(SharedR.string.injury_list_open))
                    }
                    OpensMark()
                }
            }),
        )
        Footnote(stringResource(SharedR.string.life_mode_injury_footer))
        SourcesLink("$TAG.injury", Modifier.padding(horizontal = 4.dp))
    }
}

/** Which side of a joint there are two of. The bar is beside its name, and under it at large text. */
@Composable
private fun Side(
    screen: LifeModeScreen,
    joint: JointOption,
    side: String,
    onPick: (String) -> Unit,
) {
    val bar: @Composable () -> Unit = {
        Choices(
            options = screen.sides.map { it.id to it.label },
            selected = side,
            tagPrefix = "$TAG.side" + joint.id.asSuffix(),
            onSelect = onPick,
            groupLabel = LifeModeText.side(joint, strings()),
        )
    }
    val name: @Composable (Modifier) -> Unit = {
        BasicText(joint.label, it, style = TextStyle(fontSize = 17.sp, color = Ink.text.resolve()))
    }
    if (stacksForLargeText()) {
        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
            name(Modifier)
            bar()
        }
    } else {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            name(Modifier.weight(NAME_SHARE))
            Column(Modifier.weight(1f)) { bar() }
        }
    }
}

/** A joint's name beside its sides: "Shoulder" on the narrowest phone, and three sides with room for their words. */
private const val NAME_SHARE = 0.5f

/** Above the neck, or all of it, with what that is under the two. */
@Composable
private fun Illness(
    screen: LifeModeScreen,
    illness: String,
    sheets: TodaySheetsViewModel,
) {
    SheetCard {
        Choices(
            options = screen.illnesses.map { it.id to it.label },
            selected = illness,
            tagPrefix = "$TAG.illness",
            onSelect = { kind -> sheets.editLifeMode { it.copy(illness = kind) } },
            groupLabel = screen.title,
        )
        screen.illnesses
            .firstOrNull { it.id == illness }
            ?.detail
            ?.let { RowDetail(it) }
    }
    Footnote(stringResource(SharedR.string.life_mode_illness_footer))
    SourcesLink("$TAG.illness", Modifier.padding(horizontal = 4.dp))
}
