package dev.svindland.stadig.design

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusDirection
import androidx.compose.ui.focus.FocusManager
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.semantics

/**
 * The focus on rows that can be deleted, a keyboard's and a screen reader's. Android gives the focus of what has gone to the first thing
 * on the page. In History that's Back, and the next Enter would leave the page.
 */
class RowsFocus internal constructor(
    private val page: FocusManager,
    private val reader: ReadersFocus,
) {
    /** The row a keyboard's is on, if it's on one. */
    private var row: String? = null

    private var gone = false

    /** A keyboard's focus has come to the row with [id], or has left it. */
    internal fun moved(
        id: String,
        isHere: Boolean,
    ) {
        if (isHere) {
            row = id
        } else if (row == id) {
            row = null
        }
    }

    /**
     * Called before the row with [id] goes from [rows], which are in their order: takes the focus on to the next, or from the last back.
     * They're under each other, or [across]. A screen reader's was on this row or on its menu, or there would have been no Delete. A
     * keyboard's can be anywhere on the page, since a row can be swiped away too.
     */
    fun leave(
        id: String,
        rows: List<String>,
        across: Boolean = false,
    ) {
        val at = rows.indexOf(id)
        reader.goTo(rows.getOrNull(at + 1) ?: rows.getOrNull(at - 1) ?: IN_THEIR_PLACE)
        if (row != id) return
        gone = rows.size == 1
        if (gone) return
        val (back, on) =
            if (across) {
                FocusDirection.Previous to FocusDirection.Next
            } else {
                FocusDirection.Up to FocusDirection.Down
            }
        page.moveFocus(if (id == rows.last()) back else on)
    }

    /** Whether a keyboard's was on the only row there was, which has gone: it's for what comes in the place of the rows. True once. */
    internal fun isFree(): Boolean = gone.also { gone = false }
}

/** Goes on the row with [id], one of those that [focus] is on: on what's said of it, and not on a box around that. */
fun Modifier.followedBy(
    focus: RowsFocus,
    id: String,
): Modifier = onFocusChanged { focus.moved(id, it.hasFocus) }.semantics { this[ReadersPlace] = id }

/** Goes on what the [focus] is for once the last of the rows has gone, and the page is [empty]. */
@Composable
fun Modifier.inTheRowsPlace(
    focus: RowsFocus,
    empty: Boolean = true,
): Modifier {
    val here = remember { FocusRequester() }
    LaunchedEffect(focus, empty) { if (empty && focus.isFree()) here.requestFocus() }
    return focusRequester(here).semantics { this[ReadersPlace] = IN_THEIR_PLACE }
}

private const val IN_THEIR_PLACE = "in the rows' place"

@Composable
fun rememberRowsFocus(): RowsFocus {
    val page = LocalFocusManager.current
    val view = LocalView.current
    val scope = rememberCoroutineScope()
    return remember(page, view) { RowsFocus(page, ReadersFocus(view, scope)) }
}
