package dev.svindland.stadig.macro.logger

import androidx.compose.foundation.interaction.DragInteraction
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
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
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
 * Where the list is, kept while a page is over it: a [list] that's only restored has the number of its row, and with the keyboard on its way
 * up another one has that. [heard] is what it was last at its foot for, which is still said on the way back, and is nothing new.
 */
internal class ListPlace(
    val list: LazyListState,
) {
    var heard: Any? = null
}

/**
 * What there is to log, rising from the field: the likeliest group nearest it and the likeliest row first in each, each under its title.
 * What there's no room to keep in sight is in among them, each a stop of its own: [under] next to the field, [afterTheFirst] past the row
 * next to it, which is what Return logs, and [over] above them all. With [isLow] there's room for that one row alone.
 *
 * It's at its foot for every new text: the best match is what the person typed for. It is too as something comes to be [said] there, or a tap
 * on a row further up would have failed unseen, but not for what it has gone there for already. At its foot it stays there, whatever comes in: the
 * person's own foods are listed at once and the catalog's a beat later, with a better match. Further up a row that's the same in the next
 * answer keeps its place, by its key. Come back to from a page over it, it's where it was left ([place]).
 */
@Composable
internal fun LoggerList(
    screen: MacroLoggerScreen,
    format: LoggerFormat,
    place: ListPlace,
    onAdd: (MacroLoggerRow) -> Unit,
    onOpen: (MacroLoggerRow) -> (() -> Unit)?,
    onQuickAdd: () -> Unit,
    said: Any?,
    under: (@Composable () -> Unit)?,
    afterTheFirst: (@Composable () -> Unit)?,
    over: (@Composable () -> Unit)?,
    isLow: Boolean,
    modifier: Modifier = Modifier,
) {
    val list = place.list
    var at by rememberSaveable { mutableStateOf(screen.text) }
    LaunchedEffect(screen.text) {
        if (at == screen.text) return@LaunchedEffect
        at = screen.text
        list.scrollToItem(0)
    }
    LaunchedEffect(said) {
        if (said != null && said != place.heard) list.scrollToItem(0)
        place.heard = said
    }
    // What comes in under the row it was at would be out of sight: a list keeps that one in its place.
    DisposableEffect(screen, under != null, afterTheFirst != null) {
        if (list.firstVisibleItemIndex == 0 && list.firstVisibleItemScrollOffset == 0) list.requestScrollToItem(0)
        onDispose {}
    }
    // Only a finger's own: the list scrolls by itself for new words, and they're still being typed.
    val keyboard = LocalSoftwareKeyboardController.current
    LaunchedEffect(list, keyboard) {
        list.interactionSource.interactions.collect { if (it is DragInteraction.Start) keyboard?.hide() }
    }
    val row: @Composable (MacroLoggerRow) -> Unit = {
        LoggerRow(it, format, { onAdd(it) }, onOpen(it), Modifier.padding(horizontal = 12.dp), isLow)
    }
    // The room there is goes to the best match, which at twice the text needs all of it. The field has its own round it.
    val edge =
        when {
            isLow -> 2.dp
            afterTheFirst != null -> 0.dp
            else -> 8.dp
        }
    ClearOfTheComposer {
        LazyColumn(
            modifier.fillMaxSize().testTag("logger.results"),
            state = list,
            reverseLayout = true,
            contentPadding = overTheUndo(edge),
            verticalArrangement = Arrangement.spacedBy(4.dp, Alignment.Bottom),
        ) {
            if (under != null) item("under") { under() }
            if (screen.noMatches) item("none") { NoMatches(onQuickAdd) }
            val first =
                screen.groups
                    .firstOrNull()
                    ?.rows
                    ?.firstOrNull()
            if (first != null) item(first.key) { row(first) }
            if (afterTheFirst != null) item("afterTheFirst") { afterTheFirst() }
            for ((at, group) in screen.groups.withIndex()) {
                items(if (at == 0) group.rows.drop(1) else group.rows, key = { it.key }) { row(it) }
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
            if (over != null) item("over") { over() }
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
