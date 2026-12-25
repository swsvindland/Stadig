package dev.svindland.stadig.lift.plan

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.res.stringResource
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.CoversThePage
import dev.svindland.stadig.design.PageSheet
import dev.svindland.stadig.design.SheetHeading
import dev.svindland.stadig.lift.shared.PlanDayViewModel
import dev.svindland.stadig.lift.shared.ProgramSwapScreen
import dev.svindland.stadig.lift.shared.SheetState
import dev.svindland.stadig.lift.sheets.ProblemOnSheet
import dev.svindland.stadig.lift.sheets.SwapOptions
import dev.svindland.stadig.lift.sheets.isEnding
import dev.svindland.stadig.lift.shared.R as SharedR

private const val TAG = "programSwap"

/**
 * Swaps a day's lift for the rest of the block (iOS's `ProgramSwapSheet`): the best fits in the person's gym, each with why it fits. The
 * sheet waits for the one that's picked to be saved, so that what couldn't be is said on it. Each opening is a sheet of its own.
 */
@Composable
internal fun ProgramSwapSheet(model: PlanDayViewModel) {
    val state = model.swap.collectAsStateWithLifecycle().value ?: return
    key(state.opening) {
        // There's nothing of it until Swift has answered, or couldn't. Once up it goes down by itself, though the lift has gone meanwhile.
        val shows = state.screen?.current != null || state.problem != null
        var up by remember { mutableStateOf(shows) }
        LaunchedEffect(shows) { if (shows) up = true }
        if (shows || up) {
            CoversThePage()
            Sheet(state, model)
        } else {
            LaunchedEffect(state.done) { if (state.done) model.closeSwap() }
        }
    }
}

@Composable
private fun Sheet(
    state: SheetState<ProgramSwapScreen>,
    model: PlanDayViewModel,
) {
    val screen = state.screen
    val current = screen?.current
    PageSheet(
        tag = "$TAG.sheet",
        barLabel = stringResource(SharedR.string.sheet_cancel),
        barTag = "$TAG.cancel",
        onBar = model::closeSwap,
        onDismiss = model::closeSwap,
        done = state.done,
        step = (current != null) to (state.problem != null),
    ) {
        state.problem?.let {
            ProblemOnSheet(
                it,
                TAG,
                trying = state.isEnding,
                onDismiss = model::dismissProblem.takeIf { current != null },
            )
        }
        if (screen == null || current == null) return@PageSheet
        SheetHeading(eyebrow = stringResource(SharedR.string.plan_swap_eyebrow), title = current)
        SwapOptions(
            stringResource(SharedR.string.plan_swap_fits),
            screen.options,
            TAG,
            enabled = !state.isEnding,
            model::swapTo,
        )
    }
}
