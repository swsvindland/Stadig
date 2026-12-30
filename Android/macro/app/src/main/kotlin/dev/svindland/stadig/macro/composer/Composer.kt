package dev.svindland.stadig.macro.composer

import android.view.View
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
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.focus.FocusDirection
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusProperties
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.focusTarget
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.input.InputMode
import androidx.compose.ui.input.InputModeManager
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEvent
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.isShiftPressed
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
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
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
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
import dev.svindland.stadig.macro.roomUnderTheMessage
import dev.svindland.stadig.macro.shared.MacroComposerPart
import dev.svindland.stadig.macro.shared.MacroComposerState
import dev.svindland.stadig.macro.shared.MacroComposerViewModel
import dev.svindland.stadig.macro.shared.MacroWordsLeft
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.dropWhile
import kotlin.time.Duration.Companion.milliseconds

/**
 * How far over the composer the page fades out, so that what scrolls under it isn't sliced at a label. Not at all with a screen reader: it
 * brings what it comes to as far as the page's foot, and whoever sees some of the screen is to be able to read it there.
 */
private val FADE = 40.dp

/** What a page is to have over the composer: its heading, clear of the bars and of the fade. */
private val HEADING = 148.dp

/**
 * The foot of a tab's page. What the page scrolls stands over the [composer], and not under it: what's there is in sight to a screen
 * reader, which would stop at what nobody can see. In it, the last thing ends clear of the [fade]. Neither is any room without a composer.
 *
 * With a screen reader on the Undo message stands there until it's answered, and there is no fade: what's last ends clear of the message
 * instead, or there would be no reading it. [covered] is what the two cover now, in pixels.
 */
internal class FootRoom(
    val composer: PaddingValues = PaddingValues(),
    val fade: PaddingValues = PaddingValues(),
    val covered: () -> Float = { 0f },
)

internal val LocalFootRoom = compositionLocalOf { FootRoom() }

/**
 * For what scrolls a tab's page: what gets the focus in [content] is brought clear of the page's fade and of the Undo message, which are
 * over its foot. What scrolls by itself inside of it, sideways or in a menu, is in a [ScrollsByItself].
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
internal fun ClearOfTheComposer(content: @Composable () -> Unit) {
    val foot = LocalFootRoom.current
    val clear =
        remember(foot) {
            object : BringIntoViewSpec {
                override fun calculateScrollDistance(
                    offset: Float,
                    size: Float,
                    containerSize: Float,
                ): Float = super.calculateScrollDistance(offset, size, maxOf(0f, containerSize - foot.covered()))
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
 * what it scrolls ends as [LocalFootRoom] has it, in a [ClearOfTheComposer]. The Undo snackbar stands over the composer.
 *
 * [tag] is where it is, for its test tags: "today" on Today and "tab" on the others. [onFind] opens the logger with words that nothing
 * was found for, by Return or by a tap on them: they go there, and the page is in sight again when that closes. It says whether it did:
 * with the logger open already they stay here. A [bar] takes the composer's place for as long as there is one, and leaves the words that
 * are in the field.
 */
@Composable
internal fun WithComposer(
    model: MacroComposerViewModel,
    day: String?,
    placeholder: String,
    tag: String,
    modifier: Modifier = Modifier,
    bar: (@Composable () -> Unit)? = null,
    onFind: (String) -> Boolean,
    page: @Composable () -> Unit,
) {
    val state by model.state.collectAsStateWithLifecycle()
    val field = rememberTextFieldState()
    val input = LocalInputModeManager.current
    val held = remember(input) { ComposerFocus(input) }
    val typing = held.isInUse
    val focus = LocalFocusManager.current
    val view = LocalView.current
    val aside = remember { FocusAside() }
    val wayBack = remember { WayBack() }
    val close =
        remember(focus, input, aside, held) {
            {
                if (input.inputMode == InputMode.Touch) focus.clearFocus() else aside.take()
                // After it: the focus that's let go of there is no finger's doing. One the field never took would keep this in use.
                held.isOwed = false
            }
        }
    // Before the next touch or key: that logs to the day in sight.
    SideEffect { model.show(day) }
    Tell(model, field, typing)
    LaunchedEffect(held.isOwed) { if (held.isOwed) held.field.requestFocus() }
    LaunchedEffect(state.left) { state.left?.let { model.took(it, done = field.take(it)) } }
    LaunchedEffect(state.find) {
        val words = state.find ?: return@LaunchedEffect
        val opened = onFind(words)
        if (opened) close()
        model.found(words, opened)
    }
    WhenTheKeyboardGoes(held, close)
    LaunchedEffect(wayBack.isTaken) {
        // The page is laid out uncovered by the time this runs.
        if (wayBack.isTaken) {
            val _ = focus.moveFocus(FocusDirection.Previous)
        }
    }
    BackHandler(enabled = typing, onBack = close)

    // Nothing's typed that a bar stands over: the matches come back with the field.
    val typed = field.text.isNotBlank() && bar == null
    val density = LocalDensity.current
    val room = remember(density) { ComposerRoom(density) }
    val bars = WindowInsets.safeDrawing
    val ime = WindowInsets.ime
    val needs = LocalRoomForTheField.current
    Layout(
        contents =
            listOf(
                { UndoPlace { Page(state, room, covered = typing, aside, close, page) } },
                { Ground(wayBack.place) },
                {
                    // There when nothing is over the field too, so that a tap on what goes isn't followed by one on what comes in its
                    // place. A search's answer changes the rows by itself, and so does a log.
                    Box(
                        Modifier
                            .ignoringSecondTap(
                                listOf(state.offered(typed), state.logs, state.problem != null),
                                fromTheFirst = false,
                            ).onFocusChanged { held.isOverIt(it.hasFocus) },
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
                            )
                        } else if (typing && !typed) {
                            UsualTiles(drawn, tag, onLog = { tile -> model.log(tile, drawn) })
                        }
                    }
                },
                {
                    ComposerFoot(if (typed) state.screen?.earlier.orEmpty() else emptyList()) {
                        Box(Modifier.ignoringSecondTap(bar == null, fromTheFirst = false)) {
                            if (bar != null) {
                                bar()
                            } else {
                                ComposerField(
                                    field,
                                    placeholder,
                                    tag,
                                    held,
                                    onLog = model::log,
                                    onClose = close,
                                )
                            }
                        }
                    }
                },
                { Box(Modifier.windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Bottom))) },
            ),
        modifier =
            modifier.fillMaxSize().onPreviewKeyEvent {
                held.hearsAKey(view)
                wayBack.hears(it)
            },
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
internal class ComposerFocus(
    private val input: InputModeManager,
) {
    /** The field has it, and with it the keyboard. */
    var isInField by mutableStateOf(false)

    /** The button beside the field has it. */
    private var isBeside by mutableStateOf(false)

    /** What's over the field has it: a match, a tile, Try again. */
    private var isOverIt by mutableStateOf(false)

    /**
     * A finger came down, and Android took the focus from where a key had put it, or what had it has gone. Neither is a way out: the field
     * is to have it. The keyboard waits for a finger on the field itself, or what this one is on would move from under it. True until the
     * field loses the focus again.
     */
    var isOwed by mutableStateOf(false)

    val isInUse get() = isInField || isBeside || isOverIt || isOwed

    fun isBeside(now: Boolean) {
        if (isBeside && !now) lost()
        isBeside = now
    }

    fun isOverIt(now: Boolean) {
        if (isOverIt && !now) lost()
        isOverIt = now
    }

    /** A key is doing what it does, going down or let go of, which may be what the focus goes with. */
    private var isKeyAtWork = false

    /**
     * Before a key does anything, in [view]. It has done what it does by the next thing done there. When it's let go of may never be heard:
     * the keyboard on the screen hears a key first, and one that's on its way out keeps that to itself.
     */
    fun hearsAKey(view: View) {
        isKeyAtWork = true
        view.post { isKeyAtWork = false }
    }

    /** By a key it's the way out. A finger is none, and neither is what had the focus going by itself, as the matches do for a failure. */
    private fun lost() {
        if (input.inputMode == InputMode.Touch || !isKeyAtWork) isOwed = true
    }

    val field = FocusRequester()

    /**
     * How many times Enter or a tap was just for the words in the field, until a double tap's time is up. The second of two finds the field
     * empty, or finds the focus in it that the first gave back: as a Return it would be the way out, or log words nobody has seen a match for.
     */
    var presses by mutableIntStateOf(0)

    /** Before what has the focus goes, pressed with a key: the words it was for are done with, and the next food is typed. */
    fun backToTheField() {
        presses += 1
        if (isInUse && !isInField) field.requestFocus()
    }
}

/**
 * A field keeps the focus as Android takes the keyboard away, for Back or the keyboard's own way out. Here the page is under both, so
 * [close] is called as it starts down. One that never came up, with keys on a desk, is over with Back or the field's own button. One that
 * goes because the focus has left the field for what's over it is no way out.
 *
 * Asked for a moment after it has gone, Android says that it's coming, that it isn't, and then brings it. So one that hasn't been all the
 * way up has [COMES_BACK] to be on its way again. So has one that was there already as the field got the focus: it can be the one before, whose
 * going Android hasn't told of yet, though it has another face by now. And one that's asked for before that has moved stands as high as it from the
 * start: it has been up once it has stood there for as long.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun WhenTheKeyboardGoes(
    held: ComposerFocus,
    close: () -> Unit,
) {
    val now = WindowInsets.ime
    val headed = WindowInsets.imeAnimationTarget
    val density = LocalDensity.current
    LaunchedEffect(held.isInField, now, headed, density) {
        if (!held.isInField) return@LaunchedEffect
        var whose = Whose.LAST
        var stood = 0
        var wasUp = false
        // Only what changes comes, and not each frame of the way.
        val keyboard =
            snapshotFlow {
                val whole = headed.getBottom(density)
                val there = now.getBottom(density)
                when {
                    there == 0 || (whole == 0 && there < stood) -> whose = Whose.OWN
                    whole == 0 && whose == Whose.LAST -> whose = Whose.EITHER
                }
                if (whole > 0) stood = there
                when {
                    whole == 0 -> Keyboard.GONE
                    there < whole -> Keyboard.COMING
                    else -> Keyboard.UP
                }
            }
        keyboard
            .dropWhile { it == Keyboard.GONE }
            .collectLatest {
                if (it == Keyboard.UP && whose != Whose.LAST) {
                    if (whose == Whose.EITHER) delay(COMES_BACK)
                    wasUp = true
                }
                if (it != Keyboard.GONE) return@collectLatest
                if (!wasUp) delay(COMES_BACK)
                if (held.isInField) close()
            }
    }
}

/** Where the window has the phone's keyboard: [GONE] as soon as it's on its way down. */
private enum class Keyboard { GONE, COMING, UP }

/**
 * The one that's there is the [LAST] one's until Android tells of its going. From then on it can be [EITHER], and it's the field's [OWN] once there
 * was none or the last one had begun to go down.
 */
private enum class Whose { LAST, EITHER, OWN }

/**
 * It sets out again only once the motion it was called off in has gone on to its end. Of 20 on an emulator, one at about a phone's own speed
 * was back after 441 ms, and with the Mac busy they took up to 2.3 s, 12 of them more than half a second. Words that are being typed
 * would go on into nothing, which is worse than a field that stands there a moment longer.
 */
private val COMES_BACK = 1_500.milliseconds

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

/**
 * Where Shift-Tab goes from the first thing in a composer: to the page before it, as Tab goes on from the last. The page is covered then,
 * and what's on it can't have the focus, so this has it until the page is back, and passes it on to the last thing there. The focus went
 * round otherwise, from the field to the button beside it for good.
 */
@Stable
private class WayBack {
    /** Nothing else leads here: not Tab, an arrow, or Android as it looks for something to give the focus to. */
    private var open by mutableStateOf(false)

    var isTaken by mutableStateOf(false)
        private set

    val place =
        Modifier
            .onFocusChanged { isTaken = it.isFocused }
            .focusProperties { canFocus = open }
            .focusTarget()

    /** Before the key does anything. It's still for what has the focus. */
    fun hears(event: KeyEvent): Boolean {
        if (event.type == KeyEventType.KeyDown) open = event.key == Key.Tab && event.isShiftPressed
        return false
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
) {
    val under = roomUnderTheMessage()
    val fade = if (under == null) FADE else 0.dp
    val message = LocalUndoHeight.current
    val density = LocalDensity.current
    val foot =
        remember(room, under, fade, message, density) {
            FootRoom(room.composer, under ?: PaddingValues(bottom = fade)) { with(density) { fade.toPx() } + message() }
        }
    Layout(
        content = {
            // It hears nothing of the keyboard: its room is what it was before that came.
            Box(Modifier.consumeWindowInsets(WindowInsets.ime)) {
                CompositionLocalProvider(LocalFootRoom provides foot, content = page)
            }
            if (covered) TypingCover(state, onClose)
        },
        // The second tap of a double tap that sent the keyboard away isn't for the page that's back.
        modifier =
            Modifier
                .ignoringSecondTap(covered, fromTheFirst = false)
                .then(aside.place)
                .then(if (covered || fade == 0.dp) Modifier else Modifier.fadingOutAtTheFoot(fade)),
        measurePolicy = remember(room) { PageLayout(room) },
    )
}

/**
 * What's on the page goes into the ground over the last of its way under the composer. The page does it and not the [Ground] over it: the
 * Undo message stands between the two, on the same foot, and would fade as well.
 */
@Composable
private fun Modifier.fadingOutAtTheFoot(over: Dp): Modifier {
    val ground = Ink.ground.resolve()
    return drawWithContent {
        drawContent()
        val fade = over.toPx()
        val colors = listOf(ground.copy(alpha = 0f), ground.copy(alpha = 0.85f), ground)
        drawRect(
            Brush.verticalGradient(colors, startY = size.height - fade, endY = size.height),
            topLeft = Offset(0f, size.height - fade),
            size = Size(size.width, fade),
        )
    }
}

/** The ground behind the composer. What's on the page goes under it. */
@Composable
private fun Ground(modifier: Modifier) {
    val ground = Ink.ground.resolve()
    Box(
        modifier
            .fillMaxSize()
            // A touch beside the field isn't for a row under it.
            .pointerInput(Unit) {}
            .drawBehind { drawRect(ground) },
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

/** The room a page has under a composer, in pixels: as tall as it was before the keyboard came, and how much of that the composer is over. */
private class ComposerRoom(
    density: Density,
) {
    var height by mutableIntStateOf(0)
    var covered by mutableIntStateOf(0)

    /** The composer's own. It's read as the page is laid out, so that it's in step with it. */
    val composer =
        object : PaddingValues {
            override fun calculateLeftPadding(layoutDirection: LayoutDirection) = 0.dp

            override fun calculateTopPadding() = 0.dp

            override fun calculateRightPadding(layoutDirection: LayoutDirection) = 0.dp

            override fun calculateBottomPadding() = with(density) { covered.toDp() }
        }
}

/**
 * From the foot: the keyboard, the field, what's over the field, and the page or what covers it in the room that's left. What's over
 * the field scrolls once it would leave none for the header, or on the page more than two thirds of it covered. With words typed the
 * best match comes before the header, where there isn't room for both: it's what Return logs. A page too low to keep its heading in
 * the third that leaves it, as on a phone on its side, keeps that room, and has nothing over it where the best match isn't whole in the rest.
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
        val isLow = !typing && height / 3 < HEADING.roundToPx()
        val left =
            when {
                typing -> checkNotNull(page).minIntrinsicHeight(constraints.maxWidth)
                isLow -> HEADING.roundToPx()
                else -> height / 3
            }
        val best = if (typed && (typing || isLow)) over?.minIntrinsicHeight(constraints.maxWidth) ?: 0 else 0
        val most =
            when {
                isLow -> (free - left).takeIf { it >= best } ?: 0
                else -> maxOf(0, free - left, minOf(best, free - bars.getTop(this)))
            }
        val rows = over?.measure(wide.copy(maxHeight = most))
        val taken = field.height + (rows?.height ?: 0)
        if (!typing) room.covered = taken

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
