package dev.svindland.stadig.macro.logger

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Eyebrow
import dev.svindland.stadig.design.Footnote
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkSmallButton
import dev.svindland.stadig.design.LocalUndoHeight
import dev.svindland.stadig.design.inkCard
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.composer.ClearOfTheComposer
import dev.svindland.stadig.macro.shared.LoggerText
import dev.svindland.stadig.macro.shared.MacroLoggerRow
import dev.svindland.stadig.macro.shared.MacroLoggerScreen

/**
 * What there is to log, rising from the field: the likeliest group nearest it and the likeliest row first in each, each under its title.
 * [under] is what's said next to the field, and [over] what's above them all, each a stop of its own, where there's no room to keep them in
 * sight. With [isLow] there's room for the best match alone.
 *
 * It's at its foot for every new text: the best match is what the person typed for. It is too as something comes to be [said] there, or a tap
 * on a row further up would have failed unseen. At its foot it stays there, whatever comes in: the person's own foods are listed at once and
 * the catalog's a beat later, with a better match. Further up a row that's the same in the next answer keeps its place, by its key.
 */
@Composable
internal fun LoggerList(
    screen: MacroLoggerScreen,
    format: LoggerFormat,
    list: LazyListState,
    onAdd: (MacroLoggerRow) -> Unit,
    onOpen: (MacroLoggerRow) -> (() -> Unit)?,
    onQuickAdd: () -> Unit,
    said: Any?,
    under: (@Composable () -> Unit)?,
    over: List<@Composable () -> Unit>,
    isLow: Boolean,
    modifier: Modifier = Modifier,
) {
    LaunchedEffect(screen.text) { list.scrollToItem(0) }
    LaunchedEffect(said) { if (said != null) list.scrollToItem(0) }
    // What comes in under the row it was at would be out of sight: a list keeps that one in its place.
    DisposableEffect(screen, under != null) {
        if (list.firstVisibleItemIndex == 0 && list.firstVisibleItemScrollOffset == 0) list.requestScrollToItem(0)
        onDispose {}
    }
    ClearOfTheComposer {
        LazyColumn(
            modifier.fillMaxSize().testTag("logger.results"),
            state = list,
            reverseLayout = true,
            contentPadding = overTheUndo(if (isLow) 2.dp else 8.dp),
            verticalArrangement = Arrangement.spacedBy(4.dp, Alignment.Bottom),
        ) {
            if (under != null) item("under") { under() }
            if (screen.noMatches) item("none") { NoMatches(onQuickAdd) }
            for ((at, group) in screen.groups.withIndex()) {
                items(group.rows, key = { it.key }) { row ->
                    LoggerRow(row, format, { onAdd(row) }, onOpen(row), Modifier.padding(horizontal = 12.dp), isLow)
                }
                val title = LoggerText.title(group, screen.time, format.strings, format.clock)
                if (title != null) {
                    item("title.$at.${group.kind}") {
                        Eyebrow(
                            title,
                            Modifier
                                .padding(horizontal = 18.dp)
                                .padding(top = 14.dp, bottom = 4.dp)
                                .semantics { heading() },
                        )
                    }
                }
            }
            // Of a search that's over, and not of calories, which aren't one.
            if (screen.text.isNotBlank() && !screen.searching && screen.quickAdd == null) {
                item("packaged") {
                    Box(Modifier.padding(horizontal = 14.dp).padding(top = 14.dp).testTag("logger.packaged")) {
                        Footnote(stringResource(R.string.logger_packaged))
                    }
                }
            }
            for ((at, piece) in over.withIndex()) item("over.$at") { piece() }
        }
    }
}

/**
 * The rows end over the message of what was just logged, as iOS's do: the next food is typed while it's there, and what Return logs is seen.
 * How high that is, is asked as the list is laid out. [edge] is what's round them without it.
 */
@Composable
private fun overTheUndo(edge: Dp): PaddingValues {
    val message = LocalUndoHeight.current
    val density = LocalDensity.current
    return remember(message, density, edge) {
        object : PaddingValues {
            override fun calculateLeftPadding(layoutDirection: LayoutDirection) = 0.dp

            override fun calculateRightPadding(layoutDirection: LayoutDirection) = 0.dp

            override fun calculateTopPadding() = edge

            override fun calculateBottomPadding() = with(density) { message().toDp() } + edge
        }
    }
}

/** Nothing found for what's typed, and what can be done about it here. */
@Composable
private fun NoMatches(onQuickAdd: () -> Unit) =
    Column(
        Modifier
            .padding(horizontal = 16.dp)
            .fillMaxWidth()
            .inkCard()
            .padding(20.dp),
        verticalArrangement = Arrangement.spacedBy(6.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        NothingFound()
        InkSmallButton(stringResource(R.string.logger_quick_add), "logger.noMatchesQuickAdd", onQuickAdd)
    }

@Composable
private fun NothingFound() =
    Column(
        Modifier
            .testTag("logger.noMatches")
            .semantics(mergeDescendants = true) { liveRegion = LiveRegionMode.Polite },
        verticalArrangement = Arrangement.spacedBy(6.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        val style =
            TextStyle(fontSize = 15.sp, lineHeight = 21.sp, textAlign = TextAlign.Center, color = Ink.text2.resolve())
        BasicText(
            stringResource(R.string.logger_no_matches),
            style =
                style.copy(
                    fontSize = 17.sp,
                    lineHeight = 22.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = Ink.text.resolve(),
                ),
        )
        BasicText(stringResource(R.string.logger_no_matches_detail), style = style)
    }
