package dev.svindland.stadig.macro.log

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.plus
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.STACKED_FONT_SCALE
import dev.svindland.stadig.design.ignoringSecondTap
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.macro.MAX_CONTENT_WIDTH
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.amount.AmountSheet
import dev.svindland.stadig.macro.composer.ClearOfTheComposer
import dev.svindland.stadig.macro.composer.LocalFootRoom
import dev.svindland.stadig.macro.meals.MealNameDialog
import dev.svindland.stadig.macro.shared.MacroAmountViewModel
import dev.svindland.stadig.macro.shared.MacroDayItem
import dev.svindland.stadig.macro.shared.MacroDayItems
import dev.svindland.stadig.macro.shared.MacroFoodRow
import dev.svindland.stadig.macro.shared.MacroLogState
import dev.svindland.stadig.macro.shared.MacroLogViewModel
import dev.svindland.stadig.macro.shared.MealText
import dev.svindland.stadig.macro.today.DayState
import dev.svindland.stadig.macro.shared.R as SharedR

/** With less height than this (a phone on its side), the week and the day's line would leave the day itself next to none. */
private val ROOM_FOR_THE_WEEK = 480.dp

private val SIDE = 16.dp

/** What stands over the day and goes with it, as the list knows it. */
private const val OVER = "over"

/**
 * The Log tab: a day as its meals, with what's waiting at a time between them, under the days of the week and what's left of it.
 *
 * A tap on a food opens its [amount]. [covered] is whether the main screen has something half done over the page, which with what the page
 * has open itself keeps it on its day while the app is away ([MacroLogViewModel.midway]).
 *
 * [focus] is on its foods, and on the bar's that are picked out: whoever has that bar has it too.
 *
 * [onAdd] opens the logger at a time. While foods are picked out, the page is where they're taken to, and each + of it takes them there.
 */
@Composable
internal fun LogPage(
    model: MacroLogViewModel,
    amount: MacroAmountViewModel,
    onAdd: (Long) -> Unit,
    modifier: Modifier = Modifier,
    covered: Boolean = false,
    focus: LogFocus = rememberLogFocus(),
) {
    val state by model.state.collectAsStateWithLifecycle()
    var choosing by rememberSaveable { mutableStateOf(false) }
    val opened by amount.sheet.collectAsStateWithLifecycle()
    // The meal that's being given a name, by its card's key: what's typed stays while its first food goes.
    var naming by rememberSaveable { mutableStateOf<String?>(null) }
    val named =
        state.screen
            ?.items
            ?.firstOrNull { state.key(it) == naming }
            ?.meal
    val midway = choosing || opened != null || covered || named != null || !state.selection.isEmpty
    LaunchedEffect(midway) { model.midway = midway }

    val format = logFormat()
    val day = state.day ?: state.strip?.today
    BoxWithConstraints(
        modifier.fillMaxSize().background(Ink.ground.resolve()).safeDrawingPadding(),
        contentAlignment = Alignment.TopCenter,
    ) {
        // On a phone it stands over the day, as the title does. Where it would leave no room for the day, it goes with it. The height is
        // the page's without a keyboard: the composer it's under keeps that from it (WithComposer).
        val pinned = maxHeight >= ROOM_FOR_THE_WEEK && LocalDensity.current.fontScale < STACKED_FONT_SCALE
        val week: @Composable (Modifier) -> Unit = { WeekAndLine(state, model, focus, format, it) }
        Column(Modifier.widthIn(max = MAX_CONTENT_WIDTH).fillMaxSize()) {
            if (day != null) {
                LogHeading(
                    day,
                    format,
                    onToday = if (state.day != null) model::showToday else null,
                    onChoose = { choosing = true },
                    Modifier.padding(horizontal = SIDE).padding(top = 8.dp, bottom = 12.dp),
                )
            }
            if (state.problem != null) {
                Problem(model::retry, Modifier.padding(horizontal = SIDE).padding(bottom = 12.dp))
            }
            if (pinned) week(Modifier.padding(horizontal = SIDE).padding(bottom = 4.dp))
            DayList(
                state,
                model,
                focus,
                format,
                onOpen = {
                    focus.rows.opens(it.id)
                    amount.openLogged(it)
                },
                onAdd = { if (state.selection.isEmpty) onAdd(it) else model.placeAt(it) },
                onElse = onAdd,
                onName = { naming = state.key(it) },
                over = week.takeUnless { pinned },
            )
        }
    }
    if (choosing && day != null) {
        DayChooser(
            day,
            onPick = {
                choosing = false
                model.show(it)
            },
            onClose = { choosing = false },
        )
    }
    if (named != null) {
        MealNameDialog(
            stringResource(SharedR.string.meal_save),
            MealText.nameNote(named.foods.size, format.strings),
            name = "",
            suggested = named.save.suggestedName,
            onClose = { naming = null },
            // Once: until the frame it goes in, the dialog can hear another tap.
            onSave = {
                if (naming != null) {
                    naming = null
                    model.save(named, it)
                }
            },
        )
    }
    AmountSheet(amount, onTake = model::pick, onDelete = { focus.leave(state, listOf(it)) })
}

/** The day couldn't be read. What's under it is the day as it was before, if that is there. */
@Composable
private fun Problem(
    onRetry: () -> Unit,
    modifier: Modifier = Modifier,
) {
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        BasicText(
            stringResource(R.string.log_problem),
            modifier = Modifier.padding(horizontal = 4.dp).semantics { liveRegion = LiveRegionMode.Polite },
            style = TextStyle(fontSize = 15.sp, lineHeight = 21.sp, color = Ink.bad.resolve()),
        )
        InkButton(stringResource(R.string.try_again), enabled = true, testTag = "log.retry", onClick = onRetry)
    }
}

/** The strip of days, and the line of the day on screen with what it has to catch up. */
@Composable
private fun WeekAndLine(
    state: MacroLogState,
    model: MacroLogViewModel,
    focus: LogFocus,
    format: LogFormat,
    modifier: Modifier = Modifier,
) {
    Column(modifier, verticalArrangement = Arrangement.spacedBy(12.dp)) {
        state.strip?.let { WeekStrip(it, state.day ?: it.today, format, onChoose = model::show) }
        state.screen?.let { screen ->
            // Of a day with no food left it says what there is to eat again.
            DayLine(screen.summary, format, focus.rows, isEmpty = screen.items.none { it.meal != null })
            screen.catchUpAll?.let { all -> LogAll(all, format, onLog = { model.log(all) }) }
        }
    }
}

/**
 * The day's meals, and what's waiting between them, opened at the hour the day opens on, with a past day's mark under them. [over] is
 * what goes with the list where it has no room to stand over it. [onAdd] is a + of the page's, and [onElse] opens the logger whatever is
 * picked out.
 */
@Composable
private fun DayList(
    state: MacroLogState,
    model: MacroLogViewModel,
    focus: LogFocus,
    format: LogFormat,
    onOpen: (MacroFoodRow) -> Unit,
    onAdd: (Long) -> Unit,
    onElse: (Long) -> Unit,
    onName: (MacroDayItem) -> Unit,
    over: (@Composable (Modifier) -> Unit)?,
) {
    val screen = state.screen
    val items = screen?.items.orEmpty()
    val list = rememberLazyListState()
    if (screen != null && state.opens) {
        val opening = remember(screen) { screen.items.indexOfFirst { it.id == screen.opening }.coerceAtLeast(0) }
        val place =
            when {
                over == null -> opening

                // Today opens at the hour it is. On another day only open hours come first, and the strip that chose it stays.
                opening == 0 || screen.day != screen.today -> 0

                else -> opening + 1
            }
        // Before the new day is laid out, so that it's never seen anywhere else first.
        SideEffect {
            list.requestScrollToItem(place)
            model.opened(screen.day)
        }
    }
    SideEffect {
        focus.sees(screen)
        // There can be a day's hours between a food and the one that goes, and over them all the day's line, where that isn't pinned.
        focus.rows.bring = { place ->
            val item = place?.let { items.find { item -> item.meal?.has(it) == true } }
            val key = if (place == null) OVER.takeIf { over != null } else item?.let(state::key)
            val at = if (place == null) 0 else items.indexOf(item) + if (over == null) 0 else 1
            val isDrawn = list.layoutInfo.visibleItemsInfo.any { it.key == key }
            if (key != null && !isDrawn) list.requestScrollToItem(at)
        }
    }
    // What a tap can take from under the finger, or put there. Before the first day there's nothing for one to have been on.
    // The tick that comes before a food leaves everything where it was, but what a tap does is another thing. A copy to a + leaves
    // the + too, until the day is read again.
    val mark = screen?.dayState
    val step =
        remember(items, mark, state.selection.isEmpty, state.placed) {
            items.flatMap { it.pieces() } + listOfNotNull(mark?.chosen) + "${state.selection.isEmpty}" +
                "${state.placed}"
        }
    val steady = if (screen == null) Modifier else Modifier.ignoringSecondTap(step, fromTheFirst = false)
    ClearOfTheComposer {
        val foot = LocalFootRoom.current
        LazyColumn(
            Modifier
                .padding(foot.composer)
                .fillMaxSize()
                .testTag("log.list")
                .then(steady),
            state = list,
            contentPadding =
                PaddingValues(
                    start = SIDE,
                    end = SIDE,
                    top = 4.dp,
                    bottom = 16.dp,
                ) + foot.fade,
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            if (over != null) item(OVER) { over(Modifier) }
            items(items, key = state::key, contentType = { it.kind }) { item ->
                Piece(item, state, model, focus, format, onOpen, onAdd, onElse, onName)
            }
            if (mark != null) {
                item("dayState") { DayState(mark, isToday = false, onChoose = { model.mark(mark, it) }) }
            }
        }
    }
}

/** One piece of the day. */
@Composable
private fun Piece(
    item: MacroDayItem,
    state: MacroLogState,
    model: MacroLogViewModel,
    focus: LogFocus,
    format: LogFormat,
    onOpen: (MacroFoodRow) -> Unit,
    onAdd: (Long) -> Unit,
    onElse: (Long) -> Unit,
    onName: (MacroDayItem) -> Unit,
) {
    item.meal?.let {
        MealCard(
            it,
            item.timeMillis,
            state,
            model,
            focus,
            format,
            onOpen,
            onAdd = { onAdd(item.timeMillis) },
            onName = { onName(item) },
        )
    }
    if (item.usual.isNotEmpty()) {
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            for (usual in item.usual) {
                UsualMealCard(usual, format, focus.rows, onLog = { model.log(usual) }, onElse = {
                    focus.logsAt(it)
                    onElse(it)
                })
            }
        }
    }
    if (item.kind == MacroDayItems.NOW) NowRow(item, state.selection, format, onChip = model::log, onAdd = onAdd)
    item.hours?.let {
        HourSlots(it, state.selection, format, focus.rows, onAdd = { hour ->
            if (state.selection.isEmpty) focus.logsAt(hour)
            onAdd(hour)
        })
    }
}

private fun MacroDayItem.pieces(): List<String> =
    listOf(id) + meal?.foods.orEmpty().map { it.id } + usual.map { it.id } + chips.map { it.id }
