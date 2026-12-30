package dev.svindland.stadig.lift

import androidx.activity.compose.ReportDrawn
import androidx.annotation.StringRes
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
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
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
import dev.svindland.stadig.design.MessageButton
import dev.svindland.stadig.design.RootPage
import dev.svindland.stadig.design.RootProblem
import dev.svindland.stadig.design.TextLayoutDirection
import dev.svindland.stadig.design.UndoMessage
import dev.svindland.stadig.design.ignoringSecondTap
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.lift.exercise.ExerciseKey
import dev.svindland.stadig.lift.health.LiftHealth
import dev.svindland.stadig.lift.onboarding.OnboardingFlow
import dev.svindland.stadig.lift.settings.FocusKey
import dev.svindland.stadig.lift.settings.GymKey
import dev.svindland.stadig.lift.settings.OutsideKey
import dev.svindland.stadig.lift.settings.ProfileKey
import dev.svindland.stadig.lift.settings.SettingsKey
import dev.svindland.stadig.lift.settings.SourcesKey
import dev.svindland.stadig.lift.shared.AppState
import dev.svindland.stadig.lift.shared.LiftAppModel
import dev.svindland.stadig.lift.shared.LiftLinks
import dev.svindland.stadig.lift.shared.OnboardingViewModel
import dev.svindland.stadig.swift.AppProblem
import dev.svindland.stadig.swift.BridgeProblem
import kotlinx.coroutines.flow.MutableStateFlow
import java.util.Locale
import dev.svindland.stadig.lift.shared.R as SharedR

/** The widest the problem's text gets, as on the other screens. */
private val MAX_CONTENT_WIDTH = 560.dp

/** What the message under the page takes of the window's height, in pixels; 0 while there's none. */
internal val LocalMessageHeight = compositionLocalOf { 0 }

/**
 * The app's root: what the model's status says to show. Reading it is the plain Ink page; a store that won't open is
 * said in words with Try again (never onboarding laid over it); a person who hasn't set up gets onboarding, and one who
 * has gets the main screen, which follows [links], and whose pull on Today is [onPull]. [health] is the rounds with Health Connect, for setup
 * and Settings; without them neither speaks of it. Test tags are exposed as resource ids here, for UI automation.
 */
@Composable
fun RootScreen(
    model: LiftAppModel,
    arguments: LaunchArguments,
    links: LiftLinks? = null,
    onPull: suspend () -> Unit = {},
    health: LiftHealth? = null,
) {
    val state by model.state.collectAsStateWithLifecycle()
    TextLayoutDirection {
        RootContent(model, arguments, links, onPull, health, state)
    }
}

@Composable
private fun RootContent(
    model: LiftAppModel,
    arguments: LaunchArguments,
    links: LiftLinks?,
    onPull: suspend () -> Unit,
    health: LiftHealth?,
    state: AppState,
) {
    val problem by model.problem.collectAsStateWithLifecycle()
    val restoring by model.data.restoring.collectAsStateWithLifecycle()
    val said =
        problem?.let {
            val again = MessageButton(stringResource(SharedR.string.try_again), "root.tryAgain", model::tryAgain)
            RootProblem(
                it,
                stringResource(it.wordsRes()),
                testTag = "root.problem",
                dismiss = MessageButton(stringResource(R.string.root_dismiss), "root.dismiss", model::dismiss),
                tryAgain = if (it.canTryAgain && !restoring) again else null,
            )
        }
    val deleted by model.deleted.collectAsStateWithLifecycle()
    val undo =
        deleted?.let {
            UndoMessage(
                about = it,
                words = stringResource(R.string.root_deleted),
                undo = stringResource(R.string.root_undo),
                dismiss = stringResource(R.string.root_dismiss),
                onUndo = { model.undo(it) },
                onGone = { model.gone(it) },
                row = it.id,
            )
        }
    val root = Modifier.background(Ink.ground.resolve()).semantics { testTagsAsResourceId = true }
    RootPage(said, undo, root) { problemHeight ->
        CompositionLocalProvider(LocalMessageHeight provides problemHeight) {
            Page(model, arguments, links, onPull, health, state)
        }
    }
}

/** What the status says to show. */
@Composable
private fun Page(
    model: LiftAppModel,
    arguments: LaunchArguments,
    links: LiftLinks?,
    onPull: suspend () -> Unit,
    health: LiftHealth?,
    state: AppState,
) {
    when (state) {
        AppState.Opening -> {
            Box(Modifier.fillMaxSize().background(Ink.ground.resolve()))
        }

        is AppState.Failed -> {
            // As on Today: a start that ends here has ended.
            ReportDrawn()
            Problem(state.problem, onRetry = model::refresh)
        }

        is AppState.Ready -> {
            // Setup's last button gives its place to the tabs, and the second tap of a double tap would open the one under it. The
            // button's own guard goes with the button. Around both, this one holds then and never on a launch.
            Box(Modifier.ignoringSecondTap(state.status.onboarded, fromTheFirst = false)) {
                if (state.status.onboarded) {
                    MainScreen(
                        model,
                        arguments,
                        initial = arguments.firstPages(),
                        sessionSheet = arguments.sessionSheet,
                        sessionLook = arguments.sessionLook,
                        links = links,
                        onPull = onPull,
                        health = health,
                    )
                } else {
                    // There's nothing to start yet, and the end of setup isn't to start what was asked for before it.
                    LaunchedEffect(links) { links?.each {} }
                    // Held by the activity's ViewModel store: a recreate keeps the step and the answers.
                    val onboarding =
                        viewModel {
                            OnboardingViewModel(
                                model,
                                arguments.onboardingStep,
                                { Locale.getDefault().toLanguageTag() },
                                health?.sync?.canBeHad ?: MutableStateFlow(false),
                            )
                        }
                    OnboardingFlow(onboarding, health = health)
                }
            }
        }
    }
}

/** What a problem says, here and in the sheet it happened in: whether something wasn't saved, or wasn't read, or that the app is too old. */
@StringRes
internal fun AppProblem.wordsRes(): Int =
    when {
        inTheSession -> R.string.root_session_problem
        problem == BridgeProblem.NewerData -> R.string.root_newer_data
        write -> R.string.root_write_problem
        else -> R.string.root_read_problem
    }

/**
 * The pages a launch starts on, for [MainScreen] to put on its stacks: Today, with `-todayPage` the assessment's or the steps' over it, with `-tab plan`
 * Plan (and `-planPage`'s page over it, or `-exercise`'s), with `-tab progress` Progress (and Your shape or History) or with `-tab body`
 * Body (and Proportions), with `-openSettings` Settings (and `-settingsPage`'s) over Today, and with `-startSession` the session's page
 * over them all. A debug launch that goes on to `-sessionAt summary` has finished its session, so there is no page to open: the summary
 * comes from the status (F16).
 */
internal fun LaunchArguments.firstPages(): List<NavKey> =
    buildList {
        add(TodayKey)
        if (todayPage == "assessment") add(AssessmentKey)
        if (todayPage == "steps") add(StepsKey)
        if (opensPlan) {
            add(PlanKey)
            // A day opens from Plan itself, once that has been read and knows which.
            if (planPage == "why") add(PlanWhyKey)
            if (planPage == "days") add(PlanDaysKey)
            exercise?.let { add(ExerciseKey(it)) }
        }
        if (opensProgress) {
            add(ProgressKey)
            if (yourShape) add(ShapeKey)
            // The newest session opens from History itself, once that has been read and knows which.
            if (history || sessionDetail) add(HistoryKey)
        }
        if (opensBody) {
            add(BodyKey)
            if (proportions) add(ProportionsKey)
            if (photos) add(PhotosKey)
        }
        // Last of the tabs' pages: the last is the one that shows.
        if (openSettings) {
            add(SettingsKey)
            when (settingsPage) {
                "profile" -> add(ProfileKey)
                "outside" -> add(OutsideKey(adding = addActivity))
                "gym" -> add(GymKey)
                "focus" -> add(FocusKey(fromPlan = false))
                "sources" -> add(SourcesKey)
            }
        }
        if (startSession && sessionAt != "summary") add(SessionKey)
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
                stringResource(SharedR.string.try_again),
                enabled = true,
                testTag = "root.retry",
                onClick = onRetry,
            )
        }
    }
}
