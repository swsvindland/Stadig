package dev.svindland.stadig.design

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.verticalScroll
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
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch

/**
 * How a sheet goes down by itself: its [state], and what it was asked to do once it's down. Every sheet with a button that ends it
 * uses one, or that button cuts it off, and the second tap of a double tap lands on the page behind.
 *
 * A sheet that's moving takes any touch on it for a drag at once, and a drag stops the motion it was in. So it [takesGestures] only
 * while it isn't going down: that same second tap would leave it up, with what it was asked for undone.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Stable
class SheetClosing internal constructor(
    val state: SheetState,
    private val scope: CoroutineScope,
) {
    private var hiding: Job? = null
    private var asked: (() -> Unit)? = null

    /** For `sheetGesturesEnabled`: false from when the sheet is asked to go down. */
    var takesGestures by mutableStateOf(true)
        private set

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
        if (asked == null) otherwise() else finish()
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

/** The widest a sheet's column gets, centred in a wide window, as iOS reads its sheets at 620 points. */
private val SHEET_MAX_WIDTH = 620.dp

/** How tall the part of a sheet that scrolls is, which the keyboard and the foot leave it; 0 in anything else. */
internal val LocalSheetRoom = compositionLocalOf { 0 }

/**
 * A page in a bottom sheet, as iOS's `inkSheet`: the bar with its one word at the start ([barLabel]), the
 * [body] scrolling, and a [foot] with the one action, pinned under it. Opens full height (its content is a page, not a few rows)
 * and goes down with its own motion ([SheetClosing]): `close` hides it, and then calls what it was asked to.
 * [onDismiss] is the sheet being swiped away or backed out of. It's also what is called once what the sheet was for is [done] and it
 * has gone down by itself: cut off there, it would leave the second tap of a double tap to the page behind.
 *
 * What's under a finger can change with the tap that was made there: a menu or a picker closes ([CoversThePage]), or rows move as one
 * of them becomes something else, which is a new [step] of the sheet's. The second tap of a double tap does nothing to what came up.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun PageSheet(
    tag: String,
    barLabel: String,
    barTag: String,
    onBar: () -> Unit,
    onDismiss: () -> Unit,
    done: Boolean = false,
    step: Any = Unit,
    foot: @Composable ColumnScope.(close: (() -> Unit) -> Unit) -> Unit = {},
    body: @Composable ColumnScope.(close: (() -> Unit) -> Unit) -> Unit,
) {
    val closing = rememberSheetClosing()
    val close = closing::close
    val covers = remember { Covers() }
    var room by remember { mutableIntStateOf(0) }
    LaunchedEffect(done) { if (done) closing.closeDone(onDismiss) }
    ModalBottomSheet(
        onDismissRequest = { closing.dismissed(onDismiss) },
        sheetState = closing.state,
        sheetGesturesEnabled = closing.takesGestures,
        containerColor = Ink.ground.resolve(),
    ) {
        Column(
            Modifier
                .testTag(tag)
                .fillMaxWidth()
                .widthIn(max = SHEET_MAX_WIDTH)
                .align(Alignment.CenterHorizontally)
                .ignoringSecondTap(step to covers.gone, fromTheFirst = false)
                .imePadding()
                .navigationBarsPadding(),
        ) {
            BasicText(
                barLabel,
                modifier =
                    Modifier
                        .heightIn(min = 48.dp)
                        .testTag(barTag)
                        .clickable(role = Role.Button) { close(onBar) }
                        .padding(horizontal = 20.dp)
                        .padding(vertical = 12.dp),
                style =
                    TextStyle(
                        fontSize = 17.sp,
                        fontWeight = FontWeight.Medium,
                        color = LocalAccent.current.resolve(),
                    ),
            )
            Column(
                Modifier
                    .weight(1f, fill = false)
                    .onSizeChanged { room = it.height }
                    .verticalScroll(rememberScrollState())
                    .padding(horizontal = 16.dp)
                    .padding(bottom = 12.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                CompositionLocalProvider(LocalCovers provides covers, LocalSheetRoom provides room) { body(close) }
            }
            Column(Modifier.padding(horizontal = 16.dp).padding(top = 4.dp, bottom = 12.dp)) { foot(close) }
        }
    }
}
