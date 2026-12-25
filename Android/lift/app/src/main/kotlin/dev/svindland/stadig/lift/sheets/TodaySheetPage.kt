package dev.svindland.stadig.lift.sheets

import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.runtime.Composable
import androidx.compose.ui.res.stringResource
import dev.svindland.stadig.design.MessageButton
import dev.svindland.stadig.design.PageSheet
import dev.svindland.stadig.design.SheetProblem
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.shared.AppProblem
import dev.svindland.stadig.lift.shared.SheetState
import dev.svindland.stadig.lift.wordsRes
import dev.svindland.stadig.design.SheetSave as SharedSheetSave
import dev.svindland.stadig.lift.shared.R as SharedR

/** A save, an end or a delete is on its way, or has worked: the buttons that ask for one wait. */
internal val SheetState<*>.isEnding: Boolean
    get() = saving || done

/**
 * One of Today's sheets as its [state] stands: Cancel, what's in it, and its [foot]. There's nothing of it until Swift has opened it,
 * or couldn't. [name] is what its identifiers begin with ("lifeMode").
 *
 * However it goes down, by a swipe, Back, Cancel or being done, [onClose] is told once it has: until then the page takes it to be open,
 * and asks about the sauna only after.
 *
 * A sheet with a page of its own over its first names it in [page], and goes back from it by [onBack]: Cancel is Back there.
 *
 * [step] is what of the sheet, as it changes, puts other rows under the finger that changed it. [onDismissProblem] lets go of what can't
 * be tried again.
 */
@Composable
internal fun <Screen> TodaySheetPage(
    state: SheetState<Screen>,
    name: String,
    onClose: () -> Unit,
    onDismissProblem: () -> Unit,
    step: (Screen) -> Any = {},
    page: String = "",
    onBack: (() -> Unit)? = null,
    foot: @Composable (Screen) -> Unit,
    content: @Composable ColumnScope.(Screen) -> Unit,
) {
    val screen = state.screen
    val problem = state.problem
    if (screen == null && problem == null) return
    PageSheet(
        tag = "$name.sheet",
        barLabel = stringResource(if (onBack == null) SharedR.string.sheet_cancel else R.string.session_back),
        barTag = "$name.cancel",
        onBar = onClose,
        onDismiss = onClose,
        done = state.done,
        step = screen?.let(step) ?: Unit,
        page = page,
        onBack = onBack,
        foot = { if (screen != null) foot(screen) },
    ) {
        if (problem != null) {
            ProblemOnSheet(problem, name, trying = state.isEnding, onDismissProblem.takeIf { screen != null })
        }
        if (screen != null) content(screen)
    }
}

/**
 * What a sheet couldn't do, and the one thing there is to do about it: try again, or put it away where that can't work ([onDismiss], null
 * for a sheet with nothing else on it, which there's only to close).
 */
@Composable
internal fun ProblemOnSheet(
    problem: AppProblem,
    name: String,
    trying: Boolean,
    onDismiss: (() -> Unit)?,
) = SheetProblem(
    problem,
    stringResource(problem.wordsRes()),
    "$name.problem",
    trying,
    tryAgain =
        if (problem.canTryAgain) {
            MessageButton(stringResource(SharedR.string.try_again), "$name.retry", problem.again)
        } else {
            null
        },
    dismiss =
        if (onDismiss != null && !problem.canTryAgain) {
            MessageButton(stringResource(R.string.root_dismiss), "$name.dismiss", onDismiss)
        } else {
            null
        },
)

/** Save, at the foot of one of these. */
@Composable
internal fun SheetSave(
    name: String,
    enabled: Boolean,
    onSave: () -> Unit,
) = SharedSheetSave(stringResource(SharedR.string.sheet_save), "$name.save", enabled, onSave)
