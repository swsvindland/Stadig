package dev.svindland.stadig.lift.sheets

import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.runtime.Composable
import androidx.compose.ui.res.stringResource
import dev.svindland.stadig.design.MessageButton
import dev.svindland.stadig.design.PageSheet
import dev.svindland.stadig.design.SheetProblem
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
 * [step] is what of the sheet, as it changes, puts other rows under the finger that changed it.
 */
@Composable
internal fun <Screen> TodaySheetPage(
    state: SheetState<Screen>,
    name: String,
    onClose: () -> Unit,
    step: (Screen) -> Any = {},
    foot: @Composable (Screen) -> Unit,
    content: @Composable ColumnScope.(Screen) -> Unit,
) {
    val screen = state.screen
    val problem = state.problem
    if (screen == null && problem == null) return
    PageSheet(
        tag = "$name.sheet",
        barLabel = stringResource(SharedR.string.sheet_cancel),
        barTag = "$name.cancel",
        onBar = onClose,
        onDismiss = onClose,
        done = state.done,
        step = screen?.let(step) ?: Unit,
        foot = { if (screen != null) foot(screen) },
    ) {
        if (problem != null) {
            SheetProblem(
                problem,
                stringResource(problem.wordsRes()),
                "$name.problem",
                trying = state.isEnding,
                tryAgain = MessageButton(stringResource(SharedR.string.try_again), "$name.retry", problem.again),
            )
        }
        if (screen != null) content(screen)
    }
}

/** Save, at the foot of one of these. */
@Composable
internal fun SheetSave(
    name: String,
    enabled: Boolean,
    onSave: () -> Unit,
) = SharedSheetSave(stringResource(SharedR.string.sheet_save), "$name.save", enabled, onSave)
