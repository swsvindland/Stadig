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
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch

/**
 * How a sheet goes down by itself: its [state], and what it was asked to do once it's down. Every sheet with a button that ends it
 * uses one, or that button cuts it off, and the second tap of a double tap lands on the page behind.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Stable
class SheetClosing internal constructor(
    val state: SheetState,
    private val scope: CoroutineScope,
) {
    private var hiding: Job? = null
    private var asked: (() -> Unit)? = null

    /** Hides the sheet with its own motion, and then does [then]. While it goes down for one tap, another does nothing. */
    fun close(then: () -> Unit) {
        if (hiding?.isActive == true) return
        asked = then
        hiding = scope.launch { state.hide() }
        // Only a sheet that went down calls on: one the page took away (the session ended) is not asked to do anything.
        hiding?.invokeOnCompletion { if (it == null) finish() }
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

/**
 * A page in a bottom sheet, as iOS's `inkSheet`: the bar with its one word at the start ([barLabel]), the
 * [body] scrolling, and a [foot] with the one action, pinned under it. Opens full height (its content is a page, not a few rows)
 * and goes down with its own motion ([SheetClosing]): `close` hides it, and then calls what it was asked to.
 * [onDismiss] is the sheet being swiped away or backed out of. It's also what is called once what the sheet was for is [done] and it
 * has gone down by itself: cut off there, it would leave the second tap of a double tap to the page behind.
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
    foot: @Composable ColumnScope.(close: (() -> Unit) -> Unit) -> Unit = {},
    body: @Composable ColumnScope.(close: (() -> Unit) -> Unit) -> Unit,
) {
    val closing = rememberSheetClosing()
    val close = closing::close
    LaunchedEffect(done) { if (done) close(onDismiss) }
    ModalBottomSheet(
        onDismissRequest = { closing.dismissed(onDismiss) },
        sheetState = closing.state,
        containerColor = Ink.ground.resolve(),
    ) {
        Column(
            Modifier
                .testTag(tag)
                .fillMaxWidth()
                .widthIn(max = SHEET_MAX_WIDTH)
                .align(Alignment.CenterHorizontally)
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
                    .verticalScroll(rememberScrollState())
                    .padding(horizontal = 16.dp)
                    .padding(bottom = 12.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                body(close)
            }
            Column(Modifier.padding(horizontal = 16.dp).padding(top = 4.dp, bottom = 12.dp)) { foot(close) }
        }
    }
}
