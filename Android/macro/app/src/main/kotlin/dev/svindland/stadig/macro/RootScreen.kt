package dev.svindland.stadig.macro

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.testTagsAsResourceId
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.createSavedStateHandle
import androidx.lifecycle.viewModelScope
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.MessageButton
import dev.svindland.stadig.design.RootPage
import dev.svindland.stadig.design.RootProblem
import dev.svindland.stadig.design.TextLayoutDirection
import dev.svindland.stadig.design.UndoMessage
import dev.svindland.stadig.design.ignoringSecondTap
import dev.svindland.stadig.design.pageScroll
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.macro.log.logFormat
import dev.svindland.stadig.macro.onboarding.OnboardingFlow
import dev.svindland.stadig.macro.plan.TargetsSheet
import dev.svindland.stadig.macro.shared.MacroAppModel
import dev.svindland.stadig.macro.shared.MacroAppState
import dev.svindland.stadig.macro.shared.MacroNews
import dev.svindland.stadig.macro.shared.MacroOnboardingViewModel
import dev.svindland.stadig.macro.shared.MacroProblem
import dev.svindland.stadig.macro.shared.MacroTargetsViewModel
import dev.svindland.stadig.macro.shared.MacroWaysIn
import dev.svindland.stadig.macro.shared.ReceiptMoments
import dev.svindland.stadig.macro.shared.ReceiptText
import dev.svindland.stadig.swift.BridgeProblem
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.mapNotNull
import kotlinx.coroutines.launch
import java.util.Locale

/** The widest the content gets: on a tablet, a desktop window or an unfolded phone it sits centred at this (iOS's readable width). */
internal val MAX_CONTENT_WIDTH = 560.dp

/**
 * The app's root: what the model's status says to show. Reading it is the plain Ink page; a store that won't open is
 * said in words with Try again (never setup laid over it); a person who hasn't set up gets setup, and one who has gets the
 * main screen, which goes by [clock] for how long the app has been away and follows [waysIn]. Test tags are exposed as resource ids here, for UI
 * automation.
 */
@Composable
fun RootScreen(
    model: MacroAppModel,
    arguments: LaunchArguments,
    lastTab: LastTab = LastTab.NONE,
    clock: () -> Long = System::currentTimeMillis,
    waysIn: MacroWaysIn? = null,
) {
    val state by model.state.collectAsStateWithLifecycle()
    TextLayoutDirection {
        RootContent(model, arguments, state, lastTab, clock, waysIn)
    }
}

/**
 * The page, and what there is to say of the last write and of what failed, whichever page asked. The model holds both until they've been
 * said, put right or let go of, so a screen made again says them again.
 */
@Composable
private fun RootContent(
    model: MacroAppModel,
    arguments: LaunchArguments,
    state: MacroAppState,
    lastTab: LastTab,
    clock: () -> Long,
    waysIn: MacroWaysIn?,
) {
    val problem by model.problem.collectAsStateWithLifecycle()
    val news by model.news.collectAsStateWithLifecycle()
    // Kept, so that a screen made again says from the first what it said before.
    var planShows by rememberSaveable { mutableStateOf(false) }
    val room = remember { RoomForTheField() }
    RootPage(
        problem?.let { said(it, planShows, model) }.whereThereIsRoom(room),
        news?.let { said(it, model) },
        Modifier
            .background(Ink.ground.resolve())
            .onSizeChanged { room.window = it.height }
            .semantics { testTagsAsResourceId = true },
    ) {
        CompositionLocalProvider(LocalRoomForTheField provides room) {
            Page(model, arguments, state, lastTab, clock, waysIn, onPlanShows = { planShows = it })
        }
    }
}

/** What the status says to show. */
@Composable
private fun Page(
    model: MacroAppModel,
    arguments: LaunchArguments,
    state: MacroAppState,
    lastTab: LastTab,
    clock: () -> Long,
    waysIn: MacroWaysIn?,
    onPlanShows: (Boolean) -> Unit,
) {
    when (state) {
        MacroAppState.Opening -> {
            Box(Modifier.fillMaxSize().background(Ink.ground.resolve()))
        }

        is MacroAppState.Failed -> {
            Problem(state.problem, onRetry = model::refresh)
        }

        is MacroAppState.Ready -> {
            val onboarded = state.status.onboarded
            // The tab bar comes up where setup's last button was, whose own guard has gone with it. Around both, this one holds only
            // as setup gives way, and never as the app opens.
            Box(Modifier.fillMaxSize().ignoringSecondTap(onboarded, fromTheFirst = false)) {
                if (onboarded) {
                    MainScreen(model, arguments, clock, lastTab, onPlanShows, waysIn = waysIn)
                } else {
                    // Setup ends on Today, wherever the app was left before.
                    LaunchedEffect(lastTab) { lastTab.forget() }
                    // Nothing is left to follow once it's done.
                    LaunchedEffect(waysIn) { waysIn?.each {} }
                    Setup(model, arguments)
                }
            }
        }
    }
}

/** Setup, with the person's own targets over its last step. */
@Composable
private fun Setup(
    model: MacroAppModel,
    arguments: LaunchArguments,
) {
    // Both are held by the activity's ViewModel store: a recreate keeps the step and the answers, and the numbers.
    val setup = model.sinceTheErase { onboarding(model, arguments) }
    val targets = model.sinceTheErase { MacroTargetsViewModel(model, createSavedStateHandle()) }
    if (arguments.sheet == "targets") {
        var done by rememberSaveable { mutableStateOf(false) }
        LaunchedEffect(Unit) {
            if (done) return@LaunchedEffect
            val last = setup.state.mapNotNull { it.screen }.first { it.step == "start" }
            done = true
            targets.open(last.answers, setup::finishWith)
        }
    }
    OnboardingFlow(setup, onSetTargets = { targets.open(it, setup::finishWith) })
    TargetsSheet(targets)
}

/** What failed while the app was open, or was refused. There's no Try again on what Swift has said it wouldn't change. */
@Composable
private fun said(
    problem: MacroProblem,
    planShows: Boolean,
    model: MacroAppModel,
): RootProblem {
    val again = MessageButton(stringResource(R.string.try_again), "root.tryAgain") { model.tryAgain(problem) }
    return RootProblem(
        about = problem,
        words = ReceiptText.failed(problem, planShows, strings()) ?: stringResource(R.string.root_read_problem),
        testTag = "root.problem",
        dismiss = MessageButton(stringResource(R.string.root_dismiss), "root.dismiss") { model.dismiss(problem) },
        tryAgain = again.takeIf { problem.again != null },
    )
}

/** What the last write did, with its Undo if it has one. What there are no words for is let go of at once: it's never seen to go. */
@Composable
private fun said(
    news: MacroNews,
    model: MacroAppModel,
): UndoMessage? {
    val format = logFormat()
    val words =
        ReceiptText.line(
            news.receipt,
            format.strings,
            format.numbers,
            ReceiptMoments(format::relative, format::time, format::onItsDay),
        )
    if (words == null) {
        LaunchedEffect(news) { model.shown(news) }
        return null
    }
    return UndoMessage(
        about = news,
        words = words,
        undo = stringResource(R.string.root_undo).takeIf { news.receipt.undo != null },
        undoFromARow = ReceiptText.undoDeleting(news.receipt, format.strings),
        dismiss = stringResource(R.string.root_dismiss),
        onUndo = { model.undo(news) },
        onGone = { model.shown(news) },
        row = news.row,
    )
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
                .pageScroll()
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
