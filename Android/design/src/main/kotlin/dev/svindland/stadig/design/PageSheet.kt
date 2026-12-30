package dev.svindland.stadig.design

import androidx.activity.compose.BackHandler
import androidx.activity.compose.LocalOnBackPressedDispatcherOwner
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.wrapContentHeight
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.BottomSheetDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.SheetState
import androidx.compose.material3.SheetValue
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.SaveableStateHolder
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshots.Snapshot
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.input.key.KeyEvent
import androidx.compose.ui.input.key.onKeyEvent
import androidx.compose.ui.input.nestedscroll.NestedScrollConnection
import androidx.compose.ui.input.nestedscroll.NestedScrollSource
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.FirstBaseline
import androidx.compose.ui.layout.LastBaseline
import androidx.compose.ui.layout.layout
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.paneTitle
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.offset
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch

/**
 * How a sheet goes down by itself: its [state], and what it was asked to do once it's down. Every sheet with a button that ends it
 * uses one, or that button cuts it off, and the second tap of a double tap lands on the page behind.
 *
 * A sheet that has come up and is moving takes any touch on it for a drag at once, and a drag stops the motion it was in. So it
 * [takesDrags] only while it isn't going down: that same second tap would leave it up, with what it was asked for undone. Nor does it on
 * its way up.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Stable
class SheetClosing internal constructor(
    val state: SheetState,
    private val scope: CoroutineScope,
) {
    private var hiding: Job? = null
    private var asked: (() -> Unit)? = null

    /** What sees to it that a sheet that grew or shrank on its way up gets to its place. */
    private var placing: Job? = null

    /** Where it belonged when it was last measured ([measured]). */
    private var place: Int? = null

    /** False from when the sheet is asked to go down: nothing on it is to stop that, or to be done as well. */
    var takesGestures by mutableStateOf(true)
        private set

    /**
     * For every sheet's `sheetGesturesEnabled`: once it has come up, and until it's asked to go down.
     *
     * Material keeps the handle from being dragged before that, but not what's in the sheet from being scrolled, and a finger that lets go
     * of a scroll has the sheet settle as after a drag. In most frames of the opening that was out of the window: the sheet closed, with
     * nobody asking for it.
     */
    val takesDrags get() = takesGestures && state.isVisible

    /**
     * Hides the sheet with its own motion, and then does [then]. While it goes down for one tap, another does nothing. A finger that had
     * the sheet already can keep it up: then [then] is forgotten, or swiping the sheet away later would do it.
     */
    fun close(then: () -> Unit) = goDown(whatever = false, then)

    /** As [close], for a sheet that's done and has nothing more to offer: it goes down whatever holds it up. */
    internal fun closeDone(then: () -> Unit) = goDown(whatever = true, then)

    private fun goDown(
        whatever: Boolean,
        then: () -> Unit,
    ) {
        if (hiding?.isActive == true) return
        asked = then
        takesGestures = false
        hiding =
            scope.launch {
                while (!hide()) {
                    // By the next frame it can be told what stopped it. Back is on its way down with it, and says when it's there.
                    withFrameNanos {}
                    if (state.isAnimationRunning && state.targetValue == SheetValue.Hidden) return@launch
                    if (!whatever) {
                        asked = null
                        takesGestures = true
                        return@launch
                    }
                }
                finish()
            }
    }

    /** Whether the sheet got all the way down, and wasn't stopped by a finger or by another motion. */
    private suspend fun hide(): Boolean =
        try {
            state.hide()
            true
        } catch (stopped: CancellationException) {
            // The page took the sheet away (the session ended), and it's not asked to do anything.
            if (!currentCoroutineContext().isActive) throw stopped
            false
        }

    /**
     * For `onDismissRequest`: the sheet was swiped away or backed out of, which is [otherwise], unless it was going down already. Back
     * then only takes the motion over, and what was asked for is still done.
     */
    fun dismissed(otherwise: () -> Unit) {
        // One asked for in the frame that took the sheet down would have it up again, after its owner was told that it's gone.
        placing?.cancel()
        if (asked == null) otherwise() else finish()
    }

    /**
     * Where the sheet belongs once it's up, from the top of the room it has, each time it's measured ([standsAtTheFoot]). What's in it
     * changes its height as an answer comes, and a keyboard takes room from under it, which Material keeps clear outside of what's in it.
     *
     * Material works out the new place then and there, but puts the sheet there only if nothing is moving it. What's moving it is started
     * over for the new place, unless this is its last frame: the end of one motion ends them all. The sheet would stay where it belonged
     * before, with its foot under the window's edge or the keyboard, or go out of the window with nobody told. So on its way up it's shown
     * again, which moves nothing that's in its place.
     *
     * A finger on the handle or the bar goes before that, and has the sheet settle where it's let go of. One that scrolls what's in it
     * doesn't, as in any opening. A keyboard that starts up in exactly the last frame is followed about half a second late, as Material
     * follows one that started before that.
     */
    internal fun measured(belongs: Int) {
        if (belongs == place) return
        place = belongs
        // Asked while the sheet is measured, which isn't to be done again for the answer.
        val isComingUp =
            Snapshot.withoutReadObservation { state.isAnimationRunning && state.targetValue == SheetValue.Expanded }
        if (isComingUp) placing = scope.launch { state.show() }
    }

    /** Does what was asked, once. */
    private fun finish() {
        val then = asked ?: return
        asked = {}
        then()
    }
}

/** A sheet that opens full height, and its way down. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun rememberSheetClosing(): SheetClosing {
    val state = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    val scope = rememberCoroutineScope()
    return remember(state, scope) { SheetClosing(state, scope) }
}

/**
 * On the own modifier of every `ModalBottomSheet`, with the [closing] whose state it has: the sheet stands on the window's foot, or on the
 * keyboard, whatever changes its height or its room as it opens ([SheetClosing.measured]), and its handle [takes no focus][handleTakesNoFocus].
 */
fun Modifier.standsAtTheFoot(closing: SheetClosing): Modifier =
    handleTakesNoFocus().layout { measurable, room ->
        val sheet = measurable.measure(room)
        closing.measured(room.maxHeight - sheet.height)
        layout(sheet.width, sheet.height) { sheet.place(0, 0) }
    }

/**
 * As tall as Material has it: the handle in the middle, and a fingertip's height to take it by. A body that has hardly any room can put
 * something of its own up there, beside the handle at the end, as the bar's word is at the start.
 */
val HANDLE_ROW = 48.dp

/** The handle, and what a finger that's after it takes beside it. */
val HANDLE_WIDTH = 48.dp

/** The widest a sheet's column gets, centred in a wide window, as iOS reads its sheets at 620 points. */
private val SHEET_MAX_WIDTH = 620.dp

/** How tall the part of a sheet over its foot is, which the keyboard and the foot leave it; 0 in anything else. */
internal val LocalSheetRoom = compositionLocalOf { 0 }

/**
 * A bottom sheet, as iOS's `inkSheet`: the bar with its one word at the start ([barLabel]), in the handle's own row, the [body], and a
 * [foot] with the one action, pinned under it and over the keyboard. The body lays itself out in what's left between the two: a list of
 * its own, say, that grows from the foot. One that's a column to scroll is a [PageSheet].
 *
 * It opens full height (its content is a page, not a few rows) and goes down with its own motion ([SheetClosing]): `close` hides it, and
 * then calls what it was asked to. [onDismiss] is the sheet being swiped away or backed out of. It's also what is called once what the
 * sheet was for is [done] and it has gone down by itself: cut off there, it would leave the second tap of a double tap to the page behind.
 *
 * What's under a finger can change with the tap that was made there: a menu or a picker closes ([CoversThePage]), or rows move as one
 * of them becomes something else, which is a new [step] of the sheet's. The second tap of a double tap does nothing to what came up.
 *
 * One sheet can have more pages than one, and [page] says which is up. One with another before it has [onBack], which goes there, and the
 * bar's word, Back and Escape do that. Only the first has none, and there they close the sheet, as a swipe down does from any of them. What
 * a page keeps with `rememberSaveable`, its scroll place too, is its own, and is there again when the page over it has gone. A page that was
 * gone back from is forgotten: opened again, it's new.
 *
 * [title] is what the page that's up is called, which a screen reader is told as the sheet comes up and as another page does: its focus is on
 * the bar's word then, and what the page is of would only be found by going on. Nothing is told without one.
 *
 * A keyboard's keys that nothing in the sheet has taken go to [onKey], which says whether it takes them: for one that's typed on
 * without a field.
 *
 * What's under it takes no second tap as it goes, where that holds them back by its [Covers]: a page, or a sheet with this one in its [body],
 * which stays as it was.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SheetFrame(
    tag: String,
    barLabel: String,
    barTag: String,
    onBar: () -> Unit,
    onDismiss: () -> Unit,
    done: Boolean = false,
    step: Any = Unit,
    page: String = "",
    onBack: (() -> Unit)? = null,
    title: String? = null,
    onKey: (KeyEvent) -> Boolean = { false },
    foot: @Composable ColumnScope.(close: (() -> Unit) -> Unit) -> Unit = {},
    body: @Composable BoxScope.(close: (() -> Unit) -> Unit) -> Unit,
) {
    val closing = rememberSheetClosing()
    val close = closing::close
    val covers = remember { Covers() }
    var room by remember { mutableIntStateOf(0) }
    val kept = keptOfEachPage(page, isFirst = onBack == null)
    CoversThePage()
    // An answered Undo is one more thing that has gone from under a finger.
    val there = listOf(page, step, covers.gone, LocalUndoPlaces.current?.answers)
    LaunchedEffect(done) { if (done) closing.closeDone(onDismiss) }
    ModalBottomSheet(
        onDismissRequest = { closing.dismissed(onDismiss) },
        modifier = Modifier.standsAtTheFoot(closing),
        sheetState = closing.state,
        sheetGesturesEnabled = closing.takesDrags,
        containerColor = Ink.ground.resolve(),
        dragHandle = {
            // Material closes the sheet by a tap on it, and a sheet that gets shorter brings it down under the finger.
            Box(
                Modifier.ignoringSecondTap(there, fromTheFirst = false).size(HANDLE_WIDTH, HANDLE_ROW),
                Alignment.Center,
            ) {
                BottomSheetDefaults.DragHandle()
            }
        },
    ) {
        // Asked before the sheet's own, which closes it. On its way down it's the sheet's again.
        BackHandler(enabled = onBack != null && closing.takesGestures) { onBack?.invoke() }
        val back = LocalOnBackPressedDispatcherOwner.current?.onBackPressedDispatcher
        Column(
            Modifier
                .testTag(tag)
                .semantics { if (title != null) paneTitle = title }
                .fillMaxWidth()
                .widthIn(max = SHEET_MAX_WIDTH)
                .align(Alignment.CenterHorizontally)
                .ignoringSecondTap(there, fromTheFirst = false)
                .pulledByAFingerOnly()
                .sheetKeys(back)
                .onKeyEvent(onKey)
                .navigationBarsPadding(),
        ) {
            // What's outside of the column hears nothing of the column's own hold on second taps.
            Column(Modifier.inTheHandlesRow().ignoringSecondTap(there, fromTheFirst = false)) {
                LostFocusPlace()
                // Each page has a word of its own, which doesn't take the focus of the one before.
                key(page) {
                    BarWord(barLabel, barTag) {
                        when {
                            onBack == null -> close(onBar)

                            // Going down, it goes as it is: the page before isn't what was asked for.
                            closing.takesGestures -> onBack()
                        }
                    }
                }
            }
            kept.SaveableStateProvider(page) {
                CompositionLocalProvider(LocalCovers provides covers) {
                    Box(Modifier.weight(1f, fill = false).onSizeChanged { room = it.height }) {
                        CompositionLocalProvider(LocalSheetRoom provides room) { body(close) }
                    }
                    Column(Modifier.withRoomRound()) { foot(close) }
                }
            }
        }
    }
}

/**
 * Goes round what a sheet holds. Material has the sheet follow what's left of any scroll once a page is at its end, and settle as the finger
 * lets go. A screen reader scrolls without one, a page at a time, and so do a wheel and, from Android 14 on, two fingers on a touchpad: the
 * sheet would stay where that had pulled it, with its foot out of sight. So it only follows what's touching the screen.
 */
@Composable
internal fun Modifier.pulledByAFingerOnly(): Modifier {
    val pull = remember { Pull() }
    return nestedScroll(pull).pointerInput(pull) {
        coroutineScope {
            var lifting: Job? = null
            awaitPointerEventScope {
                while (true) {
                    val isDown = awaitPointerEvent(PointerEventPass.Initial).changes.any { it.pressed }
                    if (isDown) {
                        lifting?.cancel()
                        pull.isTouched = true
                    } else if (pull.isTouched && lifting?.isActive != true) {
                        // The last of a drag is made after the finger has lifted, and before the next frame.
                        lifting =
                            launch {
                                withFrameNanos {}
                                pull.isTouched = false
                            }
                    }
                }
            }
        }
    }
}

/**
 * Takes what the sheet would be pulled down by. What's left at a page's foot isn't that, and whoever scrolls there is told that nothing moved:
 * Android's long screenshot goes on until it hears so. Nor is a fling: Material has it settle the sheet, and is told of its speed as before.
 */
private class Pull : NestedScrollConnection {
    var isTouched = false

    override fun onPostScroll(
        consumed: Offset,
        available: Offset,
        source: NestedScrollSource,
    ): Offset {
        if (isTouched || source != NestedScrollSource.UserInput) return Offset.Zero
        return Offset(0f, available.y.coerceAtLeast(0f))
    }
}

/**
 * Up beside the handle, which Material has over what a sheet holds, in a row of its own: the first line level with it, and any other under
 * that. Where one of the words is wider than there's room for beside it, at a large size of text, they have all the width under the handle.
 */
private fun Modifier.inTheHandlesRow(): Modifier =
    layout { measurable, room ->
        val beside = ((room.maxWidth - HANDLE_WIDTH.roundToPx()) / 2).coerceAtLeast(0)
        val fits = measurable.minIntrinsicWidth(Constraints.Infinity) <= beside
        // Beside it they have its height too. A keyboard can leave less than theirs under it, with a phone on its side.
        val up = if (fits && room.hasBoundedHeight) HANDLE_ROW.roundToPx() else 0
        val across = if (fits) beside else room.maxWidth
        val words = measurable.measure(room.copy(minWidth = 0, maxWidth = across, maxHeight = room.maxHeight + up))
        val otherLines = words[LastBaseline] - words[FirstBaseline]
        val top = if (fits) -(HANDLE_ROW.roundToPx() + words.height - otherLines) / 2 else 0
        layout(words.width, (words.height + top).coerceAtLeast(0)) { words.place(0, top) }
    }

/** Room round what stands still at a sheet's foot. With nothing there it takes none, which is a third of a field with a phone on its side. */
private fun Modifier.withRoomRound(): Modifier =
    layout { measurable, room ->
        val side = 16.dp.roundToPx()
        val over = 4.dp.roundToPx()
        val under = 12.dp.roundToPx()
        val foot = measurable.measure(room.offset(-2 * side, -over - under))
        val height = if (foot.height == 0) 0 else over + foot.height + under
        layout(foot.width + 2 * side, height) { foot.place(side, over) }
    }

@Composable
private fun BarWord(
    label: String,
    tag: String,
    onClick: () -> Unit,
) = BasicText(
    label,
    modifier =
        Modifier
            .heightIn(min = 48.dp)
            .testTag(tag)
            .clickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = 20.dp)
            .padding(vertical = 12.dp)
            .wrapContentHeight(),
    style =
        TextStyle(
            fontSize = 17.sp,
            fontWeight = FontWeight.Medium,
            color = LocalAccent.current.resolve(),
        ),
)

/** What the pages of a sheet keep, up to [page], which is the one that's up. */
@Composable
private fun keptOfEachPage(
    page: String,
    isFirst: Boolean,
): SaveableStateHolder {
    val kept = rememberSaveableStateHolder()
    val upTo = rememberSaveable { arrayListOf<String>() }
    // After the page that went has been kept, as it always is on its way out.
    LaunchedEffect(page, isFirst) {
        val before = if (isFirst) 0 else upTo.indexOf(page).takeIf { it >= 0 } ?: upTo.size
        val gone = upTo.drop(before) - page
        while (upTo.size > before) upTo.removeAt(upTo.lastIndex)
        upTo += page
        gone.forEach(kept::removeState)
    }
    return kept
}

/** What a sheet has over its foot, as a column that scrolls. */
@Composable
fun SheetColumn(
    modifier: Modifier = Modifier,
    content: @Composable ColumnScope.() -> Unit,
) = Column(
    modifier
        .verticalScroll(rememberScrollState())
        .padding(horizontal = 16.dp)
        .padding(bottom = 12.dp),
    verticalArrangement = Arrangement.spacedBy(12.dp),
    content = content,
)

/** A [SheetFrame] whose [body] is a column that scrolls, each page from its own place. */
@Composable
fun PageSheet(
    tag: String,
    barLabel: String,
    barTag: String,
    onBar: () -> Unit,
    onDismiss: () -> Unit,
    done: Boolean = false,
    step: Any = Unit,
    page: String = "",
    onBack: (() -> Unit)? = null,
    title: String? = null,
    onKey: (KeyEvent) -> Boolean = { false },
    foot: @Composable ColumnScope.(close: (() -> Unit) -> Unit) -> Unit = {},
    body: @Composable ColumnScope.(close: (() -> Unit) -> Unit) -> Unit,
) = SheetFrame(tag, barLabel, barTag, onBar, onDismiss, done, step, page, onBack, title, onKey, foot) { close ->
    SheetColumn { body(close) }
}
