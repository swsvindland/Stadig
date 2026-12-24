package dev.svindland.stadig.design

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.MutableIntState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity

/** Where [InkTabBar] says how much of the page's foot it takes, in pixels, for the snackbar to stand on it. */
internal val LocalTabBarRoom = staticCompositionLocalOf<MutableIntState?> { null }

/**
 * What an app's window holds: the [page] with its tab bar, if it has one ([InkTabBar], inside [page]); [problem], what couldn't be saved
 * or read, under them; and [undo], what the last action did, over the page and on whatever is at its foot. An app's root is this, and
 * says both by handing them over: null is nothing to say.
 *
 * A problem can stay for long, so it has a place of its own. Over the page it would hide a session's dock, or setup's button. Whichever
 * of the two is lowest keeps clear of the system's bar and the keyboard, and only that one: a page pads for `safeDrawing` whatever is
 * under it. It's told the problem's height, 0 while there's none, for what goes by the window's.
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
    var answers by remember { mutableIntStateOf(0) }
    val tabBar = remember { mutableIntStateOf(0) }
    val density = LocalDensity.current
    val overTheTabs = remember(density) { BottomPadding { with(density) { tabBar.intValue.toDp() } } }
    Column(modifier.fillMaxSize()) {
        val taken = if (problem == null) WindowInsets() else bars.only(WindowInsetsSides.Bottom)
        // The problem's words are its height: another that says the same moves nothing. A snackbar moves nothing as it comes, and two
        // things logged one right after the other are two taps.
        val places = problem?.words to answers
        val height = if (problem == null) 0 else problemHeight
        Box(Modifier.weight(1f).consumeWindowInsets(taken).ignoringSecondTap(places, fromTheFirst = false)) {
            CompositionLocalProvider(LocalTabBarRoom provides tabBar) {
                page(height)
            }
            UndoSnackbarHost(
                undo,
                onAnswer = { answers++ },
                Modifier
                    .align(Alignment.BottomCenter)
                    .padding(overTheTabs)
                    .consumeWindowInsets(overTheTabs)
                    .windowInsetsPadding(bars.only(WindowInsetsSides.Horizontal + WindowInsetsSides.Bottom)),
            )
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
