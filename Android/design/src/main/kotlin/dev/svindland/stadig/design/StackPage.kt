package dev.svindland.stadig.design

import androidx.compose.foundation.layout.Box
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.testTag

/**
 * A page of an app's back stack, which takes what's pressed only while it's [onTop]. One that's closed goes on fading for 0.7 seconds over
 * the page that comes back, and a tap by then is meant for that one: it would change something here that nobody sees change. So it takes no
 * touch, no Enter or space, and nothing of a screen reader's or a switch's. Nor does the page under it get any of them: a touch ends here,
 * as on a page that's still there. What this one does as it goes, saving what's on it, it does all the same.
 *
 * A page that Back's gesture draws aside is on top until it's let go of, and takes what it always does.
 *
 * A keyboard's focus comes along to it from the page that goes, as it opens and as it's back. That's to a place of the page's own
 * ([FocusAside]): there may be nothing on it yet, and what's first there can be far over where the page was left. Where it [beginsWithBack],
 * and that's there by then, it goes on to that, which is in sight however far down the page is.
 */
@Composable
fun StackPage(
    onTop: () -> Boolean,
    beginsWithBack: Boolean = true,
    content: @Composable () -> Unit,
) {
    val isOnTop = onTop()
    val takes by rememberUpdatedState(onTop)
    val focus = rememberReadersFocus()
    val aside = remember { FocusAside() }
    val wayBack = remember { FocusRequester() }
    // Before what has it goes with the other page, so that nobody's own next move is undone.
    LaunchedEffect(focus, isOnTop) {
        if (isOnTop && focus.keysAreLost() && !(beginsWithBack && wayBack.requestFocus())) aside.take()
    }
    // An action is asked of what a reader was told is there, so for a reader the page has to be gone. Its mark is for the tests.
    val gone = if (isOnTop) Modifier else Modifier.clearAndSetSemantics { testTag = "page.leaving" }
    Box(
        Modifier
            .pointerInput(Unit) {
                awaitPointerEventScope {
                    while (true) {
                        // The first pass goes from the outside in, so what's taken in it reaches nothing on the page.
                        val event = awaitPointerEvent(PointerEventPass.Initial)
                        if (!takes()) event.changes.forEach { it.consume() }
                    }
                }
            }
            // Any other key goes on: Back is one, and Tab goes to the page that's there now.
            .onPreviewKeyEvent { it.key in PRESSES && !takes() }
            .then(aside.place)
            .focusRequester(wayBack)
            .then(gone),
        propagateMinConstraints = true,
    ) { content() }
}

/**
 * Back from a page that has been closed: a screen reader's focus went with that page, and a keyboard's too. Both go to the [row] of the one
 * under it that opened it, by its [readersPlace]. One that's on something there is still, a tab beside the pages say, stays there.
 */
fun ReadersFocus.comesBackFromAPage(row: String) {
    // First, as TalkBack follows a keyboard's focus: with both on, the row is where it is already.
    sendTheKeysToIfLost(row)
    goToIfLost(row)
}

/** The keys that press what has the focus. */
private val PRESSES = setOf(Key.Enter, Key.NumPadEnter, Key.DirectionCenter, Key.Spacebar)
