package dev.svindland.stadig.design

import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusDirection
import androidx.compose.ui.focus.FocusManager
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.semantics.semantics
import kotlinx.coroutines.flow.drop
import kotlinx.coroutines.flow.filterNotNull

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

    /** Where the reader's was to go when a row last went, and which row that was. */
    private var place: String? = null
    private var left: String? = null

    /**
     * The page's own, if it doesn't draw all of them: has a row be where it can be drawn, or with null what's in the rows' place. It's asked
     * for the one that a focus goes to, now and as a message is answered, and not while that stays on something else.
     */
    var bring: (row: String?) -> Unit = {}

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

    /** Called as the row with [id] opens a menu of its own: the reader's is back on it once that has gone, unless the row is to [leave]. */
    fun opens(id: String) = reader.comesBackTo(id)

    /**
     * The same as what has [id] opens a sheet that can take it from the page, back to the [place] that it turns out to be by then: a reader's
     * focus, and a keyboard's if it was on that.
     */
    fun opens(
        id: String,
        place: () -> String,
    ) = reader.comesBackTo(withTheKeys = row == id, place)

    /**
     * Called before the row with [id] goes from [rows], which are in their order: takes the focus on to the next, or from the last back.
     * They're under each other, or [across]. A row can be swiped away too, a reader's with two fingers. Neither focus is on it then, and
     * each stays where it is.
     *
     * Of several that go at once [rows] has only the one with [id]. The reader's focus can be on a button that deletes them and goes with them,
     * and not on a row: that's the place it goes [from].
     */
    fun leave(
        id: String,
        rows: List<String>,
        across: Boolean = false,
        from: String = id,
    ) {
        val at = rows.indexOf(id)
        val next = rows.getOrNull(at + 1) ?: rows.getOrNull(at - 1) ?: IN_THEIR_PLACE
        place = next
        left = id
        val goesOn = !reader.isApartFrom(from, next)
        if (goesOn) reader.goTo(next, left = from)
        moveOn(id, rows, across)
        if (goesOn) bringTo(next)
    }

    private fun bringTo(place: String) {
        if (reader.isThere()) bring(place.takeIf { it != IN_THEIR_PLACE })
    }

    /** The same for a keyboard's focus. */
    private fun moveOn(
        id: String,
        rows: List<String>,
        across: Boolean,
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

    /**
     * A message has been answered by a button of its own, which had the reader's focus and goes with it. Undo and Dismiss both do that. The
     * place is only for the row that went last from here: a message can be about something else, deleted in a sheet or on another page. One
     * that's about no row sends the focus back by itself, to where that was, which can be a row here.
     */
    internal fun answered(press: UndoPress) {
        press.from?.let(bring)
        val gone = left ?: return
        val next = place
        if (press.row != gone || next == null) return
        reader.goTo(next, gone)
        bringTo(next)
    }

    /** A message has come up, by now as high as it is: what the reader's went to stays clear of it. */
    internal fun staysInSight() {
        val next = place ?: return
        reader.staysInSightOn(next, left) { bringTo(next) }
    }

    /** What was in the rows' place has gone from the page, as the last of them has come back: it wasn't deleted, or not for good. */
    internal fun cameBack() {
        val back = left
        if (place != IN_THEIR_PLACE || back == null) return
        place = back
        reader.goToIfLost(back)
    }

    /** Whether a keyboard's was on the only row there was, which has gone: it's for what comes in the place of the rows. True once. */
    internal fun isFree(): Boolean = gone.also { gone = false }
}

/** Goes on the row with [id], one of those that [focus] is on: on what's said of it, and not on a box around that. */
fun Modifier.followedBy(
    focus: RowsFocus,
    id: String,
): Modifier = onFocusChanged { focus.moved(id, it.hasFocus) }.semantics { this[ReadersPlace] = id }

/** Goes on what the [focus] is for once the last of the rows has gone, and the page is [empty]. It can be there for that alone, or always. */
@Composable
fun Modifier.inTheRowsPlace(
    focus: RowsFocus,
    empty: Boolean = true,
): Modifier {
    val here = remember { FocusRequester() }
    LaunchedEffect(focus, empty) { if (empty && focus.isFree()) here.requestFocus() }
    DisposableEffect(focus) { onDispose(focus::cameBack) }
    return focusRequester(here).semantics { this[ReadersPlace] = IN_THEIR_PLACE }
}

private const val IN_THEIR_PLACE = "in the rows' place"

@Composable
fun rememberRowsFocus(): RowsFocus {
    val page = LocalFocusManager.current
    val reader = rememberReadersFocus()
    val places = LocalUndoPlaces.current
    val focus = remember(page, reader) { RowsFocus(page, reader) }
    if (places != null) {
        LaunchedEffect(focus, places) {
            snapshotFlow { places.press }.drop(1).filterNotNull().collect(focus::answered)
        }
        LaunchedEffect(focus, places) {
            // One that takes another's place can be as high, and say the same.
            snapshotFlow { places.message.value?.about to places.covered }.collect { (about, covered) ->
                if (about != null && covered > 0) focus.staysInSight()
            }
        }
    }
    return focus
}
