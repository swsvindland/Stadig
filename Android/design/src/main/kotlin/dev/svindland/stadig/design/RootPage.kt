package dev.svindland.stadig.design

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.onSizeChanged

/**
 * What an app's window holds: the [page] with its tab bar, if it has one ([InkNavigation], inside [page]); [problem], what couldn't be saved
 * or read, under them; and [undo], what the last action did, over the page. An app's root is this, and says both by handing them over:
 * null is nothing to say.
 *
 * A problem can stay for long, so it has a place of its own. Over the page it would hide a session's dock, or setup's button. Whichever
 * of the two is lowest keeps clear of the system's bar and the keyboard, and only that one: a page pads for `safeDrawing` whatever is
 * under it. It's told the problem's height, 0 while there's none, for what goes by the window's.
 *
 * What was done is said on a snackbar, which stands on the tabs, on an app's row over them, or on the page's own foot where there are
 * neither. It knows nothing of what else is there: a page with a field at its foot, or a sheet over the page, says where it stands with
 * an [UndoPlace].
 *
 * What a button was over comes under the finger as its message goes: the dock or a tab for the problem's Dismiss, a row for Undo. The
 * second tap of a double tap would press it, so nothing here takes one then.
 */
@Composable
fun RootPage(
    problem: RootProblem?,
    undo: UndoMessage?,
    modifier: Modifier = Modifier,
    page: @Composable (problemHeight: Int) -> Unit,
) {
    val bars = WindowInsets.safeDrawing
    var problemHeight by remember { mutableIntStateOf(0) }
    val done = rememberUpdatedState(undo)
    val places = remember { UndoPlaces(done) }
    Column(modifier.fillMaxSize()) {
        val taken = if (problem == null) WindowInsets() else bars.only(WindowInsetsSides.Bottom)
        val height = if (problem == null) 0 else problemHeight
        // The problem's words and its buttons are its height: another that has the same moves nothing.
        val said = problem?.let { it.words to it.tryAgain?.label }
        val steady = Modifier.ignoringSecondTap(said ?: Unit, fromTheFirst = false)
        CompositionLocalProvider(LocalUndoPlaces provides places) {
            UndoPlace(Modifier.weight(1f).consumeWindowInsets(taken).then(steady)) { page(height) }
        }
        problem?.let {
            ProblemBar(
                it,
                Modifier
                    .align(Alignment.CenterHorizontally)
                    .windowInsetsPadding(bars.only(WindowInsetsSides.Horizontal + WindowInsetsSides.Bottom))
                    .onSizeChanged { size -> problemHeight = size.height },
            )
        }
    }
}
