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
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.launch

/** The widest a sheet's column gets, centred in a wide window, as iOS reads its sheets at 620 points. */
private val SHEET_MAX_WIDTH = 620.dp

/**
 * A page in a bottom sheet, as iOS's `inkSheet`: the bar with its one word at the start ([barLabel]), the
 * [body] scrolling, and a [foot] with the one action, pinned under it. Opens full height (its content is a page, not a few rows)
 * and goes down with its own motion: [close] hides it, and then calls what it was asked to, so a pick doesn't cut the sheet off.
 * [onDismiss] is the sheet being swiped away or backed out of.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun PageSheet(
    tag: String,
    barLabel: String,
    barTag: String,
    onBar: () -> Unit,
    onDismiss: () -> Unit,
    foot: @Composable ColumnScope.(close: (() -> Unit) -> Unit) -> Unit = {},
    body: @Composable ColumnScope.(close: (() -> Unit) -> Unit) -> Unit,
) {
    val state = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    val scope = rememberCoroutineScope()
    val close: (() -> Unit) -> Unit = { then ->
        // Only a sheet that went down calls on: one the page took away (the session ended) is not asked to do anything.
        scope.launch { state.hide() }.invokeOnCompletion { if (it == null) then() }
    }
    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = state,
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
