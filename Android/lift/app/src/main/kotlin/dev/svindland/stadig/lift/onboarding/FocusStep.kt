package dev.svindland.stadig.lift.onboarding

import androidx.annotation.StringRes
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

/** What a focus here adds, in a few words (iOS's `PhysiqueRegion.focusDetail`). */
@StringRes
private fun focusDetail(id: String): Int? =
    when (id) {
        "shoulders" -> R.string.focus_shoulders
        "chest" -> R.string.focus_chest
        "back" -> R.string.focus_back
        "arms" -> R.string.focus_arms
        "core" -> R.string.focus_core
        "glutes" -> R.string.focus_glutes
        "thighs" -> R.string.focus_thighs
        "calves" -> R.string.focus_calves
        else -> null
    }

/** Anything to bring up: up to two regions, and the rest go dim once Swift says two are picked. */
@Composable
fun FocusStep(
    screen: OnboardingScreen,
    viewModel: OnboardingViewModel,
) {
    StepHeading(stringResource(R.string.onboarding_focus_title), stringResource(R.string.onboarding_focus_detail))
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(16.dp)) {
        for (region in screen.focus) {
            val selected = region.id in screen.answers.focus
            ChoiceCard(
                title = region.label,
                detail = focusDetail(region.id)?.let { stringResource(it) },
                selected = selected,
                enabled = selected || !screen.focusFull,
                testTag = "onboarding.focus${OnboardingText.identifierSuffix(region.id)}",
                // Swift keeps to the limit too: quick taps can land before the screen shows it full.
                onClick = {
                    viewModel.change { answers ->
                        answers.copy(
                            focus =
                                if (region.id in
                                    answers.focus
                                ) {
                                    answers.focus - region.id
                                } else {
                                    answers.focus + region.id
                                },
                        )
                    }
                },
                modifier = Modifier.fillMaxWidth(),
                multi = true,
            )
        }
    }
}
