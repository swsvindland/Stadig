package dev.svindland.stadig.design

import android.os.SystemClock
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.runtime.withFrameMillis
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.pointer.PointerEvent
import androidx.compose.ui.input.pointer.PointerEventPass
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
 * scrolls: a touch loses no more than its release, and not that once something has taken it for a drag.
 *
 * Only touches (and a mouse's clicks) are held back. A screen reader's press, a switch's or a key's is one activation however
 * it was made, and is always taken. It goes before the button's own modifiers, or on what holds the button.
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

/** Before any touch, and far enough from the least there is that the time since then can be told. */
private const val LONG_AGO = Long.MIN_VALUE / 2

private class SecondTapNode(
    private var step: Any,
    private val fromTheFirst: Boolean,
) : Modifier.Node(),
    PointerInputModifierNode,
    CompositionLocalConsumerModifierNode {
    /** When the step arrived, by the clock that stamps touches. */
    private var arrived = if (fromTheFirst) Long.MAX_VALUE else LONG_AGO
    private var frame: Job? = null

    /** Whether the touch under way began too early, or on the step before: its release is taken, and so it's no tap. */
    private var dropping = false

    /** Whether the touch under way is being dragged by something here or around it. Its release is what ends that, with its fling. */
    private var dragging = false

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
        dropping = true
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
        val touches = pointerEvent.changes
        // The first pass goes from the outside in, so a release taken in it never reaches the button.
        if (pass == PointerEventPass.Initial) {
            val down = touches.firstOrNull { it.pressed }
            if (down != null && touches.none { it.previousPressed }) {
                dragging = false
                dropping = down.uptimeMillis - arrived < currentValueOf(LocalViewConfiguration).doubleTapTimeoutMillis
            }
            if (dropping && !dragging) touches.forEach { if (it.changedToUpIgnoreConsumed()) it.consume() }
        }
        // By the last, whatever drags has taken the move, the page this is in too.
        if (pass == PointerEventPass.Final &&
            touches.any { it.pressed && it.previousPressed && it.isConsumed }
        ) {
            dragging = true
        }
    }

    override fun onCancelPointerInput() = Unit
}
