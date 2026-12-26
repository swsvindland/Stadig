package dev.svindland.stadig.lift.onboarding

import androidx.annotation.StringRes
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.design.ChoiceCard
import dev.svindland.stadig.design.StepHeading
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.shared.ChoiceOption
import dev.svindland.stadig.lift.shared.OnboardingScreen
import dev.svindland.stadig.lift.shared.OnboardingText
import dev.svindland.stadig.lift.shared.OnboardingViewModel
import dev.svindland.stadig.lift.shared.R as SharedR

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
        FocusCards(screen.focus, screen.answers.focus, screen.focusFull, "onboarding.focus") { id, _ ->
            viewModel.change { answers ->
                answers.copy(focus = if (id in answers.focus) answers.focus - id else answers.focus + id)
            }
        }
    }
}

/**
 * A card for each of [areas], the [picked] ones checked. Once it's [full] the others are dim, and say why to a screen reader. Swift keeps
 * to the limit too: quick taps can land before that shows. [onPick] is given how the card should be from then on.
 */
@Composable
internal fun FocusCards(
    areas: List<ChoiceOption>,
    picked: List<String>,
    full: Boolean,
    tagPrefix: String,
    onPick: (id: String, on: Boolean) -> Unit,
) {
    val why = stringResource(SharedR.string.settings_focus_full)
    for (area in areas) {
        val on = area.id in picked
        val closed = full && !on
        ChoiceCard(
            title = area.label,
            detail = focusDetail(area.id)?.let { stringResource(it) },
            selected = on,
            enabled = !closed,
            testTag = tagPrefix + OnboardingText.identifierSuffix(area.id),
            onClick = { onPick(area.id, !on) },
            modifier =
                Modifier.fillMaxWidth().then(
                    if (closed) Modifier.semantics { stateDescription = why } else Modifier,
                ),
            multi = true,
        )
    }
}
