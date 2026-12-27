package dev.svindland.stadig.macro.amount

import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.runtime.Composable
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEvent
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.type

/** What a sheet's frame is given of what it's for, where that can also be a page of the logger's sheet: an amount, and a quick add. */
internal class SheetPage(
    val barLabel: String,
    val barTag: String,
    /** What a screen reader is told that it is, as it comes up. */
    val title: String,
    /** What it's for is done, or its food has gone. */
    val done: Boolean,
    /** There's something on it yet: until then it has no day to be another. */
    val isRead: Boolean,
    /** What was set on it is on its way in, and nothing more is taken. */
    val isOut: Boolean,
    val step: Any,
    val onKey: (KeyEvent) -> Boolean = { false },
    val foot: @Composable ColumnScope.() -> Unit,
    val body: @Composable BoxScope.() -> Unit,
)

/**
 * A keyboard's Return is Save wherever nothing in the sheet has a use for it: a button that has the focus is pressed by it. It [saves] on
 * the release, as a button does, so that the press is over before the sheet goes, and has to refuse what the button would. iOS's amount
 * has that. Its quick add hasn't, so there it's Android's own.
 */
internal fun returned(
    event: KeyEvent,
    saves: () -> Unit,
): Boolean {
    val isReturn = event.key == Key.Enter || event.key == Key.NumPadEnter
    if (isReturn && event.type == KeyEventType.KeyUp) saves()
    return isReturn
}
