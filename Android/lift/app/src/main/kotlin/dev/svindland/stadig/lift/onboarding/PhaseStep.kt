package dev.svindland.stadig.lift.onboarding

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.design.ChoiceCard
import dev.svindland.stadig.design.StepHeading
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.shared.OnboardingScreen
import dev.svindland.stadig.lift.shared.OnboardingText
import dev.svindland.stadig.lift.shared.OnboardingViewModel

/** Right now, are you cutting, maintaining or building: one tap, the words Swift's. */
@Composable
fun PhaseStep(
    screen: OnboardingScreen,
    viewModel: OnboardingViewModel,
) {
    StepHeading(stringResource(R.string.onboarding_phase_title), stringResource(R.string.onboarding_phase_detail))
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(16.dp)) {
        for (phase in screen.phases) {
            ChoiceCard(
                title = phase.label,
                detail = phase.detail,
                selected = screen.answers.phase == phase.id,
                enabled = true,
                testTag = "onboarding.phase${OnboardingText.identifierSuffix(phase.id)}",
                onClick = { viewModel.change { it.copy(phase = phase.id) } },
                modifier = Modifier.fillMaxWidth(),
            )
        }
    }
    Caption(stringResource(R.string.onboarding_phase_caption), Modifier.padding(horizontal = 4.dp))
}
