package dev.svindland.stadig.macro.plan

import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.res.stringResource
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.MessageButton
import dev.svindland.stadig.design.SheetProblem
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.shared.MacroPlanSheetsState
import dev.svindland.stadig.macro.shared.MacroPlanSheetsViewModel
import dev.svindland.stadig.macro.shared.ReceiptText
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.macro.shared.R as SharedR

/** Replan, or "Choose a different phase", over whichever page asked for it. The phases are over Replan when it was that. */
@Composable
fun PlanSheets(model: MacroPlanSheetsViewModel) {
    val state by model.state.collectAsStateWithLifecycle()
    if (state.replan != null) {
        ReplanSheet(state, model)
    } else if (state.chooser != null) {
        PhaseChooserSheet(state, model)
    }
}

/**
 * What a start came to, that the sheet couldn't be read ([unread]), or that what it showed [has changed][hasChanged], at the top of the
 * sheet that's in front: the root's own message is behind it. [name] is the sheet's in the test tags.
 */
@Composable
internal fun PlanSheetProblem(
    state: MacroPlanSheetsState,
    unread: BridgeProblem?,
    isReading: Boolean,
    hasChanged: Boolean,
    name: String,
    model: MacroPlanSheetsViewModel,
) {
    val problem = state.problem
    val tryAgain = stringResource(R.string.try_again)
    val dismiss = stringResource(R.string.root_dismiss)
    if (problem != null) {
        SheetProblem(
            about = problem,
            words = ReceiptText.failed(problem, planShows = true, strings()) ?: return,
            testTag = "$name.problem",
            trying = state.isStarting,
            tryAgain =
                MessageButton(tryAgain, "$name.tryAgain") { model.tryAgain(problem) }.takeIf { state.canTryAgain },
            dismiss = MessageButton(dismiss, "$name.dismiss") { model.dismiss(problem) },
        )
    } else if (unread != null) {
        SheetProblem(
            about = unread,
            words = stringResource(R.string.plan_problem),
            testTag = "$name.unread",
            trying = isReading,
            tryAgain = MessageButton(tryAgain, "$name.retry", model::retry),
        )
    } else if (hasChanged) {
        SheetProblem(
            about = name,
            words = stringResource(SharedR.string.receipt_plan_changed_here),
            testTag = "$name.changed",
            trying = false,
            tryAgain = null,
            dismiss = MessageButton(dismiss, "$name.dismiss", model::dismissChange),
        )
    }
}
