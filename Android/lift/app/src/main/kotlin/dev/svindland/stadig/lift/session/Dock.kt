package dev.svindland.stadig.lift.session

import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.ime
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.IntState
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.State
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.runtime.snapshots.Snapshot
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.layout
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.onPlaced
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalViewConfiguration
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import dev.svindland.stadig.design.Announcement
import dev.svindland.stadig.design.Eyebrow
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.InkSecondaryButton
import dev.svindland.stadig.design.LocalPressPlaces
import dev.svindland.stadig.design.LocalWindow
import dev.svindland.stadig.design.PressPlaces
import dev.svindland.stadig.design.Said
import dev.svindland.stadig.design.ignoringSecondTap
import dev.svindland.stadig.design.nameAndHint
import dev.svindland.stadig.design.pageScroll
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.design.spokenAs
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.lift.R
import dev.svindland.stadig.lift.shared.DockKind
import dev.svindland.stadig.lift.shared.DockSaying
import dev.svindland.stadig.lift.shared.DockSpeech
import dev.svindland.stadig.lift.shared.JustLoggedView
import dev.svindland.stadig.lift.shared.LiveText
import dev.svindland.stadig.lift.shared.LiveView
import dev.svindland.stadig.lift.shared.SessionActions
import dev.svindland.stadig.lift.shared.SessionRequest
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.drop
import kotlin.math.roundToInt

/** From this font scale the dock's rows stack one over the other, as iOS's do at accessibility sizes. */
internal const val DOCK_STACKED_FONT_SCALE = 1.5f

private const val MILLIS_A_SECOND = 1_000L

/** The most of the screen the dock takes before it scrolls: the page above it keeps a place to show the set. */
private const val DOCK_MAX_SHARE = 0.66f

/** What it leaves the sets above it all the same, where the page is shorter than the screen: the root's message is under it. */
private val SETS_LEAST = 64.dp

private val DOCK_PADDING = 16.dp
private val DOCK_GAP = 12.dp

/** Taller than any dock: a part that scrolls has to be given an end, even where it's to be as tall as it is. */
private const val NO_END = 1 shl 15

/**
 * The bottom of the session page, as iOS's `BottomPanel`: exactly one of the set to log, the rest, the question before
 * mobility, and the end. It words what [live]'s dock says and sends what the person does through [send], each request naming
 * the item and set of the view it was drawn from; it decides nothing. [onFinish] is Finish session, which the feedback sheet
 * answers.
 *
 * Logging a set (or taking one back) is announced through a polite live region, as iOS announces it: the engine's message
 * for what the rating changed, or "Logged". So is each question a cardio piece comes to ([DockSpeech] says which and when), and
 * why a number was refused, which holds the tap that would have logged the set ([RefusalNews]). [onExercise] opens the page of the
 * drill a rest can be used for.
 */
@Composable
fun Dock(
    live: LiveView,
    send: (SessionRequest) -> Unit,
    onFinish: () -> Unit,
    onExercise: (String) -> Unit,
) {
    val dock = live.dock
    val strings = strings()
    val logged = stringResource(R.string.logger_logged)
    val saved = stringResource(R.string.test_saved)
    val howDidItGo = stringResource(R.string.cardio_how_did_it_go)
    val howFar = stringResource(R.string.cardio_how_far)
    // What was last said, and how many times something was.
    var announcement by remember { mutableStateOf(Announcement("", 0)) }
    val place = DockSpeech.place(live)
    var before by remember { mutableStateOf(place) }
    // What Undo was last tapped for, until the dock has something else in front.
    var undoing by remember { mutableStateOf<JustLoggedView?>(null) }
    val undo: (JustLoggedView) -> Unit = { logged ->
        undoing = logged
        send(SessionRequest.of(SessionActions.UNDO, setID = logged.undoes))
    }
    val refusedStepper = remember { BringIntoViewRequester() }
    LaunchedEffect(place, dock.kind) {
        when (DockSpeech.said(before, live, undoing?.undoes)) {
            DockSaying.Logged -> announcement = announcement.say(dock.rest?.message ?: logged)
            DockSaying.Saved -> announcement = announcement.say(saved)
            DockSaying.HowDidItGo -> announcement = announcement.say(howDidItGo)
            DockSaying.HowFar -> announcement = announcement.say(howFar)
            DockSaying.Undone -> undoing?.let { announcement = announcement.say(LiveText.undone(it, strings)) }
            null -> Unit
        }
        before = place
        undoing = null
    }
    DockSlab(dockStep(live), announcement) {
        when (dock.kind) {
            DockKind.Logger -> {
                dock.logger?.let { logger ->
                    key(logger.setID) {
                        val reason = refusedReason(logger.refused, logger.conditioning?.fields)
                        RefusalNews(logger.refusedNews, reason, refusedStepper) { announcement = announcement.say(it) }
                    }
                    SetLogger(logger, send, RefusedNumbers(logger.refused, refusedStepper))
                }
            }

            DockKind.Rest -> {
                dock.rest?.let { rest ->
                    RestPanel(
                        rest,
                        send,
                        onUndo = undo,
                        onExercise = onExercise,
                    )
                }
            }

            DockKind.Mobility -> {
                dock.mobility?.let { MobilityQuestion(it, send) }
            }

            DockKind.Done -> {
                EverySetDone(dock.undo, onFinish, onUndo = undo)
            }
        }
    }
}

/**
 * What the dock's buttons do, which changes under the finger: the rest and the set trade places, Start gives way to Done, and the sauna goes
 * from its thermometer to how it was. A longer or shorter rest is the same one, or −15 couldn't be tapped quickly.
 */
private fun dockStep(live: LiveView): List<Any?> {
    val logger = live.dock.logger
    return listOf(
        live.dock.kind,
        logger?.setID,
        logger?.timerStartedMillis,
        logger?.heat?.startedMillis,
        logger?.heat?.finished,
    )
}

/**
 * The raised slab the dock sits in, at the bottom of the screen in thumb reach; it scrolls when large text makes it tall. The second tap of
 * a double tap made on one [step] isn't for the next, whose numbers and buttons come up in the same place. The [announcement] is said from
 * its foot.
 */
@Composable
private fun DockSlab(
    step: Any,
    announcement: Announcement,
    content: @Composable ColumnScope.() -> Unit,
) {
    val shape = RoundedCornerShape(32.dp)
    val tallest = LocalWindow.current.height * DOCK_MAX_SHARE
    val keyboard = WindowInsets.ime
    val scroll = rememberScrollState()
    val room = remember { mutableIntStateOf(0) }
    Box(
        Modifier
            .fillMaxWidth()
            .padding(horizontal = 8.dp, vertical = 4.dp)
            .layout { dock, page ->
                // The page gives it all that's left under its top. While a number is typed the sets can do without theirs.
                val sets = (SETS_LEAST.roundToPx() - keyboard.getBottom(this)).coerceAtLeast(0)
                val most = minOf(tallest.roundToPx(), page.maxHeight - sets).coerceAtLeast(0)
                room.intValue = most - DOCK_PADDING.roundToPx() * 2
                val placed = dock.measure(page.copy(minHeight = 0, maxHeight = most))
                layout(placed.width, placed.height) { placed.place(0, 0) }
            }.clip(shape)
            .background(Ink.surface.resolve())
            .border(1.dp, Ink.hairline.resolve(), shape)
            .testTag("session.dock")
            .ignoringSecondTap(step, fromTheFirst = false),
        contentAlignment = Alignment.BottomCenter,
    ) {
        Column(
            Modifier
                .fillMaxWidth()
                .scrollMark(scroll, inside = DOCK_PADDING)
                .pageScroll(scroll)
                .padding(DOCK_PADDING),
            verticalArrangement = Arrangement.spacedBy(DOCK_GAP),
        ) {
            CompositionLocalProvider(LocalDockRoom provides room) { content() }
        }
        // Over the rest: a set that just fits has no room to give it.
        Said(announcement, tag = "session.announcement")
    }
}

/** How much of what's in it the slab can show, in pixels. */
private val LocalDockRoom = staticCompositionLocalOf<IntState> { mutableIntStateOf(NO_END) }

/**
 * The numbers of an [AnsweredDock]: where the first of them ends, from the top of its [column], in pixels, and whether all of it scrolls.
 * The one that's being typed is [typing]. It's [latest] too, until a tap opens or adds something or the dock has scrolled another way since.
 */
private class DockNumbers {
    var column: LayoutCoordinates? = null
    val firstEnds = mutableIntStateOf(0)
    val scrollWhole = mutableStateOf(false)
    var typing: BringIntoViewRequester? = null
    var latest: BringIntoViewRequester? = null
}

private val LocalDockNumbers = staticCompositionLocalOf<DockNumbers?> { null }

/** On the number a dock begins with, which is always in sight and whole beside its answers. In a sheet, which has no dock, it does nothing. */
@Composable
internal fun Modifier.dockBeginsWith(): Modifier {
    val numbers = LocalDockNumbers.current ?: return this
    return onGloballyPositioned { first ->
        val column = numbers.column ?: return@onGloballyPositioned
        numbers.firstEnds.intValue = column.localBoundingBoxOf(first, clipBounds = false).bottom.roundToInt()
    }
}

/**
 * On each number of an [AnsweredDock]: the one being typed, or just typed, is brought back into view once the dock scrolls another way, as it
 * does when the keyboard comes and when it goes. Compose looks after a field that a smaller window cuts off, but goes by where it was before.
 */
@Composable
internal fun Modifier.staysInSight(): Modifier {
    val numbers = LocalDockNumbers.current ?: return this
    val number = remember { BringIntoViewRequester() }
    return onFocusChanged {
        if (it.hasFocus) {
            numbers.typing = number
            numbers.latest = number
        } else if (numbers.typing === number) {
            numbers.typing = null
        }
    }.bringIntoViewRequester(number)
}

/**
 * On each number of an [AnsweredDock]: the room that why it was [refused] took stays its own once it's put right, until the next set. A dock
 * scrolled to its end would go down by as much without it, and a second tap on + would find another number's there.
 */
@Composable
internal fun Modifier.keepsItsRoom(refused: Boolean): Modifier {
    if (LocalDockNumbers.current == null) return this
    val room = remember(LocalWindow.current) { intArrayOf(0) }
    return layout { stepper, page ->
        val placed = stepper.measure(page)
        if (refused) room[0] = placed.height
        layout(placed.width, maxOf(placed.height, room[0])) { placed.place(0, 0) }
    }
}

/**
 * On what a tap has just opened or added, which can be under the edge of what scrolls: comes into view as it's made. If the tap ended some
 * typing it's this that's brought back once the keyboard has gone.
 */
@Composable
internal fun Modifier.comesInSight(): Modifier {
    val numbers = LocalDockNumbers.current
    val place = remember { BringIntoViewRequester() }
    LaunchedEffect(place) {
        numbers?.latest = place
        // Once it's laid out.
        withFrameNanos {}
        place.bringIntoView()
    }
    return bringIntoViewRequester(place)
}

/**
 * A dock that ends in [answers] to pick from. They stay in sight, all of them, and the [numbers] over them scroll where there isn't room for
 * both, as iOS's cardio ratings do at its largest text sizes: nobody should have to guess that there's a third answer. All of it scrolls
 * where that would leave too little for the first number, and from when a number is [refused] until the next set: that number comes before
 * the answers, and once + has put it right a second tap has to find + where it was. While the keyboard is up all of it does too, also where
 * the answers would fit over it, so that what scrolls is the same from its first step to its last. What comes to where something else to
 * press was, as what scrolls changes or a tap adds one of the [rows] or takes one off, takes no tap for a double tap's time.
 */
@Composable
internal fun AnsweredDock(
    refused: RefusedNumbers,
    answers: @Composable () -> Unit,
    rows: Int = 0,
    numbers: @Composable ColumnScope.() -> Unit,
) {
    val room = LocalDockRoom.current
    val keyboard = WindowInsets.ime
    val scroll = rememberScrollState()
    val over = remember { DockNumbers() }
    var wasRefused by remember { mutableStateOf(false) }
    if (refused.all.isNotEmpty()) wasRefused = true
    val places = placesThatMoveWith(rows)
    LaunchedEffect(over, places) {
        snapshotFlow { over.scrollWhole.value }.drop(1).collectLatest {
            val latest = over.latest
            over.latest = over.typing
            if (latest != null) {
                latest.bringIntoView()
                places.move()
            }
        }
    }
    val answering: @Composable () -> Unit = {
        CompositionLocalProvider(LocalPressPlaces provides places) {
            Box(Modifier.ignoringSecondTap(places.moves.intValue, fromTheFirst = false, places)) { answers() }
        }
    }
    val scrolling: @Composable () -> Unit = {
        CompositionLocalProvider(LocalDockNumbers provides over, LocalPressPlaces provides places) {
            Column(
                Modifier
                    .fillMaxWidth()
                    .scrollMark(scroll)
                    .pageScroll(scroll)
                    .ignoringSecondTap(places.moves.intValue, fromTheFirst = false, places)
                    .onPlaced { over.column = it },
                verticalArrangement = Arrangement.spacedBy(DOCK_GAP),
                content = numbers,
            )
        }
    }
    Layout(listOf(scrolling, answering)) { (above, below), page ->
        val foot = below.single().measure(page.copy(minHeight = 0))
        val gap = DOCK_GAP.roundToPx()
        val left = room.intValue - gap - foot.height
        val whole = wasRefused || keyboard.getBottom(this) > 0 || left < maxOf(over.firstEnds.intValue, 1)
        if (Snapshot.withoutReadObservation { over.scrollWhole.value } != whole) places.move()
        over.scrollWhole.value = whole
        val top = above.single().measure(page.copy(minHeight = 0, maxHeight = if (whole) NO_END else left))
        layout(page.maxWidth, top.height + gap + foot.height) {
            top.place(0, 0)
            foot.place(0, top.height + gap)
        }
    }
}

/**
 * Where what can be pressed stands in a part of a page that a tap makes longer or shorter by one of its [rows], or that says itself when it
 * moves: for its [LocalPressPlaces] and its hold. Nothing has moved any longer once a double tap's time has gone.
 */
@Composable
internal fun placesThatMoveWith(rows: Int): PressPlaces {
    // Known by the window they're in: in another they'd say nothing.
    val places = remember(LocalWindow.current) { PressPlaces() }
    val had = remember(places) { intArrayOf(rows) }
    if (had[0] != rows) {
        had[0] = rows
        places.move()
    }
    val doubleTap = LocalViewConfiguration.current.doubleTapTimeoutMillis
    LaunchedEffect(places) {
        snapshotFlow { places.moves.intValue }.drop(1).collectLatest {
            delay(doubleTap)
            places.rest()
        }
    }
    return places
}

/**
 * A mark beside what can [scroll], as long as the share of it that shows, for as long as there's more: the edge can fall between two rows, and
 * then nothing else says so. It's drawn in the slab's padding, which is [inside] what scrolls for the slab itself.
 */
@Composable
private fun Modifier.scrollMark(
    scroll: ScrollState,
    inside: Dp = 0.dp,
): Modifier {
    val colour = Ink.text3.resolve()
    return drawWithContent {
        drawContent()
        val more = scroll.maxValue
        if (more <= 0 || more == Int.MAX_VALUE) return@drawWithContent
        val wide = 3.dp.toPx()
        val track = size.height - inside.toPx() * 2
        val long = track * size.height / (size.height + more)
        val down = inside.toPx() + (track - long) * scroll.value / more
        val start = Offset(size.width - inside.toPx() + 6.dp.toPx(), down)
        drawRoundRect(colour, start, Size(wide, long), CornerRadius(wide / 2))
    }
}

/** The question before mobility, in the engine's words as of now, and its two answers. */
@Composable
private fun MobilityQuestion(
    text: String,
    send: (SessionRequest) -> Unit,
) {
    Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Eyebrow(stringResource(R.string.dock_mobility))
            BasicText(
                text,
                modifier = Modifier.testTag("session.mobilityQuestion"),
                style =
                    TextStyle(
                        fontSize = 20.sp,
                        lineHeight = 26.sp,
                        fontWeight = FontWeight.SemiBold,
                        color = Ink.text.resolve(),
                    ),
            )
        }
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp), modifier = Modifier.fillMaxWidth()) {
            InkButton(
                stringResource(R.string.dock_mobility_do_it),
                enabled = true,
                testTag = "session.mobilityDoIt",
                onClick = { send(SessionRequest.of(SessionActions.MOBILITY_DO)) },
                modifier = Modifier.weight(1f),
            )
            InkSecondaryButton(
                stringResource(R.string.session_skip),
                testTag = "session.mobilitySkip",
                onClick = { send(SessionRequest.of(SessionActions.MOBILITY_SKIP)) },
                modifier = Modifier.weight(1f),
            )
        }
    }
}

/** Every set is done: Undo for the last one (there is no rest after it to hold Undo), and Finish session. */
@Composable
private fun EverySetDone(
    undo: JustLoggedView?,
    onFinish: () -> Unit,
    onUndo: (JustLoggedView) -> Unit,
) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Eyebrow(stringResource(R.string.dock_every_set_done), modifier = Modifier.weight(1f))
        if (undo?.undoes != null) UndoButton(undo, tag = "session.undo") { onUndo(undo) }
    }
    InkButton(
        stringResource(R.string.dock_finish),
        enabled = true,
        testTag = "session.finish",
        onClick = onFinish,
    )
}

/** Undo for the set just logged, at the top right of the rest and of the end: the set is open again with the numbers it had. */
@Composable
internal fun UndoButton(
    logged: JustLoggedView,
    tag: String,
    onClick: () -> Unit,
) {
    val strings = strings()
    val spoken = nameAndHint(LiveText.undoLabel(logged, strings), LiveText.undoHint(logged, strings))
    Box(
        Modifier
            .heightIn(min = 48.dp)
            .widthIn(min = 48.dp)
            .testTag(tag)
            .clickable(role = Role.Button, onClick = onClick)
            .spokenAs(spoken)
            .padding(horizontal = 10.dp),
        contentAlignment = Alignment.Center,
    ) {
        BasicText(
            stringResource(R.string.dock_undo),
            style = TextStyle(fontSize = 15.sp, fontWeight = FontWeight.SemiBold, color = Ink.text2.resolve()),
        )
    }
}

/** A thin line between the rest's rows. */
@Composable
internal fun DockHairline() {
    Box(Modifier.fillMaxWidth().height(1.dp).background(Ink.hairline.resolve()))
}

/**
 * Whether the text is large enough that the dock's rows stack one over the other (as iOS's do at accessibility sizes) and
 * what only decorates is left out.
 */
@Composable
internal fun largeText(): Boolean = LocalDensity.current.fontScale >= DOCK_STACKED_FONT_SCALE

/**
 * The moment now, kept up to date on every second of [alignedTo] (a start or an end) until [until] and no further, so a
 * countdown or a clock reads whole seconds without a frame's work. Display only: nothing here decides anything. [clock] is the
 * phone's, as Swift's moments are, unless what is counted has to go on when that is set.
 */
@Composable
internal fun tickingNow(
    alignedTo: Long,
    until: Long? = null,
    clock: () -> Long = System::currentTimeMillis,
): State<Long> =
    produceState(initialValue = clock(), alignedTo, until) {
        while (true) {
            val now = clock()
            value = now
            if (until != null && now >= until) break
            delay(MILLIS_A_SECOND - Math.floorMod(now - alignedTo, MILLIS_A_SECOND))
        }
    }

/** Whole seconds from [now] to [end], counting a part of a second as the whole one, as iOS's countdown does; none before zero. */
internal fun secondsLeft(
    end: Long,
    now: Long,
): Long = Math.floorDiv(end - now + MILLIS_A_SECOND - 1, MILLIS_A_SECOND).coerceAtLeast(0)

/** Whole seconds since [start]. */
internal fun secondsSince(
    start: Long,
    now: Long,
): Long = Math.floorDiv(now - start, MILLIS_A_SECOND).coerceAtLeast(0)

/**
 * A set's value as the dock sets it: the figures [figureSp] and the unit beside them small, one line that shrinks rather than
 * wraps. The words and where they split are LiveText's.
 */
@Composable
internal fun RunsText(
    runs: List<LiveText.Run>,
    figureSp: Float,
    modifier: Modifier = Modifier,
    figureColor: Color = Ink.text.resolve(),
) {
    val small = Ink.text2.resolve()
    val words =
        buildAnnotatedString {
            for (run in runs) {
                if (run.figure) {
                    append(run.text)
                } else {
                    withStyle(
                        SpanStyle(fontSize = (SMALL_SP / figureSp).em, fontWeight = FontWeight.SemiBold, color = small),
                    ) {
                        append(run.text)
                    }
                }
            }
        }
    BasicText(
        words,
        modifier = modifier,
        maxLines = 1,
        style =
            TextStyle(
                fontSize = figureSp.sp,
                fontWeight = FontWeight.Bold,
                fontFeatureSettings = "tnum",
                color = figureColor,
            ),
        autoSize = TextAutoSize.StepBased(minFontSize = (figureSp * MIN_SCALE).sp, maxFontSize = figureSp.sp),
    )
}

private const val SMALL_SP = 14f
private const val MIN_SCALE = 0.6f
