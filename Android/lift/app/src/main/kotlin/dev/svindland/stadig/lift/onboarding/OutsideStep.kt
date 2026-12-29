package dev.svindland.stadig.lift.onboarding

import androidx.compose.runtime.Composable
import androidx.compose.ui.res.stringResource
import dev.svindland.stadig.design.StepHeading
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.shared.ActivityChoices
import dev.svindland.stadig.lift.shared.OnboardingScreen
import dev.svindland.stadig.lift.shared.OnboardingState
import dev.svindland.stadig.lift.shared.OnboardingViewModel

/**
 * Classes and sport outside the gym. The activities are Swift's answers: the sheet edits one and the step sends the list again. With
 * [canHaveHealth] Health Connect may bring in more.
 */
@Composable
fun OutsideStep(
    screen: OnboardingScreen,
    state: OnboardingState,
    viewModel: OnboardingViewModel,
    canHaveHealth: Boolean,
) {
    StepHeading(stringResource(R.string.onboarding_outside_title), stringResource(R.string.onboarding_outside_detail))
    OutsideActivities(
        screen.answers.recurring,
        with(screen) { ActivityChoices(activities, timesOfDay, newActivity, activityMinutes, intensity) },
        // The new one's id is fresh on every answer: while a change that used it is out or failed, it's spent.
        canAdd = screen.newActivity.id !in state.draftActivityIds,
        canHaveHealth = canHaveHealth,
    ) { change -> viewModel.change { it.copy(recurring = change(it.recurring)) } }
}
