package dev.svindland.stadig.lift.onboarding

import androidx.annotation.DrawableRes
import androidx.annotation.StringRes
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.design.ChoiceCard
import dev.svindland.stadig.design.StepHeading
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.shared.ChoiceOption
import dev.svindland.stadig.lift.shared.OnboardingScreen
import dev.svindland.stadig.lift.shared.OnboardingText
import dev.svindland.stadig.lift.shared.OnboardingViewModel

/** From this font scale the goals stack in one column with their full details, as iOS does at accessibility sizes. */
private const val STACKED_FONT_SCALE = 1.5f

/** The goal in a few words, for its card in the grid (iOS's `OutcomeGoal.shortDetail`). Swift's own detail stands in for a goal this list lacks. */
@StringRes
private fun shortDetail(id: String): Int? =
    when (id) {
        "stronger" -> R.string.goal_short_stronger
        "fitter" -> R.string.goal_short_fitter
        "leaner" -> R.string.goal_short_leaner
        "biggerAndStronger" -> R.string.goal_short_bigger_and_stronger
        "healthier" -> R.string.goal_short_healthier
        "moreMobile" -> R.string.goal_short_more_mobile
        else -> null
    }

/** The goal's mark on its card (the idea of iOS's `OutcomeGoal.cardSymbol`); a goal this list lacks has none. */
@DrawableRes
private fun mark(id: String): Int? =
    when (id) {
        "stronger" -> R.drawable.ic_goal_stronger
        "fitter" -> R.drawable.ic_goal_fitter
        "leaner" -> R.drawable.ic_goal_leaner
        "biggerAndStronger" -> R.drawable.ic_goal_bigger_and_stronger
        "healthier" -> R.drawable.ic_goal_healthier
        "moreMobile" -> R.drawable.ic_goal_more_mobile
        else -> null
    }

/** What are you training for: any of the goals, two by two. */
@Composable
fun GoalsStep(
    screen: OnboardingScreen,
    viewModel: OnboardingViewModel,
) {
    StepHeading(stringResource(R.string.onboarding_goals_title), stringResource(R.string.onboarding_goals_detail))
    val picked = screen.answers.goals

    fun toggle(id: String) =
        viewModel.change { answers ->
            answers.copy(
                goals =
                    if (id in
                        answers.goals
                    ) {
                        answers.goals - id
                    } else {
                        answers.goals + id
                    },
            )
        }

    @Composable
    fun Card(
        goal: ChoiceOption,
        stacked: Boolean,
        modifier: Modifier,
    ) {
        val short = shortDetail(goal.id)
        ChoiceCard(
            title = goal.label,
            detail = if (stacked && short != null) stringResource(short) else goal.detail,
            selected = goal.id in picked,
            enabled = true,
            testTag = "onboarding.goal${OnboardingText.identifierSuffix(goal.id)}",
            onClick = { toggle(goal.id) },
            modifier = modifier,
            stacked = stacked,
            multi = true,
            mark = mark(goal.id),
        )
    }

    if (LocalDensity.current.fontScale >= STACKED_FONT_SCALE) {
        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            for (goal in screen.goals) Card(goal, stacked = false, modifier = Modifier.fillMaxWidth())
        }
    } else {
        // Two by two, as the design has them, each row's cards as tall as each other.
        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            for (pair in screen.goals.chunked(2)) {
                Row(Modifier.height(IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    for (goal in pair) Card(goal, stacked = true, modifier = Modifier.weight(1f).fillMaxHeight())
                    if (pair.size == 1) Spacer(Modifier.weight(1f))
                }
            }
        }
    }
}
