package dev.svindland.stadig.lift.onboarding

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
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
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.StepBar
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.shared.OnboardingScreen
import dev.svindland.stadig.lift.shared.OnboardingText
import dev.svindland.stadig.lift.shared.OnboardingViewModel
import dev.svindland.stadig.lift.shared.R as SharedR

/** The widest the content gets: on a tablet or an unfolded phone it sits centred at this, as iOS's readable width does. */
private val MAX_CONTENT_WIDTH = 620.dp

private const val WELCOME = "welcome"

/**
 * Onboarding on a phone: a bar saying how far along (not on the welcome), the step Swift says we are on, and the one way
 * on at the foot, under what the goals add up to. The screens draw what Swift's screen holds and send each tap back as a
 * proposal; nothing here decides anything. System back goes back a step, and leaves from the welcome.
 */
@Composable
fun OnboardingFlow(
    viewModel: OnboardingViewModel,
    modifier: Modifier = Modifier,
) {
    val state by viewModel.state.collectAsStateWithLifecycle()
    val screen = state.screen
    BackHandler(enabled = screen != null && screen.step != WELCOME) { viewModel.back() }
    Column(modifier.fillMaxSize().background(Ink.ground.resolve()).safeDrawingPadding()) {
        if (screen == null) return@Column
        if (screen.step != WELCOME) {
            Box(
                Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp),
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
        Box(Modifier.weight(1f).fillMaxWidth(), contentAlignment = Alignment.TopCenter) {
            Column(
                Modifier
                    .widthIn(max = MAX_CONTENT_WIDTH)
                    .fillMaxWidth()
                    .verticalScroll(rememberScrollState())
                    .padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(16.dp),
            ) {
                Step(screen, viewModel)
            }
        }
        Footer(screen, problem = state.problem != null, onNext = viewModel::next, onRetry = viewModel::retry)
    }
}

/** The step Swift put us on. The steps after the experience question come with the rest of onboarding. */
@Composable
private fun Step(
    screen: OnboardingScreen,
    viewModel: OnboardingViewModel,
) {
    when (screen.step) {
        WELCOME -> WelcomeStep(screen)
        "goals" -> GoalsStep(screen, viewModel)
        "focus" -> FocusStep(screen, viewModel)
        "schedule" -> ScheduleStep(screen, viewModel)
        "equipment" -> EquipmentStep(screen, viewModel)
        "experience" -> ExperienceStep(screen, viewModel)
        else -> Unit
    }
}

@Composable
private fun Footer(
    screen: OnboardingScreen,
    problem: Boolean,
    onNext: () -> Unit,
    onRetry: () -> Unit,
) {
    Box(
        Modifier.fillMaxWidth().padding(horizontal = 16.dp).padding(top = 8.dp, bottom = 12.dp),
        contentAlignment = Alignment.TopCenter,
    ) {
        Column(Modifier.widthIn(max = MAX_CONTENT_WIDTH), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            if (problem) {
                Problem(onRetry)
            }
            if (screen.step == "goals") {
                GoalsSummary(screen.pickedGoalLabels)
            }
            val label = if (screen.step == WELCOME) R.string.onboarding_get_started else R.string.onboarding_continue
            InkButton(
                stringResource(label),
                enabled = screen.canContinue,
                testTag = "onboarding.next",
                onClick = onNext,
            )
        }
    }
}

/** "Stronger and leaner. Your plan will balance both.", in iOS's words, built from the labels Swift sent. */
@Composable
private fun GoalsSummary(labels: List<String>) {
    val locale = LocalResources.current.configuration.locales[0]
    val text = OnboardingText.goalsSummary(labels, strings(), locale) ?: return
    val lead = Ink.text.resolve()
    val plan = Ink.text2.resolve()
    val summary: AnnotatedString =
        buildAnnotatedString {
            withStyle(SpanStyle(color = lead, fontWeight = FontWeight.SemiBold)) { append(text.first) }
            withStyle(SpanStyle(color = plan)) { append(text.second) }
        }
    BasicText(
        summary,
        modifier = Modifier.fillMaxWidth().testTag("onboarding.goalsSummary"),
        style = TextStyle(fontSize = 15.sp, lineHeight = 20.sp, textAlign = TextAlign.Center),
    )
}

/** Swift's call failed: say so, and offer to send it again. The screen above is still the last one Swift sent. */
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
                stringResource(SharedR.string.try_again),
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
