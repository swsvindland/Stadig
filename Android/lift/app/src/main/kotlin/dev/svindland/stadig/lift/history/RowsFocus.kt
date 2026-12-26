package dev.svindland.stadig.lift.history

import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusDirection
import androidx.compose.ui.focus.FocusManager
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.platform.LocalFocusManager

/**
 * A keyboard's focus on rows that can be deleted. Android gives the focus of what has gone to the first thing on the page. In History
 * that's Back, and the next Enter would leave the page.
 */
internal class RowsFocus(
    private val page: FocusManager,
) {
    /** The row it's on, if it's on one. */
    private var row: String? = null

    private var gone = false

    /** The focus has come to the row with [id], or has left it. */
    fun moved(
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
     * They're under each other, or [across].
     */
    fun leave(
        id: String,
        rows: List<String>,
        across: Boolean = false,
    ) {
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

    /** Whether it was on the only row there was, which has gone: it's for what comes in the place of the rows. True once. */
    fun isFree(): Boolean = gone.also { gone = false }
}

/** Goes on the row with [id], one of those that [focus] is on. */
internal fun Modifier.followedBy(
    focus: RowsFocus,
    id: String,
): Modifier = onFocusChanged { focus.moved(id, it.hasFocus) }

@Composable
internal fun rememberRowsFocus(): RowsFocus {
    val page = LocalFocusManager.current
    return remember(page) { RowsFocus(page) }
}
