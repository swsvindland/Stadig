package dev.svindland.stadig.macro.onboarding

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.StepBar
import dev.svindland.stadig.design.ignoringSecondTap
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.macro.MAX_CONTENT_WIDTH
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.shared.MacroOnboardingAnswers
import dev.svindland.stadig.macro.shared.MacroOnboardingScreen
import dev.svindland.stadig.macro.shared.MacroOnboardingState
import dev.svindland.stadig.macro.shared.MacroOnboardingViewModel

private const val WELCOME = "welcome"
private const val START = "start"

/**
 * Setup on a phone: a bar saying how far along (not on the welcome), the step Swift says we are on, and the one way on at the
 * foot. The steps draw what Swift's screen holds and send each tap back as a proposal; nothing here decides anything. System
 * back goes back a step, and leaves from the welcome. [onSetTargets] opens the person's own targets over the last step, with the answers
 * they start from.
 */
@Composable
fun OnboardingFlow(
    viewModel: MacroOnboardingViewModel,
    onSetTargets: (MacroOnboardingAnswers) -> Unit,
    modifier: Modifier = Modifier,
) {
    val state by viewModel.state.collectAsStateWithLifecycle()
    val screen = state.screen
    BackHandler(enabled = screen != null && screen.step != WELCOME) { viewModel.back() }
    Column(modifier.fillMaxSize().background(Ink.ground.resolve()).safeDrawingPadding()) {
        if (screen == null) {
            // The first call failed: there is no step to draw, so the problem and its retry are the page.
            if (state.problem != null) {
                Box(Modifier.weight(1f).fillMaxWidth().padding(16.dp), contentAlignment = Alignment.Center) {
                    Problem(viewModel::retry)
                }
            }
            return@Column
        }
        if (screen.step != WELCOME) {
            Box(
                Modifier.fillMaxWidth().padding(horizontal = 16.dp).padding(top = 8.dp),
                contentAlignment = Alignment.TopCenter,
            ) {
                StepBar(
                    position = screen.position,
                    count = screen.count,
                    onBack = { viewModel.back() },
                    modifier = Modifier.widthIn(max = MAX_CONTENT_WIDTH),
                )
            }
        }
        BoxWithConstraints(Modifier.weight(1f).fillMaxWidth(), contentAlignment = Alignment.TopCenter) {
            // The welcome stands in the middle of the page when there's room; a step starts at the top, scrolled to its own.
            key(screen.step) {
                Column(
                    Modifier
                        .widthIn(max = MAX_CONTENT_WIDTH)
                        .fillMaxWidth()
                        .verticalScroll(rememberScrollState())
                        .heightIn(min = maxHeight)
                        .padding(horizontal = 16.dp, vertical = 24.dp),
                    verticalArrangement = if (screen.step == WELCOME) Arrangement.Center else Arrangement.Top,
                ) {
                    Step(screen, state, viewModel)
                }
            }
        }
        Footer(
            screen,
            state,
            onNext = { viewModel.next(screen.step) },
            onSetTargets = { onSetTargets(screen.answers) },
            onRetry = viewModel::retry,
        )
    }
}

/** The step Swift put us on. Health's is left out on Android, so Swift never sends it. */
@Composable
private fun Step(
    screen: MacroOnboardingScreen,
    state: MacroOnboardingState,
    viewModel: MacroOnboardingViewModel,
) {
    // What the person has given so far, which can be a letter ahead of the screen Swift last sent.
    val answers = state.answers ?: screen.answers
    when (screen.step) {
        WELCOME -> WelcomeStep()
        "about" -> AboutStep(screen, answers, viewModel)
        "weight" -> WeightStep(screen, answers, viewModel)
        START -> screen.start?.let { StartStep(it) }
        else -> Unit
    }
}

@Composable
private fun Footer(
    screen: MacroOnboardingScreen,
    state: MacroOnboardingState,
    onNext: () -> Unit,
    onSetTargets: () -> Unit,
    onRetry: () -> Unit,
) {
    Box(
        Modifier.fillMaxWidth().padding(horizontal = 16.dp).padding(top = 8.dp, bottom = 12.dp),
        contentAlignment = Alignment.TopCenter,
    ) {
        Column(
            // The next step's buttons come up where this one's was: the weight's way on can end setup, and on the last step it's the way to
            // the person's own targets that is there.
            Modifier.widthIn(max = MAX_CONTENT_WIDTH).ignoringSecondTap(screen.step),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            if (state.problem != null) {
                Problem(onRetry)
            }
            val (label, tag) =
                when (screen.step) {
                    WELCOME -> R.string.onboarding_get_started to "onboarding.getStarted"
                    START -> R.string.onboarding_start_logging to "onboarding.start"
                    else -> R.string.onboarding_continue to "onboarding.continue"
                }
            InkButton(
                stringResource(label),
                // Nothing on the start is typed, so a call out there is a move or the finish: the button waits for it.
                enabled = screen.canContinue && !(screen.step == START && state.busy),
                testTag = tag,
                onClick = onNext,
            )
            // A coach's or a dietitian's numbers instead: the assessment still learns maintenance.
            if (screen.step == START) SetTargets(enabled = !state.busy, onSetTargets)
        }
    }
}

@Composable
private fun SetTargets(
    enabled: Boolean,
    onClick: () -> Unit,
) = Box(
    Modifier
        .fillMaxWidth()
        .testTag("onboarding.ownTargets")
        .clickable(enabled = enabled, role = Role.Button, onClick = onClick)
        .heightIn(min = 48.dp),
    contentAlignment = Alignment.Center,
) {
    BasicText(
        stringResource(R.string.targets_set_own),
        style =
            TextStyle(
                fontSize = 15.sp,
                fontWeight = FontWeight.SemiBold,
                color = Ink.text2.resolve(),
                textAlign = TextAlign.Center,
            ),
    )
}

/** Swift's call failed: say so, and offer to send it again. The step above is still the last one Swift sent. */
@Composable
private fun Problem(onRetry: () -> Unit) {
    Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) {
        BasicText(
            stringResource(R.string.onboarding_problem),
            modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite }.testTag("onboarding.problem"),
            style = TextStyle(fontSize = 15.sp, color = Ink.bad.resolve(), textAlign = TextAlign.Center),
        )
        Box(
            Modifier
                .heightIn(min = 48.dp)
                .testTag("onboarding.retry")
                .clickable(role = Role.Button, onClick = onRetry)
                .padding(horizontal = 16.dp),
            contentAlignment = Alignment.Center,
        ) {
            BasicText(
                stringResource(R.string.try_again),
                style =
                    TextStyle(
                        fontSize = 15.sp,
                        fontWeight = FontWeight.SemiBold,
                        color = LocalAccent.current.resolve(),
                    ),
            )
        }
    }
}
