package dev.svindland.stadig.macro

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.widthIn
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
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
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
import androidx.lifecycle.viewModelScope
import androidx.lifecycle.viewmodel.compose.viewModel
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.TextLayoutDirection
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.macro.onboarding.OnboardingFlow
import dev.svindland.stadig.macro.shared.MacroAppModel
import dev.svindland.stadig.macro.shared.MacroAppState
import dev.svindland.stadig.macro.shared.MacroOnboardingViewModel
import dev.svindland.stadig.swift.BridgeProblem
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import java.util.Locale

/** The widest the content gets: on a tablet, a desktop window or an unfolded phone it sits centred at this (iOS's readable width). */
internal val MAX_CONTENT_WIDTH = 560.dp

/**
 * The app's root: what the model's status says to show. Reading it is the plain Ink page; a store that won't open is
 * said in words with Try again (never setup laid over it); a person who hasn't set up gets setup, and one who has gets the
 * main screen. Test tags are exposed as resource ids here, for UI automation.
 */
@Composable
fun RootScreen(
    model: MacroAppModel,
    arguments: LaunchArguments,
) {
    val state by model.state.collectAsStateWithLifecycle()
    TextLayoutDirection {
        RootContent(model, arguments, state)
    }
}

@Composable
private fun RootContent(
    model: MacroAppModel,
    arguments: LaunchArguments,
    state: MacroAppState,
) {
    // A read that fails while the app is open is said over what is already there, with Try again. The model's problems have no
    // replay, so this collects from the first frame, whatever the state.
    val snackbar = remember { SnackbarHostState() }
    val words = stringResource(R.string.root_read_problem)
    val again = stringResource(R.string.try_again)
    LaunchedEffect(model) {
        model.problems.collectLatest {
            val result = snackbar.showSnackbar(words, actionLabel = again, duration = SnackbarDuration.Long)
            if (result == SnackbarResult.ActionPerformed) model.refresh()
        }
    }
    Box(Modifier.fillMaxSize().semantics { testTagsAsResourceId = true }) {
        when (state) {
            MacroAppState.Opening -> {
                Box(Modifier.fillMaxSize().background(Ink.ground.resolve()))
            }

            is MacroAppState.Failed -> {
                Problem(state.problem, onRetry = model::refresh)
            }

            is MacroAppState.Ready -> {
                if (state.status.onboarded) {
                    MainScreen(model)
                } else {
                    // Held by the activity's ViewModel store: a recreate keeps the step and the answers.
                    OnboardingFlow(viewModel { onboarding(model, arguments) })
                }
            }
        }
        SnackbarHost(snackbar, Modifier.align(Alignment.BottomCenter).safeDrawingPadding()) { data ->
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
 * Setup's ViewModel, on a debug launch's step when it names one. The start needs a weight, so it's reached from the weight's
 * step with 82 kg filled in, as iOS's `-onboardingStep start` has it.
 */
private fun onboarding(
    model: MacroAppModel,
    arguments: LaunchArguments,
): MacroOnboardingViewModel {
    // The phone's own: the window's is the text's, and Swift goes by the phone's region.
    val locale = { arguments.locale ?: Locale.getDefault().toLanguageTag() }
    val firstStep = arguments.onboardingStep
    if (firstStep != "start") return MacroOnboardingViewModel(model, firstStep, locale)
    return MacroOnboardingViewModel(model, "weight", locale).also { setup ->
        setup.viewModelScope.launch {
            setup.state.first { it.screen != null }
            setup.change { it.copy(weightUnit = "kg", weightText = "82") }
            setup.next("weight")
        }
    }
}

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
                stringResource(R.string.try_again),
                enabled = true,
                testTag = "root.retry",
                onClick = onRetry,
            )
        }
    }
}
