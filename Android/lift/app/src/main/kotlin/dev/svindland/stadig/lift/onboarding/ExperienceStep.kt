package dev.svindland.stadig.lift.onboarding

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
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

/** How long have you been lifting: one of the levels. */
@Composable
fun ExperienceStep(
    screen: OnboardingScreen,
    viewModel: OnboardingViewModel,
) {
    StepHeading(
        stringResource(R.string.onboarding_experience_title),
        stringResource(R.string.onboarding_experience_detail),
    )
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(16.dp)) {
        for (level in screen.experience) {
            ChoiceCard(
                title = level.label,
                detail = null,
                selected = screen.answers.experience == level.id,
                enabled = true,
                testTag = "onboarding.experience${OnboardingText.identifierSuffix(level.id)}",
                onClick = { viewModel.change { it.copy(experience = level.id) } },
                modifier = Modifier.fillMaxWidth(),
            )
        }
    }
}
