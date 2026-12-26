package dev.svindland.stadig.lift.settings

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.CardRow
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkTextField
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.PickChip
import dev.svindland.stadig.design.StepperRow
import dev.svindland.stadig.design.numberLocale
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.spokenAs
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.lift.onboarding.Block
import dev.svindland.stadig.lift.onboarding.UnitChoice
import dev.svindland.stadig.lift.plan.Caption
import dev.svindland.stadig.lift.shared.ChoiceOption
import dev.svindland.stadig.lift.shared.GymEditScreen
import dev.svindland.stadig.lift.shared.GymEditViewModel
import dev.svindland.stadig.lift.shared.GymShown
import dev.svindland.stadig.lift.shared.GymTap
import dev.svindland.stadig.lift.shared.GymText
import dev.svindland.stadig.lift.shared.OwnStepView
import dev.svindland.stadig.lift.shared.StepperEnds
import dev.svindland.stadig.lift.shared.R as SharedR

/** The gym: exercises and loads are chosen from what's there. It has no Save: what's changed is saved as the page is left. */
@Composable
internal fun GymPage(
    model: GymEditViewModel,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val state by model.state.collectAsStateWithLifecycle()
    val screen = state.sheet.screen
    SettingsColumn(
        "settings.gymPage",
        eyebrow = stringResource(SharedR.string.settings_title),
        title = stringResource(SharedR.string.settings_gym),
        state = state.page,
        onBack = onBack,
        onRetry = {
            state.sheet.problem
                ?.again
                ?.invoke()
        },
        modifier = modifier,
        detail = stringResource(SharedR.string.gym_detail),
    ) {
        if (screen == null) return@SettingsColumn
        val shown = GymShown(screen, state.taps)
        Block(stringResource(SharedR.string.gym_this), null) {
            NameField(screen.draft.name, model::rename)
            UnitChoice(
                stringResource(SharedR.string.gym_plates_in),
                listOf("kg" to stringResource(SharedR.string.unit_kg), "lb" to stringResource(SharedR.string.unit_lb)),
                shown.unit,
                "gym.unit",
            ) { model.set(GymTap("unit", it, on = null, up = null)) }
        }
        Block(stringResource(SharedR.string.gym_kind), stringResource(SharedR.string.gym_kind_detail)) {
            ChipGrid(screen.kinds) { kind, place ->
                PickChip(kind.label, kind.id == shown.kind, "gym.kind.${kind.id}", place, Role.RadioButton) {
                    model.set(GymTap("kind", kind.id, on = null, up = null))
                }
            }
        }
        val count = screen.equipment.count { shown.has("equipment", it.id) }
        HaveGroup(
            stringResource(SharedR.string.gym_equipment),
            stringResource(SharedR.string.gym_equipment_count, count, screen.equipment.size),
            screen.equipment,
            "equipment",
            shown,
            model,
        )
        HaveGroup(stringResource(SharedR.string.gym_fixtures), null, screen.fixtures, "fixture", shown, model) {
            Caption(stringResource(SharedR.string.gym_fixtures_note))
        }
        HaveGroup(stringResource(SharedR.string.gym_recovery), null, screen.recovery, "recovery", shown, model) {
            Caption(stringResource(SharedR.string.gym_recovery_note))
        }
        Loads(screen, shown, model)
    }
}

/** While it has the focus it shows what's typed, and after that the gym's name. */
@Composable
private fun NameField(
    name: String,
    onType: (String) -> Unit,
) {
    var typed by remember { mutableStateOf<String?>(null) }
    InkTextField(
        value = typed ?: name,
        onValueChange = {
            typed = it
            onType(it)
        },
        label = stringResource(SharedR.string.gym_name),
        invalid = false,
        keyboard = KeyboardType.Text,
        testTag = "gym.name",
        placeholder = "",
        onFocusChange = { has -> typed = if (has) typed ?: name else null },
        modifier = Modifier.fillMaxWidth(),
    )
}

/** Things the gym has or hasn't, with [note] for what they're for under them. */
@Composable
private fun HaveGroup(
    title: String,
    detail: String?,
    options: List<ChoiceOption>,
    what: String,
    shown: GymShown,
    model: GymEditViewModel,
    note: @Composable () -> Unit = {},
) = Block(title, detail) {
    ChipGrid(options) { option, place ->
        val there = shown.has(what, option.id)
        HaveChip(option.label, there, "gym.$what.${option.id}", place) {
            model.set(GymTap(what, option.id, on = !there, up = null))
        }
    }
    note()
}

/**
 * Something the gym has or hasn't: what's there on the raised grey with the accent's tick, what isn't only outlined. Quieter than a filled
 * choice, since a full gym has all of them.
 */
@Composable
private fun HaveChip(
    label: String,
    there: Boolean,
    tag: String,
    modifier: Modifier,
    onClick: () -> Unit,
) {
    val shape = RoundedCornerShape(12.dp)
    val look =
        if (there) Modifier.background(Ink.raised.resolve()) else Modifier.border(1.5.dp, Ink.hairline.resolve(), shape)
    val ink = (if (there) Ink.text else Ink.text3).resolve()
    Row(
        modifier
            .heightIn(min = 48.dp)
            .clip(shape)
            .then(look)
            .testTag(tag)
            .toggleable(there, role = Role.Checkbox) { onClick() }
            .spokenAs(label)
            // On the narrowest phones "Plate-loaded" has just this much room.
            .padding(horizontal = 8.dp, vertical = 8.dp),
        horizontalArrangement = Arrangement.spacedBy(4.dp, Alignment.CenterHorizontally),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        BasicText(
            if (there) "✓" else "+",
            Modifier.clearAndSetSemantics {},
            style =
                TextStyle(
                    fontSize = 13.sp,
                    fontWeight = FontWeight.Bold,
                    color = if (there) LocalAccent.current.resolve() else ink,
                ),
        )
        BasicText(
            label,
            Modifier.weight(1f, fill = false),
            style =
                TextStyle(
                    fontSize = 15.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = ink,
                    textAlign = TextAlign.Center,
                ),
        )
    }
}

@Composable
private fun ColumnScope.Loads(
    screen: GymEditScreen,
    shown: GymShown,
    model: GymEditViewModel,
) {
    val gym = screen.draft
    val strings = strings()
    val locale = numberLocale()
    SettingsSection(
        stringResource(SharedR.string.gym_loads),
        stringResource(SharedR.string.gym_own_step_note),
    ) {
        Fact(stringResource(SharedR.string.gym_bar), GymText.bar(gym, locale), "gym.bar")
        Fact(stringResource(SharedR.string.gym_plates), GymText.plates(gym, locale), "gym.plates")
        LoadStepper(
            GymText.dumbbellMax(gym, strings, locale),
            screen.dumbbellMax,
            "dumbbellMax",
            SharedR.string.gym_dumbbell_max_less,
            SharedR.string.gym_dumbbell_max_more,
            model,
        )
        LoadStepper(
            GymText.dumbbellStep(gym, strings, locale),
            screen.dumbbellStep,
            "dumbbellStep",
            SharedR.string.gym_dumbbell_step_less,
            SharedR.string.gym_dumbbell_step_more,
            model,
        )
        LoadStepper(
            GymText.machineStep(gym, strings, locale),
            screen.machineStep,
            "machineStep",
            SharedR.string.gym_machine_step_less,
            SharedR.string.gym_machine_step_more,
            model,
        )
        // A round button is seen to its edge, and needs more under it at the card's foot than words do.
        if (shown.ownSteps.isEmpty()) Spacer(Modifier.height(8.dp))
        // Machines that move by their own amount, set from the exercise's menu in a session.
        for (step in shown.ownSteps) {
            OwnStep(step, GymText.ownStep(step, gym.unit, strings, locale)) {
                model.set(GymTap("clearStep", step.exerciseID, on = null, up = null))
            }
        }
    }
}

/** What follows from the unit, and isn't set by itself. */
@Composable
private fun Fact(
    label: String,
    value: String,
    tag: String,
) = CardRow(Modifier.testTag(tag).semantics(mergeDescendants = true) {}) {
    BasicText(label, style = TextStyle(fontSize = 17.sp, color = Ink.text.resolve()))
    BasicText(
        value,
        Modifier.weight(1f),
        style = TextStyle(fontSize = 17.sp, color = Ink.text2.resolve(), textAlign = TextAlign.End),
    )
}

@Composable
private fun LoadStepper(
    text: String,
    ends: StepperEnds,
    what: String,
    less: Int,
    more: Int,
    model: GymEditViewModel,
) = StepperRow(
    text,
    "gym.$what",
    stringResource(less),
    stringResource(more),
    onLower = { model.step(what, up = false) }.takeIf { ends.canLower },
    onHigher = { model.step(what, up = true) }.takeIf { ends.canRaise },
)

@Composable
private fun OwnStep(
    step: OwnStepView,
    text: String,
    onRemove: () -> Unit,
) = CardRow {
    BasicText(text, Modifier.weight(1f), style = TextStyle(fontSize = 17.sp, color = Ink.text.resolve()))
    val description = stringResource(SharedR.string.gym_own_step_remove, step.name)
    Box(
        Modifier
            .size(48.dp)
            .clip(CircleShape)
            .testTag("gym.exerciseStep.remove")
            .clickable(role = Role.Button, onClick = onRemove)
            .spokenAs(description),
        contentAlignment = Alignment.Center,
    ) {
        BasicText("×", style = TextStyle(fontSize = 22.sp, color = Ink.text2.resolve()))
    }
}
