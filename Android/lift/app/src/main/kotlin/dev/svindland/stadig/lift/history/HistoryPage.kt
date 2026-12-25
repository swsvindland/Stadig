package dev.svindland.stadig.lift.history

import androidx.compose.foundation.Image
import androidx.compose.foundation.LocalIndication
import androidx.compose.foundation.background
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.focusable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.indication
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyItemScope
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.material3.DropdownMenu
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusProperties
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.InputMode
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.LocalInputModeManager
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.CARD_RADIUS
import dev.svindland.stadig.design.CoversThePage
import dev.svindland.stadig.design.Eyebrow
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.MenuItem
import dev.svindland.stadig.design.NumeralText
import dev.svindland.stadig.design.RoundButton
import dev.svindland.stadig.design.SwipeAction
import dev.svindland.stadig.design.SwipedRow
import dev.svindland.stadig.design.clockHas24Hours
import dev.svindland.stadig.design.ignoringSecondTap
import dev.svindland.stadig.design.inkCard
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.spokenAs
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.design.tellsOfEnter
import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.activities.activityMark
import dev.svindland.stadig.lift.bestPattern
import dev.svindland.stadig.lift.exercise.Hairline
import dev.svindland.stadig.lift.plan.Caption
import dev.svindland.stadig.lift.plan.RowName
import dev.svindland.stadig.lift.session.SectionEyebrow
import dev.svindland.stadig.lift.shared.DayText
import dev.svindland.stadig.lift.shared.HistoryPatterns
import dev.svindland.stadig.lift.shared.HistoryRowView
import dev.svindland.stadig.lift.shared.HistoryScreen
import dev.svindland.stadig.lift.shared.HistoryText
import dev.svindland.stadig.lift.shared.HistoryViewModel
import dev.svindland.stadig.lift.shared.PageState
import dev.svindland.stadig.lift.shared.without
import dev.svindland.stadig.lift.today.MAX_CONTENT_WIDTH
import dev.svindland.stadig.lift.today.PageHeading
import dev.svindland.stadig.lift.today.stacksForLargeText
import java.time.ZoneId
import dev.svindland.stadig.design.R as DesignR
import dev.svindland.stadig.lift.shared.R as SharedR

/** More are asked for once this many or fewer are left under the last one in sight. */
private const val NEAR_THE_END = 10

/** What a tap or a swipe on History does. */
internal class OnHistory(
    val back: () -> Unit = {},
    val retry: () -> Unit = {},
    val more: () -> Unit = {},
    val session: (id: String) -> Unit = {},
    val delete: (HistoryRowView) -> Unit = {},
)

/**
 * Every session and outside activity, newest first, for [model]. [onSession] opens a session in full. [launchNewest] is a debug launch's:
 * the newest opens as soon as there is one, and [onLaunched] says it has. [onRetry] is Try again's.
 */
@Composable
internal fun HistoryPage(
    model: HistoryViewModel,
    onSession: (id: String) -> Unit,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
    launchNewest: Boolean = false,
    onLaunched: () -> Unit = {},
    onRetry: () -> Unit = model::retry,
) {
    val state by model.state.collectAsStateWithLifecycle()
    val newest = state.screen?.newestSession()
    LaunchedEffect(launchNewest, newest) {
        if (launchNewest && newest != null) {
            onSession(newest)
            onLaunched()
        }
    }
    val away by model.away.collectAsStateWithLifecycle()
    // Nothing is read before there's a zone to read it in.
    val zone = model.zone.collectAsStateWithLifecycle().value ?: return
    HistoryContent(
        state,
        away,
        historyPatterns(ZoneId.of(zone)),
        OnHistory(onBack, onRetry, model::more, onSession, model::delete),
        modifier,
    )
}

/** How this phone writes History's days and times, by the clock the person has chosen. */
@Composable
internal fun historyPatterns(zone: ZoneId): HistoryPatterns {
    val locale = textLocale()
    val hours24 = clockHas24Hours()
    return remember(locale, hours24, zone) {
        HistoryPatterns(
            month = bestPattern(locale, "yMMMM"),
            day = bestPattern(locale, "EEEEd"),
            time = bestPattern(locale, if (hours24) "Hm" else "hm"),
            zone = zone,
        )
    }
}

/**
 * The list is lazy: years of training are thousands of rows. Its cards are drawn a row at a time, each month's first row with the round
 * corners at the top and its last with those at the foot. Before the first answer the page is blank.
 */
@Composable
internal fun HistoryContent(
    state: PageState<HistoryScreen>,
    away: Set<String>,
    patterns: HistoryPatterns,
    onHistory: OnHistory,
    modifier: Modifier = Modifier,
) {
    val screen = remember(state.screen, away) { state.screen?.without(away) }
    val problem = state.problem != null
    val list = rememberLazyListState()
    val focus = rememberRowsFocus()
    // Another row is under the finger once one goes or comes back. More of them under the last move nothing.
    val step = listOf(problem, away, screen?.sessions, screen?.activities)
    Box(modifier.fillMaxSize().background(Ink.ground.resolve()), contentAlignment = Alignment.TopCenter) {
        // A list drawn shorter than the place it was left at moves to its end for good. Of a page made again that would be the heading.
        if (screen == null && !problem) return@Box
        AsksForMore(list, onHistory.more)
        LazyColumn(
            Modifier
                .safeDrawingPadding()
                .widthIn(max = MAX_CONTENT_WIDTH)
                .fillMaxSize()
                .testTag("history.screen")
                .ignoringSecondTap(step, fromTheFirst = false),
            state = list,
            contentPadding = PaddingValues(start = 16.dp, top = 8.dp, end = 16.dp, bottom = 24.dp),
        ) {
            item("heading") { Heading(screen, onHistory.back) }
            if (problem) item("problem") { HistoryProblem(onHistory.retry, Modifier.padding(top = 12.dp)) }
            if (screen != null) {
                if (screen.months.isEmpty()) item("empty") { NothingYet(focus, Modifier.padding(top = 12.dp)) }
                months(screen, patterns, focus, onHistory)
                // The older ones couldn't be read, and that's said where they would be too: the top is a long way up.
                if (problem && screen.more) {
                    item("problem at the end") { HistoryProblem(onHistory.retry, Modifier.padding(top = 20.dp)) }
                }
            }
        }
    }
}

/** Says when the end comes near, once for each length the list has. */
@Composable
private fun AsksForMore(
    list: LazyListState,
    onMore: () -> Unit,
) {
    val more by rememberUpdatedState(onMore)
    LaunchedEffect(list) {
        snapshotFlow {
            val layout = list.layoutInfo
            val last = layout.visibleItemsInfo.lastOrNull()?.index ?: 0
            layout.totalItemsCount.takeIf { last >= it - 1 - NEAR_THE_END }
        }.collect { if (it != null) more() }
    }
}

@Composable
private fun Heading(
    screen: HistoryScreen?,
    onBack: () -> Unit,
) {
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        RoundButton(
            icon = DesignR.drawable.ic_chevron_left,
            description = stringResource(R.string.session_back),
            tag = "history.back",
            onClick = onBack,
        )
        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            PageHeading(stringResource(SharedR.string.progress_title), stringResource(SharedR.string.history_title))
            if (screen != null && screen.months.isNotEmpty()) {
                BasicText(
                    HistoryText.counts(screen.sessions, screen.activities, strings()),
                    modifier = Modifier.padding(horizontal = 4.dp).testTag("history.counts"),
                    style = TextStyle(fontSize = 15.sp, lineHeight = 20.sp, color = Ink.text2.resolve()),
                )
            }
        }
    }
}

private fun LazyListScope.months(
    screen: HistoryScreen,
    patterns: HistoryPatterns,
    focus: RowsFocus,
    onHistory: OnHistory,
) {
    val delete = { row: HistoryRowView ->
        focus.leave(row.id, screen.months.flatMap { month -> month.rows.map { it.id } })
        onHistory.delete(row)
    }
    for (month in screen.months) {
        item(month.month, contentType = "month") {
            Box(Modifier.animateItem().padding(start = 4.dp, top = 20.dp, end = 4.dp, bottom = 8.dp)) {
                SectionEyebrow(HistoryText.month(month, patterns, textLocale()), month.count.toString())
            }
        }
        itemsIndexed(month.rows, key = { _, row -> row.id }, contentType = { _, row -> row.kind }) { index, row ->
            InItsCard(first = index == 0, last = index == month.rows.lastIndex) {
                HistoryRow(row, patterns, onHistory.session, { delete(row) }, Modifier.followedBy(focus, row.id))
            }
        }
    }
}

/** A row's part of the card it's in, a month's or all the check-ins': the ground, the corners that are its, and the [line] over it. */
@Composable
internal fun LazyItemScope.InItsCard(
    first: Boolean,
    last: Boolean,
    line: Boolean = !first,
    row: @Composable () -> Unit,
) {
    val top = if (first) CARD_RADIUS else 0.dp
    val foot = if (last) CARD_RADIUS else 0.dp
    Column(
        Modifier
            .animateItem()
            .fillMaxWidth()
            .clip(RoundedCornerShape(topStart = top, topEnd = top, bottomStart = foot, bottomEnd = foot))
            .background(Ink.surface.resolve()),
    ) {
        if (line) Hairline(Modifier.padding(horizontal = 14.dp))
        row()
    }
}

/**
 * A session, which opens in full, or an activity, which has no more to it. Both are deleted by a swipe towards the start or from the menu a
 * long press opens, at once, as on iOS; a reader has it as the row's action. With a keyboard the menu comes with Enter held on a session,
 * and with Enter on an activity.
 */
@Composable
private fun HistoryRow(
    row: HistoryRowView,
    patterns: HistoryPatterns,
    onSession: (id: String) -> Unit,
    onDelete: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val swipe =
        SwipeAction(
            stringResource(SharedR.string.history_delete),
            DesignR.drawable.ic_delete,
            Ink.bad,
            "history.delete",
            onDelete,
        )
    // The list is without it from the swipe on, and one that comes back is a new row: it's never seen away.
    SwipedRow(towardsStart = swipe, towardsEnd = null, away = false, modifier) {
        var menu by remember { mutableStateOf(false) }
        Entry(row, patterns, onOpen = { onSession(row.id) }, onMenu = { menu = true }, onDelete)
        if (menu) CoversThePage()
        DropdownMenu(expanded = menu, onDismissRequest = { menu = false }, Modifier.tellsOfEnter()) {
            MenuItem(SharedR.string.history_delete, "history.menu.delete", destructive = true) {
                menu = false
                onDelete()
            }
        }
    }
}

@Composable
private fun Entry(
    row: HistoryRowView,
    patterns: HistoryPatterns,
    onOpen: () -> Unit,
    onMenu: () -> Unit,
    onDelete: () -> Unit,
) {
    val strings = strings()
    val locale = textLocale()
    val isSession = row.kind == SESSION
    val menu by rememberUpdatedState(onMenu)
    val touch = LocalHapticFeedback.current
    val pressed =
        if (isSession) {
            Modifier.combinedClickable(role = Role.Button, onLongClick = onMenu, onClick = onOpen)
        } else {
            // No button, which it would be said to be with a press that does nothing.
            Modifier.pressedByEnter(onMenu).pointerInput(Unit) {
                detectTapGestures(
                    onLongPress = {
                        touch.performHapticFeedback(HapticFeedbackType.LongPress)
                        menu()
                    },
                )
            }
        }
    val delete = stringResource(SharedR.string.history_delete)
    val base =
        Modifier
            .fillMaxWidth()
            .background(Ink.surface.resolve())
            .testTag(if (isSession) "history.session" else "history.activity")
            .then(pressed)
            .spokenAs(HistoryText.rowSpoken(row, patterns, strings, locale)) {
                customActions = listOf(CustomAccessibilityAction(delete) { true.also { onDelete() } })
            }.heightIn(min = 52.dp)
            .padding(horizontal = 14.dp, vertical = 10.dp)
    val words: @Composable (Modifier) -> Unit = {
        Column(it, verticalArrangement = Arrangement.spacedBy(1.dp)) {
            RowName(row.title)
            Caption(HistoryText.row(row, patterns, strings, locale))
        }
    }
    Row(base, Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
        val weekday = DayText.weekday(row.day, locale)
        val number = DayText.number(row.day, locale)
        if (stacksForLargeText()) {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Row(Modifier, Arrangement.spacedBy(6.dp), Alignment.CenterVertically) {
                    Eyebrow(weekday)
                    NumeralText(number, base = 20.sp)
                }
                words(Modifier)
            }
        } else {
            Column(Modifier.widthIn(min = 38.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                Eyebrow(weekday)
                NumeralText(number, base = 20.sp)
            }
            words(Modifier.weight(1f))
        }
        Image(
            painterResource(row.activity?.let(::activityMark) ?: R.drawable.ic_activity_strength),
            contentDescription = null,
            colorFilter = ColorFilter.tint(Ink.text3.resolve()),
            modifier = Modifier.size(16.dp),
        )
    }
}

/** [onEnter] for a row that's no button: as Enter is let go of, as a button is pressed. */
@Composable
private fun Modifier.pressedByEnter(onEnter: () -> Unit): Modifier =
    onKeyEvent { event ->
        val enter = event.key == Key.Enter || event.key == Key.NumPadEnter || event.key == Key.DirectionCenter
        if (enter && event.type == KeyEventType.KeyUp) onEnter()
        enter
    }.takesAKeyboardsFocus()

/** For what's no button. Like a button's, its focus is a keyboard's alone. */
@Composable
private fun Modifier.takesAKeyboardsFocus(): Modifier {
    val source = remember { MutableInteractionSource() }
    val modes = LocalInputModeManager.current
    return indication(source, LocalIndication.current)
        .focusProperties { canFocus = modes.inputMode == InputMode.Keyboard }
        .focusable(interactionSource = source)
}

private const val SESSION = "session"

private fun HistoryScreen.newestSession() =
    months.firstNotNullOfOrNull { month -> month.rows.firstOrNull { it.kind == SESSION } }?.id

/** In the place of the rows, and of the [focus] that the last of them had. */
@Composable
private fun NothingYet(
    focus: RowsFocus,
    modifier: Modifier = Modifier,
) {
    val here = remember { FocusRequester() }
    LaunchedEffect(focus) { if (focus.isFree()) here.requestFocus() }
    Column(
        modifier
            .fillMaxWidth()
            .inkCard()
            .focusRequester(here)
            .takesAKeyboardsFocus()
            .padding(24.dp)
            .testTag("history.empty")
            .semantics(mergeDescendants = true) {},
        verticalArrangement = Arrangement.spacedBy(8.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Image(
            painterResource(R.drawable.ic_clock),
            contentDescription = null,
            colorFilter = ColorFilter.tint(Ink.text3.resolve()),
            modifier = Modifier.size(28.dp),
        )
        BasicText(
            stringResource(SharedR.string.history_empty),
            style = TextStyle(fontSize = 17.sp, fontWeight = FontWeight.SemiBold, color = Ink.text.resolve()),
        )
        BasicText(
            stringResource(SharedR.string.history_empty_detail),
            style =
                TextStyle(
                    fontSize = 15.sp,
                    lineHeight = 20.sp,
                    textAlign = TextAlign.Center,
                    color = Ink.text2.resolve(),
                ),
        )
    }
}

/** The history couldn't be read: what's here is from before, if anything is. */
@Composable
private fun HistoryProblem(
    onRetry: () -> Unit,
    modifier: Modifier = Modifier,
) {
    Column(modifier, verticalArrangement = Arrangement.spacedBy(12.dp)) {
        BasicText(
            stringResource(SharedR.string.history_problem),
            modifier = Modifier.testTag("history.problem").semantics { liveRegion = LiveRegionMode.Polite },
            style = TextStyle(fontSize = 15.sp, lineHeight = 21.sp, color = Ink.bad.resolve()),
        )
        InkButton(
            stringResource(SharedR.string.try_again),
            enabled = true,
            testTag = "history.retry",
            onClick = onRetry,
        )
    }
}
