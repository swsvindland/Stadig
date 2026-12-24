package dev.svindland.stadig.lift

import androidx.annotation.StringRes
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Snackbar
import androidx.compose.material3.SnackbarDuration
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.SnackbarResult
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.testTagsAsResourceId
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.navigation3.runtime.NavKey
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.TextLayoutDirection
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.lift.onboarding.OnboardingFlow
import dev.svindland.stadig.lift.shared.AppProblem
import dev.svindland.stadig.lift.shared.AppState
import dev.svindland.stadig.lift.shared.LiftAppModel
import dev.svindland.stadig.lift.shared.OnboardingViewModel
import dev.svindland.stadig.swift.BridgeProblem
import java.util.Locale
import dev.svindland.stadig.lift.shared.R as SharedR

/** The widest the problem's text gets, as on the other screens. */
private val MAX_CONTENT_WIDTH = 560.dp

/**
 * The app's root: what the model's status says to show. Reading it is the plain Ink page; a store that won't open is
 * said in words with Try again (never onboarding laid over it); a person who hasn't set up gets onboarding, and one who
 * has gets the main screen. Test tags are exposed as resource ids here, for UI automation.
 */
@Composable
fun RootScreen(
    model: LiftAppModel,
    arguments: LaunchArguments,
) {
    val state by model.state.collectAsStateWithLifecycle()
    TextLayoutDirection {
        RootContent(model, arguments, state)
    }
}

@Composable
private fun RootContent(
    model: LiftAppModel,
    arguments: LaunchArguments,
    state: AppState,
) {
    val snackbar = remember { SnackbarHostState() }
    val problem by model.problem.collectAsStateWithLifecycle()
    SayProblem(problem, snackbar, onTryAgain = model::tryAgain)
    val bars = WindowInsets.safeDrawing
    Column(Modifier.fillMaxSize().background(Ink.ground.resolve()).semantics { testTagsAsResourceId = true }) {
        // What it says can stay for long, so it has a place of its own under the page: over it, it would hide the session's dock and
        // setup's button. The page leaves the system bar at the bottom to it meanwhile.
        val saying = snackbar.currentSnackbarData != null
        val taken = if (saying) bars.only(WindowInsetsSides.Bottom) else WindowInsets()
        Box(Modifier.weight(1f).consumeWindowInsets(taken)) {
            Page(model, arguments, state)
        }
        SnackbarHost(
            snackbar,
            Modifier
                .align(Alignment.CenterHorizontally)
                .windowInsetsPadding(bars.only(WindowInsetsSides.Horizontal + WindowInsetsSides.Bottom)),
        ) { data ->
            Snackbar(
                data,
                modifier = Modifier.testTag("root.snackbar"),
                containerColor = Ink.text.resolve(),
                contentColor = Ink.ground.resolve(),
                actionColor = Ink.ground.resolve(),
            )
        }
    }
}

/**
 * Says what failed with the app open (P77), with Try again, until the model has nothing left of it: while it's tried again too, so a
 * second failure isn't taken for a success. The model keeps it, so a recreated activity says it again. Only a screen reader can
 * dismiss it before, and then it's said again when something more fails.
 */
@Composable
private fun SayProblem(
    problem: AppProblem?,
    snackbar: SnackbarHostState,
    onTryAgain: () -> Unit,
) {
    val resources by rememberUpdatedState(LocalResources.current)
    LaunchedEffect(problem) {
        if (problem == null) return@LaunchedEffect
        do {
            val words = resources.getString(problem.wordsRes())
            val again = resources.getString(SharedR.string.try_again)
            val result = snackbar.showSnackbar(words, actionLabel = again, duration = SnackbarDuration.Indefinite)
            if (result == SnackbarResult.ActionPerformed) onTryAgain()
        } while (result == SnackbarResult.ActionPerformed)
    }
}

/** What the status says to show. */
@Composable
private fun Page(
    model: LiftAppModel,
    arguments: LaunchArguments,
    state: AppState,
) {
    when (state) {
        AppState.Opening -> {
            Box(Modifier.fillMaxSize().background(Ink.ground.resolve()))
        }

        is AppState.Failed -> {
            Problem(state.problem, onRetry = model::refresh)
        }

        is AppState.Ready -> {
            if (state.status.onboarded) {
                MainScreen(
                    model,
                    initial = arguments.firstBackStack(),
                    sessionSheet = arguments.sessionSheet,
                    sessionLook = arguments.sessionLook,
                    arguments = arguments,
                )
            } else {
                // Held by the activity's ViewModel store: a recreate keeps the step and the answers.
                val onboarding =
                    viewModel {
                        OnboardingViewModel(
                            model,
                            arguments.onboardingStep,
                            { Locale.getDefault().toLanguageTag() },
                        )
                    }
                OnboardingFlow(onboarding)
            }
        }
    }
}

/** What a problem says, here and in the sheet it happened in: whether something wasn't saved, or wasn't read. */
@StringRes
internal fun AppProblem.wordsRes(): Int = if (write) R.string.root_write_problem else R.string.root_read_problem

/**
 * The back stack a launch starts on: Today, and with `-startSession` the session's page over it. A debug launch that goes
 * on to `-sessionAt summary` has finished its session, so there is no page to open: the summary comes from the status (F16).
 */
private fun LaunchArguments.firstBackStack(): List<NavKey> =
    if (startSession && sessionAt != "summary") listOf(TodayKey, SessionKey) else listOf(TodayKey)

/** A store that wouldn't open or read: what happened in words, and a way to try again. */
@Composable
private fun Problem(
    problem: BridgeProblem,
    onRetry: () -> Unit,
) {
    Box(Modifier.fillMaxSize().background(Ink.ground.resolve()), contentAlignment = Alignment.Center) {
        Column(
            Modifier
                .safeDrawingPadding()
                .widthIn(max = MAX_CONTENT_WIDTH)
                .verticalScroll(rememberScrollState())
                .padding(24.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            BasicText(
                stringResource(
                    if (problem == BridgeProblem.NewerData) R.string.root_newer_data else R.string.root_problem,
                ),
                modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite },
                style = TextStyle(fontSize = 17.sp, lineHeight = 24.sp, color = Ink.text.resolve()),
            )
            // A newer file won't change by trying again, until the app is updated; the button is still there, since
            // an update that lands while the app is open is read on the next try.
            InkButton(
                stringResource(SharedR.string.try_again),
                enabled = true,
                testTag = "root.retry",
                onClick = onRetry,
            )
        }
    }
}
