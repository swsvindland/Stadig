package dev.svindland.stadig.macro.composer

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.gestures.BringIntoViewSpec
import androidx.compose.foundation.gestures.LocalBringIntoViewSpec
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.ime
import androidx.compose.foundation.layout.imeAnimationTarget
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.layout.wrapContentWidth
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.foundation.text.input.setTextAndPlaceCursorAtEnd
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusProperties
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.focusTarget
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.input.InputMode
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.IntrinsicMeasurable
import androidx.compose.ui.layout.IntrinsicMeasureScope
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.layout.Measurable
import androidx.compose.ui.layout.MeasurePolicy
import androidx.compose.ui.layout.MeasureResult
import androidx.compose.ui.layout.MeasureScope
import androidx.compose.ui.layout.MultiContentMeasurePolicy
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalInputModeManager
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.LocalUndoHeight
import dev.svindland.stadig.design.UndoPlace
import dev.svindland.stadig.design.ignoringSecondTap
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.macro.LocalRoomForTheField
import dev.svindland.stadig.macro.MAX_CONTENT_WIDTH
import dev.svindland.stadig.macro.RoomForTheField
import dev.svindland.stadig.macro.shared.MacroComposerPart
import dev.svindland.stadig.macro.shared.MacroComposerState
import dev.svindland.stadig.macro.shared.MacroComposerViewModel
import dev.svindland.stadig.macro.shared.MacroWordsLeft
import kotlinx.coroutines.flow.dropWhile
import kotlinx.coroutines.flow.first

/** How far over the composer its ground fades in, so that what scrolls under it isn't sliced at a label. */
private val FADE = 40.dp

/** The room at the foot of a tab's page that the composer stands on: what the page scrolls ends clear of it. Nothing without one. */
internal val LocalFootRoom = compositionLocalOf { PaddingValues() }

/**
 * For what scrolls a tab's page: what gets the focus in [content] is brought clear of the composer and of the Undo message over it, and
 * not only into the page, which goes on under them. What scrolls by itself inside of it, sideways or in a menu, is in a [ScrollsByItself].
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
internal fun ClearOfTheComposer(content: @Composable () -> Unit) {
    val room = LocalFootRoom.current
    val message = LocalUndoHeight.current
    val density = LocalDensity.current
    val clear =
        remember(room, message, density) {
            object : BringIntoViewSpec {
                override fun calculateScrollDistance(
                    offset: Float,
                    size: Float,
                    containerSize: Float,
                ): Float {
                    val foot = with(density) { room.calculateBottomPadding().toPx() } + message()
                    return super.calculateScrollDistance(offset, size, maxOf(0f, containerSize - foot))
                }
            }
        }
    CompositionLocalProvider(LocalBringIntoViewSpec provides clear, content = content)
}

/** In a [ClearOfTheComposer]: the whole of what scrolls here is in sight. */
@OptIn(ExperimentalFoundationApi::class)
@Composable
internal fun ScrollsByItself(content: @Composable () -> Unit) =
    CompositionLocalProvider(LocalBringIntoViewSpec provides WHOLE, content = content)

@OptIn(ExperimentalFoundationApi::class)
private val WHOLE = object : BringIntoViewSpec {}

/**
 * A tab's [page] with the composer at its foot, as every tab has on iOS: one field, where what's typed is logged to [day] (null is
 * today, whichever day that is by then), and which says so when it's empty ([placeholder]). What it could be comes up over the field,
 * the best of it nearest, and Return logs that; with the keyboard up and nothing typed, today's usual foods are a tap each. While it's in
 * use ([ComposerFocus]) the page gives way to what's left of the day now and after what's typed, the same on every tab.
 *
 * The page keeps its room and its place while it's covered, whatever the keyboard does, and is under the composer the rest of the time:
 * it ends what it scrolls with [LocalFootRoom], in a [ClearOfTheComposer]. The Undo snackbar stands over the composer.
 *
 * [tag] is where it is, for its test tags: "today" on Today and "tab" on the others. [onFind] opens the logger with words that nothing
 * was found for; without one, they're only said to be that.
 */
@Composable
internal fun WithComposer(
    model: MacroComposerViewModel,
    day: String?,
    placeholder: String,
    tag: String,
    modifier: Modifier = Modifier,
    onFind: ((String) -> Unit)? = null,
    page: @Composable () -> Unit,
) {
    val state by model.state.collectAsStateWithLifecycle()
    val field = rememberTextFieldState()
    val held = remember { ComposerFocus() }
    val typing = held.isInUse
    val focus = LocalFocusManager.current
    val input = LocalInputModeManager.current
    val aside = remember { FocusAside() }
    val close =
        remember(focus, input, aside) {
            { if (input.inputMode == InputMode.Touch) focus.clearFocus() else aside.take() }
        }
    // Before the next touch or key: that logs to the day in sight.
    SideEffect { model.show(day) }
    Tell(model, field, typing)
    LaunchedEffect(state.left) { state.left?.let { model.took(it, done = field.take(it)) } }
    WhenTheKeyboardGoes(held, close)
    BackHandler(enabled = typing, onBack = close)

    val typed = field.text.isNotBlank()
    val density = LocalDensity.current
    val room = remember(density) { ComposerRoom(density) }
    val bars = WindowInsets.safeDrawing
    val ime = WindowInsets.ime
    val needs = LocalRoomForTheField.current
    Layout(
        contents =
            listOf(
                { UndoPlace { Page(state, room, covered = typing, aside, close, page) } },
                { Ground(fades = !typing) },
                {
                    // There when nothing is over the field too, so that a tap on what goes isn't followed by one on what comes in its
                    // place. A search's answer changes the rows by itself, and so does a log.
                    Box(
                        Modifier
                            .ignoringSecondTap(
                                listOf(state.offered(typed), state.logs, state.problem != null),
                                fromTheFirst = false,
                            ).onFocusChanged { held.isOverIt = it.hasFocus },
                    ) {
                        // As it's drawn: by the time of a tap there can be another.
                        val drawn = state
                        val screen = drawn.screen
                        if (drawn.problem != null) {
                            ComposerProblem(
                                onRetry = {
                                    held.backToTheField()
                                    model.retry()
                                },
                            )
                        } else if (typed && screen != null) {
                            ComposerMatches(
                                screen,
                                tag,
                                onLog = { match ->
                                    held.backToTheField()
                                    model.log(match, screen, field.text.toString())
                                },
                                onFind,
                            )
                        } else if (typing && !typed) {
                            UsualTiles(drawn, tag, onLog = { tile -> model.log(tile, drawn) })
                        }
                    }
                },
                {
                    ComposerFoot(if (typed) state.screen?.earlier.orEmpty() else emptyList()) {
                        ComposerField(
                            field,
                            placeholder,
                            tag,
                            held,
                            onLog = model::log,
                            onClose = close,
                        )
                    }
                },
                { Box(Modifier.windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Bottom))) },
            ),
        modifier = modifier.fillMaxSize(),
        measurePolicy =
            remember(room, typing, typed, bars, ime, needs) { ComposerLayout(room, typing, typed, bars, ime, needs) },
    )
}

/** Has [model] hear of the words at each change, and of the keyboard. It outlives this, and hears that the keyboard is lost then. */
@Composable
private fun Tell(
    model: MacroComposerViewModel,
    field: TextFieldState,
    typing: Boolean,
) {
    LaunchedEffect(model, field) { snapshotFlow { field.text.toString() }.collect(model::type) }
    SideEffect { model.typing(typing) }
    DisposableEffect(model) { onDispose { model.typing(false) } }
}

/** Has what's [left] of its words, if it has them still. */
private fun TextFieldState.take(left: MacroWordsLeft): Boolean {
    if (text.toString() != left.from) return false
    setTextAndPlaceCursorAtEnd(left.to)
    return true
}

/**
 * Where the focus is in a composer. It's in use for as long as anything of it has the focus: what's over the field is only there then,
 * and Tab goes from the field to that and back. A finger gives the focus to the field alone.
 */
@Stable
internal class ComposerFocus {
    /** The field has it, and with it the keyboard. */
    var isInField by mutableStateOf(false)

    /** The field has it, or the button beside it. */
    var isInRow by mutableStateOf(false)

    /** What's over the field has it: a match, a tile, Try again. */
    var isOverIt by mutableStateOf(false)

    val isInUse get() = isInRow || isOverIt

    val field = FocusRequester()

    /** Before what has the focus goes, pressed with a key: the words it was for are done with, and the next food is typed. */
    fun backToTheField() {
        if (isInUse && !isInField) field.requestFocus()
    }
}

/**
 * A field keeps the focus as Android takes the keyboard away, for Back or the keyboard's own way out. Here the page is under both, so
 * [close] is called as it starts down. One that never came up, with keys on a desk, is over with Back or the field's own button. One that
 * goes because the focus has left the field for what's over it is no way out.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun WhenTheKeyboardGoes(
    held: ComposerFocus,
    close: () -> Unit,
) {
    val headed = WindowInsets.imeAnimationTarget
    val density = LocalDensity.current
    LaunchedEffect(held.isInField, headed, density) {
        if (!held.isInField) return@LaunchedEffect
        val _ = snapshotFlow { headed.getBottom(density) > 0 }.dropWhile { !it }.first { !it }
        if (held.isInField) close()
    }
}

/**
 * Where the focus goes as the field is closed with a key. Android leaves no window without it then, and gives it to the first thing
 * there is: the field again, since the page is still covered. This is the page itself, which nothing else can give the focus to, and the
 * next Tab goes on to what's in it.
 */
@Stable
private class FocusAside {
    private val requester = FocusRequester()
    private var open by mutableStateOf(false)

    val place =
        Modifier
            .focusRequester(requester)
            .onFocusChanged { if (!it.isFocused) open = false }
            .focusProperties { canFocus = open }
            .focusTarget()

    fun take() {
        open = true
        val _ = requester.requestFocus()
    }
}

/** What the rows over the field say, of each: their ids are others in every answer. */
private fun MacroComposerState.offered(typed: Boolean): List<Any> =
    if (typed) screen?.matches.orEmpty().map { it.copy(id = "") } else tiles

/** The tab's page, or with the keyboard up what's left of the day. The page is there all the while, and isn't drawn or read then. */
@Composable
private fun Page(
    state: MacroComposerState,
    room: ComposerRoom,
    covered: Boolean,
    aside: FocusAside,
    onClose: () -> Unit,
    page: @Composable () -> Unit,
) = Layout(
    content = {
        // It hears nothing of the keyboard: its room is what it was before that came.
        Box(Modifier.consumeWindowInsets(WindowInsets.ime)) {
            CompositionLocalProvider(LocalFootRoom provides room.underThePage, content = page)
        }
        if (covered) TypingCover(state, onClose)
    },
    // The second tap of a double tap that sent the keyboard away isn't for the page that's back.
    modifier = Modifier.ignoringSecondTap(covered, fromTheFirst = false).then(aside.place),
    measurePolicy = remember(room) { PageLayout(room) },
)

/** The ground behind the composer. What's on the page goes under it, and [fades] out over the last of the way: what covers it doesn't. */
@Composable
private fun Ground(fades: Boolean) {
    val ground = Ink.ground.resolve()
    Box(
        Modifier
            .fillMaxSize()
            // A touch beside the field isn't for a row under it.
            .pointerInput(Unit) {}
            .drawBehind {
                if (fades) {
                    val fade = FADE.toPx()
                    val colors = listOf(ground.copy(alpha = 0f), ground.copy(alpha = 0.85f), ground)
                    drawRect(
                        Brush.verticalGradient(colors, startY = -fade, endY = 0f),
                        topLeft = Offset(0f, -fade),
                        size = Size(size.width, fade),
                    )
                }
                drawRect(ground)
            },
    )
}

/**
 * The [field], and over it the foods typed before the one being typed. They go where there isn't room for both, as on a phone on its side
 * with a failure's bar up: the field is what can't be done without, and what Return logs says how many go with it.
 */
@Composable
internal fun ComposerFoot(
    earlier: List<MacroComposerPart>,
    field: @Composable () -> Unit,
) = Layout(
    content = {
        ComposerChips(earlier)
        field()
    },
    modifier = Modifier.atTheFoot().padding(vertical = 8.dp),
    measurePolicy = FootLayout,
)

private object FootLayout : MeasurePolicy {
    override fun MeasureScope.measure(
        measurables: List<Measurable>,
        constraints: Constraints,
    ): MeasureResult {
        val loose = constraints.copy(minHeight = 0)
        val field = measurables.last().measure(loose)
        val chips = measurables.dropLast(1).firstOrNull()?.measure(loose.copy(maxHeight = Constraints.Infinity))
        val over = chips?.let { it.height + 8.dp.roundToPx() } ?: 0
        val fits = over + field.height <= constraints.maxHeight
        return layout(constraints.maxWidth, field.height + if (fits) over else 0) {
            if (fits) chips?.place(0, 0)
            field.place(0, if (fits) over else 0)
        }
    }

    /** The field's alone. */
    override fun IntrinsicMeasureScope.minIntrinsicHeight(
        measurables: List<IntrinsicMeasurable>,
        width: Int,
    ): Int = measurables.last().minIntrinsicHeight(width)
}

/** As wide as the page's own things are, clear of the system's bars at the sides. */
@Composable
internal fun Modifier.atTheFoot(): Modifier =
    fillMaxWidth()
        .windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Horizontal))
        .wrapContentWidth()
        .widthIn(max = MAX_CONTENT_WIDTH)
        .fillMaxWidth()
        .padding(horizontal = 16.dp)

/** The room a page has under a composer, in pixels: as tall as it was before the keyboard came, and what it leaves free at its foot. */
private class ComposerRoom(
    density: Density,
) {
    var height by mutableIntStateOf(0)
    var foot by mutableIntStateOf(0)

    /** Read as the page is laid out, so that it's in step with the composer. */
    val underThePage =
        object : PaddingValues {
            override fun calculateLeftPadding(layoutDirection: LayoutDirection) = 0.dp

            override fun calculateTopPadding() = 0.dp

            override fun calculateRightPadding(layoutDirection: LayoutDirection) = 0.dp

            override fun calculateBottomPadding() = with(density) { foot.toDp() }
        }
}

/**
 * From the foot: the keyboard, the field, what's over the field, and the page or what covers it in the room that's left. What's over
 * the field scrolls once it would leave none for the header, or on the page more than two thirds of it covered. With words typed the
 * best match comes before the header, where there isn't room for both: it's what Return logs.
 */
private class ComposerLayout(
    private val room: ComposerRoom,
    private val typing: Boolean,
    private val typed: Boolean,
    private val bars: WindowInsets,
    private val ime: WindowInsets,
    private val needs: RoomForTheField,
) : MultiContentMeasurePolicy {
    override fun MeasureScope.measure(
        measurables: List<List<Measurable>>,
        constraints: Constraints,
    ): MeasureResult {
        val (page, ground, over, foot, keyboard) = measurables.map { it.firstOrNull() }
        val wide = Constraints(minWidth = constraints.maxWidth, maxWidth = constraints.maxWidth)
        val covered = checkNotNull(keyboard).measure(wide).height
        val height = maxOf(0, constraints.maxHeight - covered)
        // By the keyboard itself: with a failure's bar at the window's foot, that is what stands clear of it, and there's nothing left to.
        if (ime.getBottom(this) == 0 || room.height == 0) room.height = constraints.maxHeight
        needs.field = checkNotNull(foot).minIntrinsicHeight(constraints.maxWidth) + bars.getTop(this)

        val field = foot.measure(wide.copy(maxHeight = height))
        val free = height - field.height
        val left = if (typing) checkNotNull(page).minIntrinsicHeight(constraints.maxWidth) else height / 3
        val best = if (typing && typed) over?.minIntrinsicHeight(constraints.maxWidth) ?: 0 else 0
        val most = maxOf(0, free - left, minOf(best, free - bars.getTop(this)))
        val rows = over?.measure(wide.copy(maxHeight = most))
        val taken = field.height + (rows?.height ?: 0)
        if (!typing) room.foot = taken + FADE.roundToPx()

        val top = height - taken
        val behind = checkNotNull(ground).measure(Constraints.fixed(constraints.maxWidth, constraints.maxHeight - top))
        val tab = checkNotNull(page).measure(Constraints.fixed(constraints.maxWidth, top))
        return layout(constraints.maxWidth, constraints.maxHeight) {
            tab.place(0, 0)
            behind.place(0, top)
            rows?.place(0, top)
            field.place(0, height - field.height)
        }
    }
}

/** The page at the size it has with no keyboard, and what covers it at the size there is. As little as they can do with is the header. */
private class PageLayout(
    private val room: ComposerRoom,
) : MeasurePolicy {
    override fun MeasureScope.measure(
        measurables: List<Measurable>,
        constraints: Constraints,
    ): MeasureResult {
        val page = measurables[0].measure(Constraints.fixed(constraints.maxWidth, room.height))
        val cover = measurables.getOrNull(1)?.measure(Constraints.fixed(constraints.maxWidth, constraints.maxHeight))
        return layout(constraints.maxWidth, constraints.maxHeight) { (cover ?: page).place(0, 0) }
    }

    override fun IntrinsicMeasureScope.minIntrinsicHeight(
        measurables: List<IntrinsicMeasurable>,
        width: Int,
    ): Int = measurables.getOrNull(1)?.minIntrinsicHeight(width) ?: 0
}
