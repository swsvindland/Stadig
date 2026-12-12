package dev.svindland.stadig.lift.onboarding

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.text.BasicText
import androidx.compose.material3.Switch
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.ChoiceCard
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkSegmented
import dev.svindland.stadig.design.StepHeading
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.shared.OnboardingScreen
import dev.svindland.stadig.lift.shared.OnboardingText
import dev.svindland.stadig.lift.shared.OnboardingViewModel
import dev.svindland.stadig.lift.shared.R as SharedR

/** Where do you train: the kit, the units and what is there after training. */
@Composable
fun EquipmentStep(
    screen: OnboardingScreen,
    viewModel: OnboardingViewModel,
) {
    StepHeading(
        stringResource(R.string.onboarding_equipment_title),
        stringResource(R.string.onboarding_equipment_detail),
    )
    val answers = screen.answers
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(16.dp)) {
        for (access in screen.equipment) {
            ChoiceCard(
                title = access.label,
                detail = access.detail,
                selected = answers.equipment == access.id,
                enabled = true,
                testTag = "onboarding.equipment${OnboardingText.identifierSuffix(access.id)}",
                onClick = { viewModel.change { it.copy(equipment = access.id) } },
                modifier = Modifier.fillMaxWidth(),
            )
        }
    }
    Block(stringResource(R.string.onboarding_units_title), null) {
        val weight = stringResource(R.string.onboarding_units_weight)
        UnitRow(weight) {
            InkSegmented(
                options =
                    listOf(
                        "kg" to stringResource(SharedR.string.unit_kg),
                        "lb" to stringResource(SharedR.string.unit_lb),
                    ),
                selected = answers.weightUnit,
                testTagPrefix = "onboarding.weightUnit",
                onSelect = { picked -> viewModel.change { it.copy(weightUnit = picked) } },
                groupLabel = weight,
            )
        }
        val length = stringResource(R.string.onboarding_units_length)
        UnitRow(length) {
            InkSegmented(
                options =
                    listOf(
                        "cm" to stringResource(R.string.onboarding_unit_cm),
                        "inch" to stringResource(R.string.onboarding_unit_in),
                    ),
                selected = answers.lengthUnit,
                testTagPrefix = "onboarding.lengthUnit",
                onSelect = { picked -> viewModel.change { it.copy(lengthUnit = picked) } },
                groupLabel = length,
            )
        }
    }
    Block(stringResource(R.string.onboarding_rooms_title), null) {
        for (room in screen.rooms) {
            val on = room.id in answers.rooms
            Row(
                Modifier
                    .fillMaxWidth()
                    .heightIn(min = 48.dp)
                    .testTag("onboarding.room${OnboardingText.identifierSuffix(room.id)}")
                    .toggleable(
                        value = on,
                        role = Role.Switch,
                        onValueChange = { checked ->
                            viewModel.change {
                                it.copy(
                                    rooms = if (checked) it.rooms + room.id else it.rooms - room.id,
                                )
                            }
                        },
                    ),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceBetween,
            ) {
                BasicText(room.label, style = TextStyle(fontSize = 17.sp, color = Ink.text.resolve()))
                // The row is the control: the switch only shows its state.
                Switch(checked = on, onCheckedChange = null)
            }
        }
        Caption(stringResource(R.string.onboarding_rooms_caption))
    }
}

@Composable
private fun UnitRow(
    title: String,
    control: @Composable () -> Unit,
) {
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        BasicText(title, style = TextStyle(fontSize = 15.sp, color = Ink.text2.resolve()))
        control()
    }
}
