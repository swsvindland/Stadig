package dev.svindland.stadig.macro.onboarding

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.StepHeading
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.shared.MacroOnboardingAnswers
import dev.svindland.stadig.macro.shared.MacroOnboardingScreen
import dev.svindland.stadig.macro.shared.MacroOnboardingText
import dev.svindland.stadig.macro.shared.MacroOnboardingViewModel

/**
 * Today's weight, which the starting point is worked out from. It's optional: without one setup ends here. A number nobody
 * weighs is answered under the field, in place of the footer.
 */
@Composable
fun WeightStep(
    screen: MacroOnboardingScreen,
    answers: MacroOnboardingAnswers,
    viewModel: MacroOnboardingViewModel,
) {
    Column {
        StepHeading(
            stringResource(R.string.onboarding_weight_title),
            detail = null,
            modifier = Modifier.padding(horizontal = 4.dp).padding(bottom = 28.dp),
        )
        RowGroup(title = null) {
            NumberRow(
                answers.weightText,
                stringResource(R.string.onboarding_weight),
                placeholder = stringResource(R.string.onboarding_weight_placeholder),
                unit = screen.weightSymbol,
                testTag = "onboarding.weight",
                refusal =
                    if (screen.weightRefused) {
                        MacroOnboardingText.weightRefused(screen.weightSymbol, strings())
                    } else {
                        null
                    },
                answered = screen.answers == answers,
                onType = { text ->
                    viewModel.change { it.copy(weightText = text) }
                    viewModel.state.value.answers
                        ?.weightText
                        .orEmpty()
                },
            )
        }
        if (!screen.weightRefused) {
            BasicText(
                stringResource(R.string.onboarding_weight_footer),
                modifier = Modifier.padding(horizontal = ROW_INSET, vertical = 8.dp),
                style = TextStyle(fontSize = 13.sp, lineHeight = 18.sp, color = Ink.text3.resolve()),
            )
        }
    }
}
