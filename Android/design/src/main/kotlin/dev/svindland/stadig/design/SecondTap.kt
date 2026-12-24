package dev.svindland.stadig.design

import android.os.SystemClock
import androidx.compose.runtime.withFrameMillis
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEvent
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.KeyInputModifierNode
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.type
import androidx.compose.ui.input.pointer.PointerEvent
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.PointerId
import androidx.compose.ui.input.pointer.PointerInputChange
import androidx.compose.ui.input.pointer.PointerType
import androidx.compose.ui.input.pointer.changedToDownIgnoreConsumed
import androidx.compose.ui.input.pointer.changedToUpIgnoreConsumed
import androidx.compose.ui.node.CompositionLocalConsumerModifierNode
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.node.PointerInputModifierNode
import androidx.compose.ui.node.currentValueOf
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
 * A second press of Enter is held back as a second tap is, when the step arrived between the two. Any other key's press is taken: an answer
 * can come in while someone types. So is a screen reader's or a switch's, which is one activation however it was made. It goes before the
 * button's own modifiers, or on what holds the button.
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

/** Before any touch, and far enough from the least there is that the time since then can be told. */
private const val LONG_AGO = Long.MIN_VALUE / 2

private class SecondTapNode(
    private var step: Any,
    private val fromTheFirst: Boolean,
) : Modifier.Node(),
    PointerInputModifierNode,
    KeyInputModifierNode,
    CompositionLocalConsumerModifierNode {
    /** When the step arrived, by the clock that stamps touches. */
    private var arrived = if (fromTheFirst) Long.MAX_VALUE else LONG_AGO
    private var frame: Job? = null

    /** The touches that are down and that nothing has taken for a drag, here or around it: each may still be a tap. */
    private val still = mutableSetOf<PointerId>()

    /** Those of them that began too early, or on the step before. Their release is taken, and so they're no taps. */
    private val early = mutableSetOf<PointerId>()

    /** When Enter was last pressed, whether the step has arrived since, and whether it's a second press that's down. */
    private var enterAt = LONG_AGO
    private var arrivedSinceEnter = false
    private var secondEnter = false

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
        arrivedSinceEnter = true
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

    override fun onPreKeyEvent(event: KeyEvent): Boolean {
        if (event.key !in ENTERS) return false
        val second = secondEnter
        if (event.type == KeyEventType.KeyUp) secondEnter = false
        // Held down, a key goes on being pressed.
        if (event.type != KeyEventType.KeyDown || event.nativeKeyEvent.repeatCount > 0) return second
        val at = event.nativeKeyEvent.eventTime
        secondEnter = arrivedSinceEnter && at - enterAt < doubleTapTime()
        if (!secondEnter) {
            enterAt = at
            arrivedSinceEnter = false
        }
        return secondEnter
    }

    override fun onKeyEvent(event: KeyEvent) = false

    private fun doubleTapTime() = currentValueOf(LocalViewConfiguration).doubleTapTimeoutMillis
}

/** The keys that press what has the focus. Space does too, and is left alone: it's typed, and an answer can come in between two of them. */
private val ENTERS = setOf(Key.Enter, Key.NumPadEnter, Key.DirectionCenter)
