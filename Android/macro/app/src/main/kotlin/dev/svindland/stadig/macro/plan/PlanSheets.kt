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
 * What a start came to, or that the sheet couldn't be read ([unread]), at the top of the sheet that's in front: the root's own message
 * is behind it. [name] is the sheet's in the test tags.
 */
@Composable
internal fun PlanSheetProblem(
    state: MacroPlanSheetsState,
    unread: BridgeProblem?,
    isReading: Boolean,
    name: String,
    model: MacroPlanSheetsViewModel,
) {
    val problem = state.problem
    val tryAgain = stringResource(R.string.try_again)
    if (problem != null) {
        SheetProblem(
            about = problem,
            words = ReceiptText.failed(problem, planShows = true, strings()) ?: return,
            testTag = "$name.problem",
            trying = state.isStarting,
            tryAgain =
                MessageButton(tryAgain, "$name.tryAgain") { model.tryAgain(problem) }.takeIf { problem.again != null },
            dismiss =
                MessageButton(stringResource(R.string.root_dismiss), "$name.dismiss") { model.dismiss(problem) },
        )
    } else if (unread != null) {
        SheetProblem(
            about = unread,
            words = stringResource(R.string.plan_problem),
            testTag = "$name.unread",
            trying = isReading,
            tryAgain = MessageButton(tryAgain, "$name.retry", model::retry),
        )
    }
}
