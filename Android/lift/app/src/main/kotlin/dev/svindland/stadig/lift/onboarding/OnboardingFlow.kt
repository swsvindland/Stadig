package dev.svindland.stadig.lift.onboarding

import androidx.activity.compose.BackHandler
import androidx.activity.compose.ReportDrawnWhen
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
import dev.svindland.stadig.design.ignoringSecondTap
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.health.LiftHealth
import dev.svindland.stadig.lift.settings.RestoreOnTheWelcome
import dev.svindland.stadig.lift.settings.canHaveHealth
import dev.svindland.stadig.lift.shared.DataState
import dev.svindland.stadig.lift.shared.DataWork
import dev.svindland.stadig.lift.shared.OnboardingScreen
import dev.svindland.stadig.lift.shared.OnboardingState
import dev.svindland.stadig.lift.shared.OnboardingText
import dev.svindland.stadig.lift.shared.OnboardingViewModel
import dev.svindland.stadig.lift.shared.R as SharedR

/** The widest the content gets: on a tablet or an unfolded phone it sits centred at this, as iOS's readable width does. */
private val MAX_CONTENT_WIDTH = 620.dp

private const val WELCOME = "welcome"

/**
 * Onboarding on a phone: a bar saying how far along (not on the welcome), the step Swift says we are on, and the one way
 * on at the foot, under what the goals add up to. The screens draw what Swift's screen holds and send each tap back as a
 * proposal; nothing here decides anything. System back goes back a step, and leaves from the welcome. [health] is null where there are no
 * rounds with Health Connect, and then its step is left out.
 */
@Composable
fun OnboardingFlow(
    viewModel: OnboardingViewModel,
    modifier: Modifier = Modifier,
    health: LiftHealth? = null,
) {
    val state by viewModel.state.collectAsStateWithLifecycle()
    val screen = state.screen
    BackHandler(enabled = screen != null && screen.step != WELCOME) { viewModel.back() }
    // As on Today.
    ReportDrawnWhen { screen != null || state.problem != null }
    Column(
        modifier
            .testTag("onboarding.screen")
            .fillMaxSize()
            .background(Ink.ground.resolve())
            .safeDrawingPadding(),
    ) {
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
                Step(screen, state, viewModel, health)
            }
        }
        Footer(screen, state, viewModel.data, onNext = { viewModel.next(screen.step) }, onRetry = viewModel::retry)
    }
}

/** The step Swift put us on. */
@Composable
private fun Step(
    screen: OnboardingScreen,
    state: OnboardingState,
    viewModel: OnboardingViewModel,
    health: LiftHealth?,
) {
    when (screen.step) {
        WELCOME -> WelcomeStep(screen)
        "goals" -> GoalsStep(screen, viewModel)
        "focus" -> FocusStep(screen, viewModel)
        "schedule" -> ScheduleStep(screen, viewModel)
        "equipment" -> EquipmentStep(screen, viewModel)
        "experience" -> ExperienceStep(screen, viewModel)
        "outside" -> OutsideStep(screen, state, viewModel, canHaveHealth(health))
        "body" -> BodyStep(screen, state, viewModel)
        "phase" -> PhaseStep(screen, viewModel)
        "health" -> if (health != null) HealthStep(health)
        "ready" -> ReadyStep(screen)
        else -> Unit
    }
}

@Composable
private fun Footer(
    screen: OnboardingScreen,
    state: OnboardingState,
    data: DataWork,
    onNext: () -> Unit,
    onRetry: () -> Unit,
) {
    val files by data.state.collectAsStateWithLifecycle(DataState.NOTHING)
    Box(
        Modifier.fillMaxWidth().padding(horizontal = 16.dp).padding(top = 8.dp, bottom = 12.dp),
        contentAlignment = Alignment.TopCenter,
    ) {
        Column(Modifier.widthIn(max = MAX_CONTENT_WIDTH), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            if (state.problem != null) {
                Problem(onRetry)
            }
            if (screen.step == "goals") {
                GoalsSummary(screen.pickedGoalLabels)
            }
            val label =
                when {
                    screen.step == WELCOME -> R.string.onboarding_get_started
                    screen.isLast -> R.string.onboarding_start_assessment
                    else -> R.string.onboarding_continue
                }
            InkButton(
                stringResource(label),
                // The last step finishes: it waits for any call under way, as the ViewModel does.
                enabled = screen.canContinue && !(screen.isLast && state.busy) && !files.working,
                testTag = "onboarding.next",
                onClick = onNext,
                // The next step's button comes up in this one's place, and the last step's ends setup.
                modifier = Modifier.ignoringSecondTap(screen.step),
            )
            if (screen.step == WELCOME) RestoreOnTheWelcome(data, files)
        }
    }
}

/** "Stronger and leaner. Your plan will balance both.", in iOS's words, built from the labels Swift sent. */
@Composable
private fun GoalsSummary(labels: List<String>) {
    val locale = textLocale()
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
