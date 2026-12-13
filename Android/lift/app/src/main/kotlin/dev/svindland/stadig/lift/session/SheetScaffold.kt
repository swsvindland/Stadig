package dev.svindland.stadig.lift.session

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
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
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Eyebrow
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkSecondaryButton
import dev.svindland.stadig.design.LocalAccent
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.lift.R
import kotlinx.coroutines.launch

/** The widest a sheet's column gets, centred in a wide window, as iOS reads its sheets at 620 points. */
private val SHEET_MAX_WIDTH = 620.dp

/**
 * A page of the session in a bottom sheet, as iOS's `inkSheet`: the bar with its one word at the start ([barLabel]), the
 * [body] scrolling, and a [foot] with the one action, pinned under it. Opens full height (its content is a page, not a few rows)
 * and goes down with its own motion: [close] hides it, and then calls what it was asked to, so a pick doesn't cut the sheet off.
 * [onDismiss] is the sheet being swiped away or backed out of.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun PageSheet(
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

/** A sheet's heading: the eyebrow in the accent over the title, and an optional line of detail. */
@Composable
internal fun SheetHeading(
    eyebrow: String?,
    title: String,
    modifier: Modifier = Modifier,
    detail: String? = null,
) {
    Column(modifier.fillMaxWidth().padding(horizontal = 4.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        if (eyebrow != null) Eyebrow(eyebrow, color = LocalAccent.current.resolve())
        BasicText(
            title,
            modifier = Modifier.semantics { heading() },
            style =
                TextStyle(
                    fontSize = 30.sp,
                    lineHeight = 34.sp,
                    fontWeight = FontWeight.Bold,
                    letterSpacing = (-0.8).sp,
                    color = Ink.text.resolve(),
                ),
        )
        if (detail != null) {
            BasicText(detail, style = TextStyle(fontSize = 15.sp, lineHeight = 20.sp, color = Ink.text2.resolve()))
        }
    }
}

/** A section's eyebrow, with a line at its end where there is one ("None", "2 picked"). */
@Composable
internal fun SectionEyebrow(
    title: String,
    detail: String? = null,
) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Eyebrow(title, modifier = Modifier.weight(1f))
        if (detail != null) Eyebrow(detail)
    }
}

/**
 * "Discard this session?": Discard's question, a bottom sheet where iOS has a confirmation dialog. Its few rows show whole at
 * once; Discard is in the warning's red and sends nothing until it is tapped, and Cancel (or swiping the sheet away) leaves the
 * session as it was.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun DiscardSheet(
    onDiscard: () -> Unit,
    onCancel: () -> Unit,
) {
    val state = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    val scope = rememberCoroutineScope()

    fun close(then: () -> Unit) {
        scope.launch { state.hide() }.invokeOnCompletion { if (it == null) then() }
    }
    ModalBottomSheet(onDismissRequest = onCancel, sheetState = state, containerColor = Ink.surface.resolve()) {
        Column(
            Modifier
                .testTag("session.discardSheet")
                .navigationBarsPadding()
                .padding(horizontal = 20.dp)
                .padding(bottom = 16.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            BasicText(
                stringResource(R.string.discard_title),
                modifier = Modifier.semantics { heading() },
                style = TextStyle(fontSize = 20.sp, fontWeight = FontWeight.Bold, color = Ink.text.resolve()),
            )
            BasicText(
                stringResource(R.string.discard_message),
                style = TextStyle(fontSize = 15.sp, lineHeight = 20.sp, color = Ink.text2.resolve()),
            )
            InkSecondaryButton(
                stringResource(R.string.discard_confirm),
                testTag = "session.confirmDiscard",
                destructive = true,
                onClick = { close(onDiscard) },
            )
            InkSecondaryButton(
                stringResource(R.string.discard_cancel),
                testTag = "session.cancelDiscard",
                onClick = { close(onCancel) },
            )
        }
    }
}
