package dev.svindland.stadig.design

import android.graphics.Rect
import android.os.SystemClock
import android.view.ViewConfiguration
import androidx.annotation.VisibleForTesting
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.runtime.withFrameMillis
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusEventModifierNode
import androidx.compose.ui.focus.FocusState
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEvent
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.KeyInputModifierNode
import androidx.compose.ui.input.key.NativeKeyEvent
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.input.pointer.PointerEvent
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.PointerId
import androidx.compose.ui.input.pointer.PointerInputChange
import androidx.compose.ui.input.pointer.PointerType
import androidx.compose.ui.input.pointer.changedToDownIgnoreConsumed
import androidx.compose.ui.input.pointer.changedToUpIgnoreConsumed
import androidx.compose.ui.node.CompositionLocalConsumerModifierNode
import androidx.compose.ui.node.DelegatingNode
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.node.PointerInputModifierNode
import androidx.compose.ui.node.currentValueOf
import androidx.compose.ui.node.requireView
import androidx.compose.ui.platform.InspectorInfo
import androidx.compose.ui.platform.LocalViewConfiguration
import androidx.compose.ui.unit.IntSize
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch

/**
 * For a button that stays in its place while what it does changes, as a flow's way on does from [step] to step. The second tap
 * of a double tap made on one step would land on the next and press it unseen; here a touch that began before [step] had been
 * up for the system's double-tap time presses nothing. One that begins after it presses as ever, and nothing looks different
 * meanwhile. A touch begins when the finger comes down, however long a busy app takes to get to it.
 *
 * Only a tap can be the second half of a double tap. A scroll under way as the step arrives goes on, and one begun right after it
 * scrolls: a touch loses no more than its release, and not that once something has taken it for a drag. (How far it has moved doesn't say
 * that: a button presses for a finger that slid across it.) A long press opens its menu, and a stepper's button that's held repeats.
 * A mouse's click loses its press too, since that alone puts the caret in a field.
 *
 * A second press of Enter is held back as a second tap is, when the step arrived since the first: before the second came down, or before it
 * was let go of. Any other key's press is taken: an answer can come in while someone types. So is a screen reader's or a switch's, which is
 * one activation however it was made. It goes before the button's own modifiers, or on what holds the button.
 *
 * [fromTheFirst] is whether coming onto the page counts as a step's arrival. It doesn't for a page whose rows move up as others go:
 * until the first has gone, nothing has moved under the finger.
 */
fun Modifier.ignoringSecondTap(
    step: Any,
    fromTheFirst: Boolean = true,
): Modifier = this then SecondTapElement(step, fromTheFirst)

private data class SecondTapElement(
    val step: Any,
    val fromTheFirst: Boolean,
) : ModifierNodeElement<SecondTapNode>() {
    override fun create() = SecondTapNode(step, fromTheFirst)

    override fun update(node: SecondTapNode) = node.show(step)

    override fun InspectorInfo.inspectableProperties() {
        name = "ignoringSecondTap"
        properties["step"] = step
        properties["fromTheFirst"] = fromTheFirst
    }
}

/**
 * What [ignoringSecondTap] does with Enter, and nothing with touches, for the whole of a sheet: on the sheet's own modifier, which has its
 * handle in it. (Material slides the sheet to its place inside of that modifier, so a touch, which goes by the place, isn't told right
 * there. The hold on taps goes on what's in the sheet.)
 *
 * A second Enter is held back here also when the focus is somewhere else than where the first found it, and no other key came between. A
 * button can go as it's pressed, or can't be pressed again yet, and Android gives the focus to the first thing in the window. In a sheet
 * that's the handle, where Enter closes the sheet.
 */
fun Modifier.ignoringSecondEnter(step: Any): Modifier = this then SecondEnterElement(step)

private data class SecondEnterElement(
    val step: Any,
) : ModifierNodeElement<SheetEnterNode>() {
    override fun create() = SheetEnterNode(step)

    override fun update(node: SheetEnterNode) = node.show(step)

    override fun InspectorInfo.inspectableProperties() {
        name = "ignoringSecondEnter"
        properties["step"] = step
    }
}

/**
 * The menus and pickers that open over a page and close with the tap that picks. The second tap of that one lands on whatever row they
 * were over, so the page holds what's in it by [gone] ([ignoringSecondTap]'s step), and gives them this through [LocalCovers].
 */
@Stable
class Covers {
    /** How many have gone since the page came up. */
    var gone by mutableIntStateOf(0)
        internal set
}

/** The page's own [Covers]; null where it doesn't hold taps back. */
val LocalCovers = staticCompositionLocalOf<Covers?> { null }

/** Goes in a menu or a picker, for as long as it's over the page. */
@Composable
fun CoversThePage() {
    val covers = LocalCovers.current
    DisposableEffect(covers) { onDispose { if (covers != null) covers.gone++ } }
}

/**
 * On what's in a menu, a picker or a sheet over a page. It's a window of its own, and the page hears nothing of an Enter that's pressed in
 * it. If that closes it, the next lands on the page, which holds it back as the second of the two. Where there's a hold on it too, this
 * goes after that, or an Enter that's held back there is told of.
 */
fun Modifier.tellsOfEnter(): Modifier =
    onPreviewKeyEvent { event ->
        // The release is the last of it, and is what picks.
        if (event.key in ENTERS) enterOverAPage = event.nativeKeyEvent.eventTime
        false
    }

/** When Enter was last pressed over a page, or let go of. There's one keyboard, and so one of these. */
private var enterOverAPage = LONG_AGO

/** For a test: its clock starts anew, and this is from the one before. */
@VisibleForTesting
fun forgetEnters() {
    enterOverAPage = LONG_AGO
}

/** Before any touch, and far enough from the least there is that the time since then can be told. */
private const val LONG_AGO = Long.MIN_VALUE / 2

private class SecondTapNode(
    private var step: Any,
    private val fromTheFirst: Boolean,
) : DelegatingNode(),
    PointerInputModifierNode,
    CompositionLocalConsumerModifierNode {
    private val enter = delegate(SecondEnterNode())

    /** When the step arrived, by the clock that stamps touches. */
    private var arrived = if (fromTheFirst) Long.MAX_VALUE else LONG_AGO
    private var frame: Job? = null

    /** The touches that are down and that nothing has taken for a drag, here or around it: each may still be a tap. */
    private val still = mutableSetOf<PointerId>()

    /** Those of them that began too early, or on the step before. Their release is taken, and so they're no taps. */
    private val early = mutableSetOf<PointerId>()

    override fun onAttach() {
        if (fromTheFirst) arrive()
    }

    fun show(next: Any) {
        if (next == step) return
        step = next
        // Not on the page yet: attaching is its arrival.
        if (isAttached) arrive()
    }

    private fun arrive() {
        early += still
        enter.arrive()
        // Read here and now. A timer's end, or the next frame, would wait behind the same busy main thread as the touches do.
        arrived = SystemClock.uptimeMillis()
        // A Compose test stamps its touches by a clock of its own, which starts at nothing and which only its frames tell. On a
        // phone the next frame can be stamped up to an interval or two before now, when the main thread is late: that shortens
        // the hold by as much, and nothing here lengthens it.
        frame?.cancel()
        frame =
            coroutineScope.launch(start = CoroutineStart.UNDISPATCHED) {
                withFrameMillis { arrived = minOf(arrived, it) }
            }
    }

    override fun onPointerEvent(
        pointerEvent: PointerEvent,
        pass: PointerEventPass,
        bounds: IntSize,
    ) {
        when (pass) {
            // The first pass goes from the outside in, so what's taken in it never reaches the button.
            PointerEventPass.Initial -> {
                for (touch in pointerEvent.changes) {
                    if (touch.changedToDownIgnoreConsumed()) comesDown(touch)
                    if (touch.changedToUpIgnoreConsumed()) {
                        still -= touch.id
                        if (early.remove(touch.id)) touch.consume()
                    }
                }
            }

            PointerEventPass.Main -> {}

            // By the last, whatever drags has taken the move, the page this is in too. Its release is what ends that, with its fling.
            PointerEventPass.Final -> {
                for (touch in pointerEvent.changes) {
                    if (touch.pressed && touch.previousPressed && touch.isConsumed) {
                        still -= touch.id
                        early -= touch.id
                    }
                }
            }
        }
    }

    private fun comesDown(touch: PointerInputChange) {
        still += touch.id
        if (touch.uptimeMillis - arrived >= doubleTapTime()) return
        early += touch.id
        if (touch.type == PointerType.Mouse) touch.consume()
    }

    override fun onCancelPointerInput() {
        still.clear()
        early.clear()
    }

    private fun doubleTapTime() = currentValueOf(LocalViewConfiguration).doubleTapTimeoutMillis
}

/** Enter's part of a hold, which tells it of a step's arrival. */
private open class SecondEnterNode :
    Modifier.Node(),
    KeyInputModifierNode,
    CompositionLocalConsumerModifierNode {
    /** When Enter was last pressed or let go of, whether something here was pressed by it, and whether the step has arrived since. */
    private var enterAt = LONG_AGO
    private var enterPressed = false
    private var arrivedSinceEnter = false

    /** Whether the one that's down is held back, and whether it came soon after another, so that it is if the step arrives. */
    private var heldEnter = false
    private var secondEnter = false

    /** One that came soon after a press, until it's known whether the step arrives before it's let go of. */
    private var keptEnter: KeyEvent? = null

    fun arrive() {
        arrivedSinceEnter = true
    }

    /** Whether what a second Enter would press has changed since the first. */
    protected open fun hasChanged() = arrivedSinceEnter

    /** A key comes down and isn't held back: an Enter, or any other. */
    protected open fun begins(enter: Boolean) = Unit

    /**
     * A button is pressed by a key as it's let go of, and looks pressed from when it came down. With that release alone held back it would go
     * on looking so until the focus left it. So where the last Enter pressed something, a second is kept as it comes down, and sent on once
     * it's known to count. Anywhere else it goes straight on: in a field it's a new line, and the next letter may be down before it's up.
     * (That's a field that takes a value and a callback, as all of the apps' do: it leaves the release unused.)
     *
     * It's for what had the focus as it came down, so it goes before any other key, which may be Tab. An app that moves the focus itself in
     * that time, for a number that turns into a field, has it go to the field.
     */
    override fun onPreKeyEvent(event: KeyEvent): Boolean {
        val enter = event.key in ENTERS
        val comesDown = event.type == KeyEventType.KeyDown
        if (enter && comesDown && event.nativeKeyEvent.repeatCount == 0) return enterComesDown(event)
        if (!enter) {
            if (comesDown) {
                sendKept(before = event.nativeKeyEvent.eventTime)
                begins(enter = false)
            }
            return false
        }
        sendKept()
        val held = heldEnter || (secondEnter && hasChanged())
        if (!comesDown) {
            heldEnter = false
            secondEnter = false
            // Unless it comes back unused.
            enterPressed = !held
            if (!held) enterAt = event.nativeKeyEvent.eventTime
        }
        return held
    }

    override fun onKeyEvent(event: KeyEvent): Boolean {
        if (event.key in ENTERS && event.type == KeyEventType.KeyUp) enterPressed = false
        return false
    }

    private fun enterComesDown(event: KeyEvent): Boolean {
        val at = event.nativeKeyEvent.eventTime
        // From 1 for what was over a page: a sheet that tells of its Enters has just told of this very one, and what's in the sheet can have
        // a hold of its own.
        val second = at - enterAt in 0 until doubleTapTime() || at - enterOverAPage in 1 until doubleTapTime()
        secondEnter = second
        heldEnter = second && hasChanged()
        keptEnter = event.takeIf { second && !heldEnter && enterPressed && it.nativeKeyEvent !== sentOn }
        if (heldEnter || keptEnter != null) return true
        enterAt = at
        arrivedSinceEnter = false
        begins(enter = true)
        return false
    }

    /** [before] is when another key came down. A kept one that was still down would have repeated by then: it was let go of elsewhere. */
    private fun sendKept(before: Long? = null) {
        val down = keptEnter?.nativeKeyEvent ?: return
        keptEnter = null
        if (before != null && before - down.eventTime > ViewConfiguration.getKeyRepeatTimeout()) return
        heldEnter = hasChanged()
        if (heldEnter) return
        sentOn = down
        requireView().dispatchKeyEvent(down)
        sentOn = null
    }

    private fun doubleTapTime() = currentValueOf(LocalViewConfiguration).doubleTapTimeoutMillis
}

private class SheetEnterNode(
    private var step: Any,
) : SecondEnterNode(),
    FocusEventModifierNode {
    /** Where the focus was as Enter came down. Null once another key has: that one can be what took it elsewhere. */
    private var focusWas: Rect? = null

    /** Whether something in the sheet has lost it since, for good or for a moment. */
    private var focusWent = false

    fun show(next: Any) {
        if (next == step) return
        step = next
        arrive()
    }

    override fun onFocusEvent(focusState: FocusState) {
        if (!focusState.hasFocus) focusWent = true
    }

    override fun begins(enter: Boolean) {
        focusWas = if (enter) focused() else null
        focusWent = false
    }

    /**
     * Compose doesn't tell what has the focus, only where that is. The place alone won't do: what keeps the focus can be moved, a field by the
     * keyboard as it comes up, or a button by the rows its own press puts over it.
     */
    override fun hasChanged(): Boolean {
        val was = focusWas
        return super.hasChanged() || (focusWent && was != null && !Rect.intersects(was, focused()))
    }

    private fun focused() = Rect().also { requireView().getFocusedRect(it) }
}

/** The Enter that one hold sends on, for as long as that takes. The others it goes through hold it back or let it by, and don't keep it. */
private var sentOn: NativeKeyEvent? = null

/** The keys that press what has the focus. Space does too, and is left alone: it's typed, and an answer can come in between two of them. */
private val ENTERS = setOf(Key.Enter, Key.NumPadEnter, Key.DirectionCenter)
