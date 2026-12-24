package dev.svindland.stadig.lift

import androidx.annotation.StringRes
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.SnackbarDefaults
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.onSizeChanged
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
import dev.svindland.stadig.design.ignoringSecondTap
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

/** What the message under the page takes of the window's height, in pixels; 0 while there's none. */
internal val LocalMessageHeight = compositionLocalOf { 0 }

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
    val problem by model.problem.collectAsStateWithLifecycle()
    val bars = WindowInsets.safeDrawing
    Column(Modifier.fillMaxSize().background(Ink.ground.resolve()).semantics { testTagsAsResourceId = true }) {
        // What it says can stay for long, so it has a place of its own under the page: over it, it would hide the session's dock and
        // setup's button. Whichever of the two is lowest keeps clear of the system bar and the keyboard, and only that one.
        val taken = if (problem == null) WindowInsets() else bars.only(WindowInsetsSides.Bottom)
        // The page moves under the finger as the message comes and goes: the second tap of a double tap on Dismiss would land on the
        // dock and log a set. There's nothing to hold back before the first message.
        var moved by remember { mutableStateOf(false) }
        if (problem != null) moved = true
        val steady = if (moved) Modifier.ignoringSecondTap(problem?.write ?: Unit) else Modifier
        var messageHeight by remember { mutableIntStateOf(0) }
        Box(Modifier.weight(1f).consumeWindowInsets(taken).then(steady)) {
            CompositionLocalProvider(LocalMessageHeight provides if (problem == null) 0 else messageHeight) {
                Page(model, arguments, state)
            }
        }
        problem?.let {
            // A new one each time something fails, so a screen reader says it again.
            key(it) {
                ProblemBar(
                    it,
                    onDismiss = model::dismiss,
                    onTryAgain = model::tryAgain,
                    Modifier
                        .ignoringSecondTap(it)
                        .align(Alignment.CenterHorizontally)
                        .windowInsetsPadding(bars.only(WindowInsetsSides.Horizontal + WindowInsetsSides.Bottom))
                        .onSizeChanged { size -> messageHeight = size.height },
                )
            }
        }
    }
}

/**
 * Says what failed with the app open (P77) for as long as the model has any of it: until it's put right, or the person dismisses it.
 * It stays while it's tried again, so a second failure isn't taken for a success, and a recreated activity shows it too. The buttons
 * go under the words where both don't fit beside them. A tap made as it comes was meant for what was there before it.
 */
@Composable
private fun ProblemBar(
    problem: AppProblem,
    onDismiss: () -> Unit,
    onTryAgain: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val ground = Ink.ground.resolve()
    // Not material3's Snackbar: it sets the first line at one height whatever the text size, which at the largest is against its edge.
    Surface(
        modifier
            .testTag("root.problem")
            .padding(12.dp)
            .widthIn(max = 600.dp)
            .fillMaxWidth(),
        shape = SnackbarDefaults.shape,
        color = Ink.text.resolve(),
        contentColor = ground,
    ) {
        FlowRow(
            Modifier.padding(start = 16.dp, top = 4.dp, end = 4.dp, bottom = 4.dp),
            horizontalArrangement = Arrangement.End,
            itemVerticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                stringResource(problem.wordsRes()),
                Modifier
                    .weight(1f)
                    .padding(top = 8.dp, end = 8.dp, bottom = 8.dp)
                    .semantics { liveRegion = LiveRegionMode.Polite },
                style = MaterialTheme.typography.bodyMedium,
            )
            FlowRow(horizontalArrangement = Arrangement.End) {
                val colors = ButtonDefaults.textButtonColors(contentColor = ground)
                TextButton(onDismiss, Modifier.testTag("root.dismiss"), colors = colors) {
                    Text(stringResource(R.string.root_dismiss))
                }
                TextButton(onTryAgain, Modifier.testTag("root.tryAgain"), colors = colors) {
                    Text(stringResource(SharedR.string.try_again))
                }
            }
        }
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
