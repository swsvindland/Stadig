package dev.svindland.stadig.lift.sheets

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.InkSecondaryButton
import dev.svindland.stadig.design.PageSheet
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.lift.shared.AppProblem
import dev.svindland.stadig.lift.shared.SheetState
import dev.svindland.stadig.lift.wordsRes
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
        if (problem != null) SheetProblem(problem, name, trying = state.isEnding)
        if (screen != null) content(screen)
    }
}

/** What the sheet couldn't do, and Try again. The page's message is behind the sheet, and what failed may be a long way down this one. */
@Composable
private fun SheetProblem(
    problem: AppProblem,
    name: String,
    trying: Boolean,
) {
    val focus = LocalFocusManager.current
    val place = remember { BringIntoViewRequester() }
    LaunchedEffect(problem, trying) { if (!trying) place.bringIntoView() }
    Column(Modifier.bringIntoViewRequester(place), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        BasicText(
            stringResource(problem.wordsRes()),
            modifier = Modifier.testTag("$name.problem").semantics { liveRegion = LiveRegionMode.Polite },
            style = TextStyle(fontSize = 15.sp, lineHeight = 21.sp, color = Ink.bad.resolve()),
        )
        InkSecondaryButton(
            stringResource(SharedR.string.try_again),
            testTag = "$name.retry",
            enabled = !trying,
            // As Save: what's typed in a field goes ahead of what is tried again.
            onClick = {
                focus.clearFocus()
                problem.again()
            },
        )
    }
}

/** Save, at a sheet's foot. A field that's being typed in is let go of first: a tap doesn't take the focus from it. */
@Composable
internal fun SheetSave(
    name: String,
    enabled: Boolean,
    onSave: () -> Unit,
) {
    val focus = LocalFocusManager.current
    InkButton(
        stringResource(SharedR.string.sheet_save),
        enabled = enabled,
        testTag = "$name.save",
        onClick = {
            focus.clearFocus()
            onSave()
        },
    )
}
