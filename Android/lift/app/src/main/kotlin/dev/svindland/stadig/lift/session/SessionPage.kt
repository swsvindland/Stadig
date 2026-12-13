package dev.svindland.stadig.lift.session

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.shared.DockKind
import dev.svindland.stadig.lift.shared.Ended
import dev.svindland.stadig.lift.shared.LiveSessionState
import dev.svindland.stadig.lift.shared.LiveSessionViewModel
import dev.svindland.stadig.lift.shared.LiveView
import dev.svindland.stadig.lift.shared.SessionRequest
import dev.svindland.stadig.lift.shared.R as SharedR

/** The widest the page gets: a column centred at this at every width, on a phone, a fold or a tablet (P80). */
private val MAX_CONTENT_WIDTH = 560.dp

/**
 * The live session's page, over Today: the top bar with its strip of rulers, the exercise in front of you and its sets, the
 * next exercise and the whole session, with the [dock] at the bottom (the set to log, the rest, the mobility question or
 * the end) and [sheets] drawn over it all. Both are slots: a [LiveView] is what they are given, and they send what the person
 * does through [viewModel]. The content scrolls above the dock, which sits inside the safe drawing insets (the keyboard's
 * too), so the dock goes up with the keyboard.
 *
 * The chevron is [onMinimize]: the session keeps running and Today offers Resume. Back is not handled here: Navigation's own
 * back pops the page (it is the top key), with its predictive animation showing Today behind, and that is minimizing. [onEnded]
 * is told once when there's nothing left to show: the summary to open, or no session at all.
 */
@Composable
fun SessionPage(
    viewModel: LiveSessionViewModel,
    onMinimize: () -> Unit,
    onEnded: (Ended) -> Unit,
    modifier: Modifier = Modifier,
    dock: @Composable (LiveView) -> Unit,
    sheets: @Composable (LiveView) -> Unit,
) {
    val state by viewModel.state.collectAsStateWithLifecycle()
    LaunchedEffect(state.ended) { state.ended?.let(onEnded) }
    SessionContent(
        state = state,
        send = viewModel::send,
        onRetry = viewModel::retry,
        onMinimize = onMinimize,
        dock = dock,
        sheets = sheets,
        modifier = modifier,
    )
}

/** [SessionPage]'s content for a [state]: nothing to look up, so a test can host it directly. */
@Composable
fun SessionContent(
    state: LiveSessionState,
    send: (SessionRequest) -> Unit,
    onRetry: () -> Unit,
    onMinimize: () -> Unit,
    dock: @Composable (LiveView) -> Unit,
    sheets: @Composable (LiveView) -> Unit,
    modifier: Modifier = Modifier,
) {
    val live = state.screen?.live
    Box(
        modifier
            .fillMaxSize()
            .background(Ink.ground.resolve()),
        contentAlignment = Alignment.TopCenter,
    ) {
        Column(
            Modifier
                .safeDrawingPadding()
                .widthIn(max = MAX_CONTENT_WIDTH)
                .fillMaxSize()
                .testTag("session.screen"),
        ) {
            if (state.problem != null) Problem(onRetry)
            if (live != null) {
                SessionTopBar(
                    live = live,
                    onMinimize = onMinimize,
                    send = send,
                    modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 4.dp, bottom = 8.dp),
                )
                Column(
                    Modifier
                        .weight(1f)
                        .fillMaxWidth()
                        .verticalScroll(rememberScrollState())
                        .padding(horizontal = 16.dp),
                    verticalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    SessionBody(live, send)
                }
                dock(live)
            }
        }
        if (live != null) sheets(live)
    }
}

/** A request that failed: said in words with Try again, over the screen already there if there is one. */
@Composable
private fun Problem(onRetry: () -> Unit) {
    Column(
        Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 12.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        BasicText(
            stringResource(R.string.session_problem),
            modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite },
            style = TextStyle(fontSize = 15.sp, lineHeight = 21.sp, color = Ink.bad.resolve()),
        )
        InkButton(
            stringResource(SharedR.string.try_again),
            enabled = true,
            testTag = "session.retry",
            onClick = onRetry,
        )
    }
}

/**
 * What the dock's place says until the dock is built: the kind of dock the session has now, on the slab the dock will sit
 * in. A [SessionPage] is given its real dock instead.
 */
@Composable
fun SessionDockPlaceholder(
    live: LiveView,
    modifier: Modifier = Modifier,
) {
    val words =
        when (live.dock.kind) {
            DockKind.Logger -> R.string.session_dock_logger
            DockKind.Rest -> R.string.session_dock_rest
            DockKind.Mobility -> R.string.session_dock_mobility
            DockKind.Done -> R.string.session_dock_done
        }
    Box(
        modifier
            .fillMaxWidth()
            .padding(horizontal = 12.dp, vertical = 8.dp)
            .clip(RoundedCornerShape(32.dp))
            .background(Ink.surface.resolve())
            .padding(20.dp)
            .testTag("session.dock"),
    ) {
        BasicText(
            stringResource(words),
            style = TextStyle(fontSize = 17.sp, fontWeight = FontWeight.SemiBold, color = Ink.text.resolve()),
        )
    }
}
